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
import android.widget.ListView
import android.widget.TextView
import com.google.zxing.BarcodeFormat
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.MultiFormatReader
import com.google.zxing.RGBLuminanceSource
import com.google.zxing.common.HybridBinarizer
import com.m3catvod.catvod.CatVodEngine

/**
 * P14/P14-CLOSURE-R1：把 Guard 自己在宿主进程里创建的原生扫码交互，
 * 转交给 MAZHA 的统一 Flutter 面板。
 *
 * Guard 通过 ActivityThread 反射拿 Activity，不经过 [SpiderHostService] 的
 * `host.dialog`，所以它的原生 [android.app.AlertDialog] 不能被普通 dialog 接管。
 * 这里只做展示层搬运：
 * - 二维码：由 [CatVodEngine.guardOpenQrDialogs] 按 Provider 返回正在显示的
 *   原生 Dialog DecorView，再解码其 ImageView；不接触其他窗口，也不靠 URL 猜测；
 * - 选择器：识别 Guard 的“选择任意网盘扫码后即可播放”对话框，把选项交给
 *   Flutter，用户选择后点击原生列表项，由 Guard 自己触发对应 Provider 取码；
 * - 保留原 Dialog 对象，只把窗口隐藏并标记 owned，避免 AppWindowGuard 误判并
 *   Activity.recreate()；关闭/扫码成功都走 Guard 自己原来的 dismiss 与回调；
 * - 二维码内容只在内存 MethodChannel 事件中传给 Flutter，不写入日志/磁盘。
 */
class GuardInteractionBridge(
    private val activity: Activity,
    private val engine: CatVodEngine,
    private val emit: (Map<String, Any?>) -> Unit,
) {
    private companion object {
        const val TAG = "M3CatVod"
        const val POLL_MS = 250L
        const val QR_UPDATE_MS = 900L
        const val CHOOSER_TITLE = "选择任意网盘扫码后即可播放"
        val CHOOSER_OPTIONS = listOf("夸父扫码登录", "优汐扫码登录", "嘟嘟扫码登录")
    }

    private data class ActiveInteraction(
        val id: String,
        val view: View,
        val provider: String,
        val kind: String,
        val siteKey: String,
        val siteName: String,
        val mode: String,
        var payload: String = "",
        var lastUpdate: Long = 0L,
        val listView: ListView? = null,
        val cancelView: View? = null,
    )

    private data class QrCandidate(
        val view: View,
        val payload: String,
        val provider: String,
    )

    private data class ChoiceCandidate(
        val view: View,
        val listView: ListView?,
        val cancelView: View?,
    )

    private val handler = Handler(Looper.getMainLooper())
    private var running = false
    private var active: ActiveInteraction? = null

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
                return
            }
            if (current.kind == "qr") maybeEmitUpdated(current)
            return
        }
        // 有其他宿主自有对话时不抢占；它们有自己的展示/生命周期。
        if (AppWindowGuard.ownedWindowCount() > 0) return
        // 本 Activity 的主窗口之外还有窗口时才可能是 Guard 的原生对话框。
        if (views.size < 2) return
        val qr = findGuardQr()
        if (qr != null) {
            captureQr(qr)
            return
        }
        val choice = findChooser(views) ?: return
        captureChoice(choice)
    }

    private fun captureQr(candidate: QrCandidate) {
        AppWindowGuard.enterOwnedWindow()
        engine.stopGuardToastLoop()
        val info = engine.guardInteractionInfo()
        val siteKey = info["siteKey"]?.toString().orEmpty()
        val siteName = info["siteName"]?.toString().orEmpty().ifEmpty { siteKey }
        val mode = engine.guardQrHintMode(candidate.provider)
        val id = "guard-${SystemClock.elapsedRealtime()}"
        hideNativeWindow(candidate.view)
        active = ActiveInteraction(
            id = id,
            view = candidate.view,
            provider = candidate.provider,
            kind = "qr",
            siteKey = siteKey,
            siteName = siteName,
            mode = mode,
            payload = candidate.payload,
            lastUpdate = SystemClock.elapsedRealtime(),
        )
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

    private fun captureChoice(candidate: ChoiceCandidate) {
        AppWindowGuard.enterOwnedWindow()
        engine.stopGuardToastLoop()
        val info = engine.guardInteractionInfo()
        val siteKey = info["siteKey"]?.toString().orEmpty()
        val siteName = info["siteName"]?.toString().orEmpty().ifEmpty { siteKey }
        val id = "guard-choice-${SystemClock.elapsedRealtime()}"
        hideNativeWindow(candidate.view)
        active = ActiveInteraction(
            id = id,
            view = candidate.view,
            provider = "guard",
            kind = "choice",
            siteKey = siteKey,
            siteName = siteName,
            mode = "login",
            listView = candidate.listView,
            cancelView = candidate.cancelView,
        )
        val options = CHOOSER_OPTIONS.mapIndexed { index, label ->
            mapOf("id" to index.toString(), "label" to label)
        }
        emit(
            mapOf(
                "type" to "shown",
                "id" to id,
                "source" to "guard",
                "kind" to "choice",
                "provider" to "guard",
                "siteKey" to siteKey,
                "siteName" to siteName,
                "mode" to "login",
                "options" to options,
            ),
        )
        Log.i(
            TAG,
            "P14 guard choice shown id=$id options=${CHOOSER_OPTIONS.size} siteKey=$siteKey",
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

    /**
     * P14-CLOSURE-R1：选择 Guard 自身弹出的验证方式。
     *
     * 通过 ListView.performItemClick 触发原生 AdapterView 监听器（而不是对
     * 子 TextView 做 performClick，后者不会命中 Guard 的 OnClickListener），
     * 再点击“取消”关闭选择器；随后 Guard 自己弹出的 Provider 二维码会被下一轮
     * inspect 捕获。
     */
    fun selectChoice(id: String, optionId: String): Boolean {
        val current = active
        if (current == null || current.kind != "choice" || current.id != id) return false
        val index = optionId.toIntOrNull() ?: return false
        val list = current.listView ?: return false
        val count = list.count
        if (index < 0 || index >= count) return false
        return try {
            val child = list.getChildAt(index) ?: list
            list.performItemClick(child, index, list.getItemIdAtPosition(index))
            val closed = current.cancelView?.performClick() ?: false
            releaseActive(emitEvent = false)
            Log.i(TAG, "P14 guard choice selected id=$id index=$index closed=$closed")
            true
        } catch (error: Throwable) {
            Log.w(TAG, "P14 guard choice select failed id=$id: ${error.javaClass.simpleName}")
            false
        }
    }

    /**
     * 关闭当前 active 交互。返回 false 时由 CatVodBridge 再尝试按 provider 调用
     * 引擎的 dismiss，兼容尚未被桥接的窗口。
     */
    fun dismiss(provider: String): Boolean {
        val current = active ?: return false
        if (provider.isNotEmpty() && !provider.equals(current.provider, ignoreCase = true)) {
            return false
        }
        if (current.kind == "choice") {
            val clicked = current.cancelView?.performClick() ?: false
            if (!clicked) return false
            releaseActive(emitEvent = false)
            Log.i(TAG, "P14 guard choice dismissed id=${current.id}")
            return true
        }
        val ok = engine.dismissGuardQr(current.provider)
        Log.i(
            TAG,
            "P14 guard QR dismiss requested id=${current.id} " +
                "provider=${current.provider} ok=$ok",
        )
        return ok
    }

    private fun maybeEmitUpdated(current: ActiveInteraction) {
        val now = SystemClock.elapsedRealtime()
        if (now - current.lastUpdate < QR_UPDATE_MS) return
        current.lastUpdate = now
        val payload = decodeQrFromView(current.view, 0) ?: return
        if (payload.isEmpty() || payload == current.payload) return
        current.payload = payload
        emit(
            mapOf(
                "type" to "updated",
                "id" to current.id,
                "source" to "guard",
                "provider" to current.provider,
                "siteKey" to current.siteKey,
                "siteName" to current.siteName,
                "mode" to current.mode,
                "qrData" to payload,
            ),
        )
        Log.i(
            TAG,
            "P14 guard interaction updated id=${current.id} " +
                "provider=${current.provider} qrLen=${payload.length}",
        )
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

    private fun findGuardQr(): QrCandidate? {
        // 只接受引擎按 Provider 返回的真实 Guard Dialog view，避免把宿主或
        // 其他站源的任意二维码误接管。
        for ((provider, raw) in engine.guardOpenQrDialogs()) {
            val view = raw as? View ?: continue
            val payload = decodeQrFromView(view, 0) ?: continue
            return QrCandidate(view, payload, provider)
        }
        return null
    }

    private fun findChooser(views: List<View>): ChoiceCandidate? {
        for (view in views) {
            val params = view.layoutParams as? WindowManager.LayoutParams ?: continue
            if (params.type != WindowManager.LayoutParams.TYPE_APPLICATION) continue
            val texts = ArrayList<String>()
            collectTexts(view, 0, texts)
            if (!texts.contains(CHOOSER_TITLE)) continue
            if (!texts.containsAll(CHOOSER_OPTIONS)) continue
            return ChoiceCandidate(
                view = view,
                listView = findListView(view),
                cancelView = findCancelView(view),
            )
        }
        return null
    }

    private fun collectTexts(view: View, depth: Int, out: MutableList<String>) {
        if (depth > 12) return
        if (view is TextView) {
            val text = view.text?.toString()?.trim()
            if (!text.isNullOrEmpty()) out.add(text)
        }
        if (view is ViewGroup) {
            for (index in 0 until view.childCount) {
                collectTexts(view.getChildAt(index), depth + 1, out)
            }
        }
    }

    private fun findListView(root: View): ListView? {
        if (root is ListView) return root
        if (root is ViewGroup) {
            for (index in 0 until root.childCount) {
                findListView(root.getChildAt(index))?.let { return it }
            }
        }
        return null
    }

    private fun findCancelView(root: View): View? {
        val candidates = ArrayList<View>()
        collectCancelCandidates(root, 0, candidates)
        return candidates.firstOrNull { it.isClickable } ?: candidates.firstOrNull()
    }

    private fun collectCancelCandidates(root: View, depth: Int, out: MutableList<View>) {
        if (depth > 12) return
        if (root is TextView && root.text?.toString()?.trim() == "取消") {
            out.add(root)
        }
        if (root is ViewGroup) {
            for (index in 0 until root.childCount) {
                collectCancelCandidates(root.getChildAt(index), depth + 1, out)
            }
        }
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
