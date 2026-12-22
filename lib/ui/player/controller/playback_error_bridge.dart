import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:m3_catvod/catvod/playback_error_diagnostics.dart';

/// P10-C1：读取视频播放器当前真实原生错误的只读桥。
///
/// 公开的 `video_player` 事件通道只回传 `VideoError` + 异常字符串；
/// 在 release 混淆/裁剪下常常只剩 `Source error`。该桥通过反射读取
/// `VideoPlayer` 内的 Media3 `ExoPlayer.playerError`，只补充诊断信息，
/// 不改变播放、不吞错、不伪造状态码。
abstract class PlaybackErrorBridge {
  Future<PlaybackErrorNative> read(int playerId);
}

/// 走 `mazha/playback_error` 的原生桥实现。失败时 fail-closed 返回 unavailable。
class MethodChannelPlaybackErrorBridge implements PlaybackErrorBridge {
  const MethodChannelPlaybackErrorBridge({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('mazha/playback_error');

  final MethodChannel _channel;

  @override
  Future<PlaybackErrorNative> read(int playerId) async {
    try {
      final Map<Object?, Object?>? raw = await _channel
          .invokeMapMethod<Object?, Object?>('read', <String, Object?>{
            'playerId': playerId,
          });
      if (raw == null) {
        return const PlaybackErrorNative.unavailable('empty_result');
      }
      return PlaybackErrorNative.fromChannelMap(raw);
    } on MissingPluginException {
      return const PlaybackErrorNative.unavailable('no_channel');
    } on PlatformException catch (e) {
      return PlaybackErrorNative.unavailable(
        'platform_error${e.code.isEmpty ? '' : ':${e.code}'}',
      );
    } catch (_) {
      return const PlaybackErrorNative.unavailable('bridge_error');
    }
  }
}

/// 非 Android 平台：没有 Media3 原生播放器，明确返回 unavailable。
class UnsupportedPlaybackErrorBridge implements PlaybackErrorBridge {
  const UnsupportedPlaybackErrorBridge();

  @override
  Future<PlaybackErrorNative> read(int playerId) async =>
      const PlaybackErrorNative.unavailable('unsupported_platform');
}

PlaybackErrorBridge resolvePlaybackErrorBridge() {
  if (defaultTargetPlatform == TargetPlatform.android) {
    return const MethodChannelPlaybackErrorBridge();
  }
  return const UnsupportedPlaybackErrorBridge();
}
