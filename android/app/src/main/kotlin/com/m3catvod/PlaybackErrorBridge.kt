package com.m3catvod

import android.util.Log
import android.util.LongSparseArray
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.datasource.HttpDataSource
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * P10-C1：播放错误诊断的只读原生桥。
 *
 * 为什么需要它：video_player 的 Flutter 事件通道只传 "VideoError" + 异常字符串；
 * Media3 抛出 PlaybackException 时，真正有价值的 HTTP 状态码/错误符号在
 * InvalidResponseCodeException / PlaybackException.getErrorCodeName() 里，
 * 在 release 构建下 Dart 侧通常只能看到 "Source error"。
 *
 * 设计约束：
 * - 只读：不调用 player 的任何播放/重载方法，不改变播放器行为；
 * - 反射仅用于拿到现有 VideoPlayerPlugin 的 VideoPlayer 实例，再调用公开的
 *   getExoPlayer()；与 QualityProbeBridge 同一路径，不额外持有 Player 强引用；
 * - 状态码只认识别到的真实响应码，拿不到就是 null，绝不从字符串猜；
 * - 返回的 message/cause message 由 Dart 侧统一 redact；原生日志只打错误码、
 *   状态码和 cause 类型名，不打 URL/header/message；
 * - 全程 fail-closed：任何一步失败返回 available=false + reason。
 */
class PlaybackErrorBridge(private val engine: FlutterEngine) {

    fun attach(messenger: BinaryMessenger) {
        Log.i(TAG, "attached")
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "read" -> result.success(read(call.argument<Int>("playerId")))
                else -> result.notImplemented()
            }
        }
    }

    private fun read(playerId: Int?): Map<String, Any?> {
        val player = resolvePlayer(playerId) ?: return empty("player_not_ready")
        return try {
            val error: PlaybackException? = player.playerError
            if (error == null) {
                return empty("no_error")
            }
            val errorCodeName = PlaybackException.getErrorCodeName(error.errorCode)
            var httpStatus: Int? = null
            var stageHint = ""
            val causes = ArrayList<Map<String, String>>()
            var current: Throwable? = error.cause
            var depth = 0
            while (current != null && depth < MAX_CAUSE_DEPTH) {
                val typeName = current.javaClass.name
                if (httpStatus == null && current is HttpDataSource.InvalidResponseCodeException) {
                    val code = current.responseCode
                    if (code in 100..599) httpStatus = code
                }
                if (stageHint.isEmpty() && current is HttpDataSource.HttpDataSourceException) {
                    stageHint = when (current.type) {
                        HttpDataSource.HttpDataSourceException.TYPE_OPEN -> "open"
                        HttpDataSource.HttpDataSourceException.TYPE_READ -> "read"
                        HttpDataSource.HttpDataSourceException.TYPE_CLOSE -> "close"
                        else -> ""
                    }
                }
                causes.add(
                    mapOf(
                        "className" to typeName,
                        "message" to clip(current.message),
                    )
                )
                current = current.cause
                depth++
            }
            Log.i(
                TAG,
                "read ok code=$errorCodeName status=${httpStatus ?: "-"} " +
                    "causes=${causes.size} stage=${stageHint.ifEmpty { "-" }}"
            )
            mapOf(
                "available" to true,
                "hasError" to true,
                "errorCode" to errorCodeName,
                "errorCodeNumeric" to error.errorCode,
                "errorMessage" to clip(error.message),
                "httpStatusCode" to httpStatus,
                "requestStageHint" to stageHint,
                "causes" to causes,
                "reason" to "",
            )
        } catch (t: Throwable) {
            Log.i(TAG, "read failed: ${t.javaClass.simpleName}")
            empty("read_failed")
        }
    }

    private fun empty(reason: String): Map<String, Any?> = mapOf(
        "available" to false,
        "hasError" to false,
        "errorCode" to "",
        "errorCodeNumeric" to null,
        "errorMessage" to "",
        "httpStatusCode" to null,
        "requestStageHint" to "",
        "causes" to emptyList<Map<String, String>>(),
        "reason" to reason,
    )

    private fun clip(raw: String?): String {
        val text = raw?.trim() ?: return ""
        return if (text.length > MAX_MESSAGE_CHARS) text.substring(0, MAX_MESSAGE_CHARS) else text
    }

    /**
     * 与 QualityProbeBridge 相同：engine.plugins → get(Class) → VideoPlayerPlugin →
     * LongSparseArray<VideoPlayer> → getExoPlayer()。R8 已 keep插件映射相关类；
     * getter 按「单参数且参数类型==Class」筛选，名字 get 优先，不依赖被混淆的名字。
     */
    private fun resolvePlayer(playerId: Int?): Player? {
        if (playerId == null) return null.also { Log.i(TAG, "resolve: no playerId") }
        return try {
            val registry = engine.plugins
            val pluginClass = Class.forName(VIDEO_PLAYER_PLUGIN)
            val plugin = firstPlugin(registry, pluginClass)
                ?: return null.also {
                    Log.i(TAG, "resolve: no plugin in ${registry.javaClass.name}")
                }
            val field = pluginClass.declaredFields.firstOrNull {
                LongSparseArray::class.java.isAssignableFrom(it.type)
            } ?: return null.also { Log.i(TAG, "resolve: no LongSparseArray field") }
            field.isAccessible = true
            @Suppress("UNCHECKED_CAST")
            val players = field.get(plugin) as? LongSparseArray<Any>
                ?: return null.also { Log.i(TAG, "resolve: videoPlayers type mismatch") }
            val videoPlayer = players.get(playerId.toLong())
                ?: return null.also { Log.i(TAG, "resolve: no player $playerId (size=${players.size()})") }
            videoPlayer.javaClass.getMethod("getExoPlayer").invoke(videoPlayer) as? Player
        } catch (t: Throwable) {
            Log.i(TAG, "resolve failed: ${t.javaClass.simpleName}")
            null
        }
    }

    private fun firstPlugin(registry: Any, pluginClass: Class<*>): Any? {
        for (method in findGetters(registry.javaClass)) {
            try {
                method.isAccessible = true
                val value = method.invoke(registry, pluginClass)
                if (value != null) return value
            } catch (_: Throwable) {
                // 换下一个候选
            }
        }
        return null
    }

    private fun findGetters(type: Class<*>): List<java.lang.reflect.Method> {
        val all = LinkedHashSet<java.lang.reflect.Method>()
        var current: Class<*>? = type
        while (current != null && current != Any::class.java) {
            all.addAll(current.declaredMethods)
            all.addAll(current.methods)
            current = current.superclass
        }
        for (iface in type.interfaces) {
            all.addAll(iface.declaredMethods)
            all.addAll(iface.methods)
        }
        return all
            .filter { it.parameterTypes.size == 1 && it.parameterTypes[0] == Class::class.java }
            .sortedBy { if (it.name == "get") 0 else 1 }
    }

    private companion object {
        const val TAG = "M3C"
        const val CHANNEL = "mazha/playback_error"
        const val VIDEO_PLAYER_PLUGIN = "io.flutter.plugins.videoplayer.VideoPlayerPlugin"
        const val MAX_CAUSE_DEPTH = 8
        const val MAX_MESSAGE_CHARS = 400
    }
}
