package com.m3catvod

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.drawable.BitmapDrawable
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.ImageView
import com.google.zxing.BarcodeFormat
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.MultiFormatReader
import com.google.zxing.RGBLuminanceSource
import com.google.zxing.common.HybridBinarizer
import com.m3catvod.catvod.CatVodEngine

/**
 * P14：把 Guard 自己在宿主进程里创建的原生二维码，转交给 MAZHA 的统一交互面板。
 *
 * Guard 通过 ActivityThread 反射拿 Activity，不经过 [SpiderHostService] 的
 * `host.dialog`，所以它的 [android.app.AlertDialog] 不能被普通的 dialog 回调
 * 接管。这里只做展示层搬运：
 * - 只识别 Guard 的夸克扫码 URL，不碰其他窗口与二维码；
 * - 保留原 Dialog 对象，仅把它的窗口隐藏并标记 owned，避免 AppWindowGuard
 *   误判为杂散窗口而 Activity.recreate()；
 * - 用户取消时由 Dart 调 [CatVodEngine.dismissGuardQr]，走 Guard 原来的
 *   Dialog.dismiss()/OnDismissListener；扫码成功时 Guard 自己关窗，桥只报告关闭。
 *
 * 二维码内容只通过内存中的 MethodChannel 事件传给 Flutter，不写入日志。
 */
class GuardInteractionBridge(
    private val activity: Activity,
    private val engine: CatVodEngine,
    private val emit: (Map<String, Any?>) -> Unit,
) {
    private companion object {
        const val TAG = "M3CatVod"
        const val POLL_MS = 250L
    }

    private data class ActiveQr(
        val id: String,
        val view: View,
        val provider: String,
        val siteKey: String,
        val siteName: String,
        val mode: String,
    )

    private data class Candidate(
        val view: View,
        val payload: String,
        val provider: String,
    )

    private val handler = Handler(Looper.getMainLooper())
    private var running = false
    private var active: ActiveQr? = null

    private val tick = object : Runnable {
        override fun run() {
            try {
                inspect()
            } catch (error: Throwable) {
                Log.w(TAG, "P14 guard interaction inspect failed: ${error.javaClass.simpleName}")
            }
            if (running) handler.postDelayed(this, POLL_MS)
        }
    }

    fun start() {
        if (running) return
        running = true
        handler.postDelayed(tick, POLL_MS)
    }

    /** 停止观察并释放 owned 计数；不主动关闭仍在显示的 Guard 对话框。 */
    fun stop() {
        running = false
        handler.removeCallbacks(tick)
        releaseActive(emitEvent = false)
    }

    private fun inspect() {
        if (activity.isFinishing || activity.isDestroyed) {
            stop()
            return
        }
        val views = windowViews()
        val current = active
        if (current != null) {
            if (views.none { it === current.view }) {
                releaseActive(emitEvent = true)
            }
            return
        }
        // 有其他宿主自有对话时不抢占；它们有自己的展示/生命周期。
        if (AppWindowGuard.ownedWindowCount() > 0) return
        val candidate = findGuardQr(views) ?: return
        AppWindowGuard.enterOwnedWindow()
        engine.stopGuardToastLoop()
        val info = engine.guardInteractionInfo()
        val siteKey = info["siteKey"]?.toString().orEmpty()
        val siteName = info["siteName"]?.toString().orEmpty().ifEmpty { siteKey }
        val mode = engine.guardQrHintMode(candidate.provider)
        val id = "guard-${SystemClock.elapsedRealtime()}"
        hideNativeWindow(candidate.view)
        active = ActiveQr(id, candidate.view, candidate.provider, siteKey, siteName, mode)
        emit(
            mapOf(
                "type" to "shown",
                "id" to id,
                "source" to "guard",
                "provider" to candidate.provider,
                "siteKey" to siteKey,
                "siteName" to siteName,
                "mode" to mode,
                "qrData" to candidate.payload,
            ),
        )
        Log.i(
            TAG,
            "P14 guard interaction shown id=$id provider=${candidate.provider} " +
                "mode=$mode siteKey=$siteKey qrLen=${candidate.payload.length}",
        )
    }

    private fun releaseActive(emitEvent: Boolean) {
        val current = active ?: return
        active = null
        AppWindowGuard.exitOwnedWindow()
        if (emitEvent) {
            emit(
                mapOf(
                    "type" to "closed",
                    "id" to current.id,
                    "source" to "guard",
                    "provider" to current.provider,
                    "siteKey" to current.siteKey,
                    "siteName" to current.siteName,
                    "mode" to current.mode,
                ),
            )
            Log.i(TAG, "P14 guard interaction closed id=${current.id}")
        }
    }

    private fun windowViews(): List<View> = try {
        val clazz = Class.forName("android.view.WindowManagerGlobal")
        val instance = clazz.getMethod("getInstance").invoke(null)
        val field = clazz.getDeclaredField("mViews")
        field.isAccessible = true
        when (val value = field.get(instance)) {
            is List<*> -> value.filterIsInstance<View>()
            is Array<*> -> value.filterIsInstance<View>()
            else -> emptyList()
        }
    } catch (error: Throwable) {
        Log.w(TAG, "P14 guard window reflect failed: ${error.javaClass.simpleName}")
        emptyList()
    }

    private fun findGuardQr(views: List<View>): Candidate? {
        for (view in views) {
            val params = view.layoutParams as? WindowManager.LayoutParams ?: continue
            if (params.type != WindowManager.LayoutParams.TYPE_APPLICATION) continue
            val payload = decodeQrFromView(view, 0) ?: continue
            val provider = guardProviderOf(payload) ?: continue
            return Candidate(view, payload, provider)
        }
        return null
    }

    private fun decodeQrFromView(view: View, depth: Int): String? {
        if (depth > 12) return null
        if (view is ImageView) {
            val bitmap = (view.drawable as? BitmapDrawable)?.bitmap
            if (bitmap != null) {
                decodeQrBitmap(bitmap)?.let { return it }
            }
        }
        if (view is ViewGroup) {
            for (index in 0 until view.childCount) {
                decodeQrFromView(view.getChildAt(index), depth + 1)?.let { return it }
            }
        }
        return null
    }

    private fun decodeQrBitmap(bitmap: Bitmap): String? {
        val width = bitmap.width
        val height = bitmap.height
        if (width <= 0 || height <= 0) return null
        val pixels = IntArray(width * height)
        bitmap.getPixels(pixels, 0, width, 0, 0, width, height)
        val reader = MultiFormatReader()
        return try {
            reader.setHints(
                mapOf(
                    DecodeHintType.TRY_HARDER to true,
                    DecodeHintType.POSSIBLE_FORMATS to listOf(BarcodeFormat.QR_CODE),
                ),
            )
            val source = RGBLuminanceSource(width, height, pixels)
            reader.decodeWithState(BinaryBitmap(HybridBinarizer(source)))?.text
        } catch (_: Throwable) {
            null
        } finally {
            reader.reset()
        }
    }

    /** Guard 的夸克登录/加速二维码；未知内容不接管。 */
    private fun guardProviderOf(payload: String): String? {
        val text = payload.trim()
        if (text.isEmpty()) return null
        if (text.startsWith("https://b.quark.cn/apps/") &&
            text.contains("ssb=weblogin")
        ) {
            return "quark"
        }
        return null
    }

    /**
     * 将 Guard 自己的 Dialog 窗口变成不可见、不可触、无 dim 的 1x1 窗口。
     * 不 remove、不 dismiss，保住 Guard 之后自己 dismiss 时的完整回调链。
     */
    private fun hideNativeWindow(view: View) {
        try {
            val params = view.layoutParams as? WindowManager.LayoutParams
                ?: throw IllegalStateException("guard dialog has no window params")
            params.width = 1
            params.height = 1
            params.x = -10000
            params.y = -10000
            params.alpha = 0f
            params.dimAmount = 0f
            params.flags = params.flags and WindowManager.LayoutParams.FLAG_DIM_BEHIND.inv()
            params.flags = params.flags or
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL
            activity.windowManager.updateViewLayout(view, params)
        } catch (error: Throwable) {
            Log.w(
                TAG,
                "P14 guard window hide fallback: ${error.javaClass.simpleName}: ${error.message}",
            )
            try {
                view.visibility = View.INVISIBLE
            } catch (_: Throwable) {
            }
        }
    }
}
