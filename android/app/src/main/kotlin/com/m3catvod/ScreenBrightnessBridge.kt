package com.m3catvod

import android.app.Activity
import android.provider.Settings
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * P5-4-R4 §十·1：设备真实屏幕亮度桥（窗口级亮度覆盖）。
 *
 * - `get`：读当前亮度 0..1（窗口覆盖值；未覆盖时读系统亮度）；
 * - `set`：设置窗口亮度 0.01..1（只改本窗口，不改系统设置、不要权限）；
 * - `restore`：取消窗口覆盖，回到系统亮度（退出播放器时调用）。
 *
 * 任何失败都返回 false / 原值，不猜结论。
 */
class ScreenBrightnessBridge(private val activity: Activity) {
    private var applied = false
    private var saved: Float? = null

    fun attach(messenger: BinaryMessenger) {
        val channel = MethodChannel(messenger, "mazha/screen_brightness")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "get" -> result.success(current())
                "set" -> {
                    val raw = call.argument<Double>("value")
                    if (raw == null) {
                        result.error("bad_args", "value 缺失", null)
                        return@setMethodCallHandler
                    }
                    val v = raw.toFloat().coerceIn(0.01f, 1f)
                    activity.window?.let { w ->
                        activity.runOnUiThread {
                            val attrs = w.attributes
                            if (!applied) {
                                saved = attrs.screenBrightness
                                applied = true
                            }
                            attrs.screenBrightness = v
                            w.attributes = attrs
                        }
                    }
                    result.success(true)
                }
                "restore" -> {
                    activity.runOnUiThread { restore() }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun current(): Double {
        val attrs = activity.window?.attributes
        val override = attrs?.screenBrightness ?: WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
        if (override >= 0f) {
            return override.toDouble().coerceIn(0.0, 1.0)
        }
        return try {
            val sys = Settings.System.getInt(
                activity.contentResolver,
                Settings.System.SCREEN_BRIGHTNESS,
                128,
            )
            (sys / 255f).coerceIn(0.01f, 1f).toDouble()
        } catch (e: Exception) {
            0.5
        }
    }

    private fun restore() {
        if (!applied) return
        val w = activity.window
        if (w != null) {
            val attrs = w.attributes
            attrs.screenBrightness = saved ?: WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
            w.attributes = attrs
        }
        applied = false
    }
}
