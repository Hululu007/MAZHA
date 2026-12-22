// B2：播放地址刷新后的结果判定（纯逻辑层）。
//
// 职责：把「刷新返回的新 PlayerContent」与当前正在播放的版本对比，
// 判定是否可用、URL / Header / Cookie / 格式提示 / 代理字段是否发生变化。
// 这里只做数据层判断，不碰 UI、不发起网络请求。
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/catvod/media_plan.dart';

/// 当前播放数据的签名，用于「刷新前后是否变化」的比较。
///
/// 包含 URL、playUrl、parse、排序后的 header（含 Cookie / Referer / UA 等授权头）
/// 以及 transport 的 kind / mimeHint / needsProxy / proxyReason / url / headers。
/// **包含敏感值，仅用于相等比较，禁止写入日志。**
String playbackContentSignature(PlayerContent content) {
  final List<String> headers =
      content.header.entries
          .map((MapEntry<String, String> e) => '${e.key}:${e.value}')
          .toList()
        ..sort();
  final MediaTransportPlan? transport = content.transport;
  final List<String> transportHeaders = transport == null
      ? const <String>[]
      : (transport.headers.entries
            .map((MapEntry<String, String> e) => '${e.key}:${e.value}')
            .toList()
          ..sort());
  return <String>[
    'parse=${content.parse}',
    'url=${content.url}',
    'playUrl=${content.playUrl}',
    'jx=${content.jx}',
    'header=${headers.join('&')}',
    'kind=${transport?.kind.name ?? '-'}',
    'mime=${transport?.mimeHint ?? '-'}',
    'needsProxy=${transport?.needsProxy ?? '-'}',
    'proxyReason=${transport?.proxyReason ?? '-'}',
    'proxyFallback=${transport?.proxyFallbackReason ?? '-'}',
    'probeStatus=${transport?.probeStatusCode ?? '-'}',
    'transportUrl=${transport?.url ?? '-'}',
    'transportHeader=${transportHeaders.join('&')}',
  ].join('|');
}

/// 一次刷新判定的结果。[content] 为空表示刷新结果不可用。
class PlaybackRefreshResult {
  const PlaybackRefreshResult({
    required this.content,
    required this.changed,
    this.error,
  });

  final PlayerContent? content;
  final bool changed;
  final String? error;

  bool get applied => content != null;
}

/// 刷新失败：保留脱敏后的原因，不替换当前播放数据。
PlaybackRefreshResult rejectedPlaybackRefresh(String reason) =>
    PlaybackRefreshResult(content: null, changed: false, error: reason);

/// 判定刷新结果是否可用。
///
/// - 刷新结果没有可用 URL（url 与 playUrl 都为空）→ 拒绝，不得用空结果
///   覆盖正在播放的数据。
/// - 有效结果：与 [current] 比较，返回是否发生变化（[changed]），供调用方
///   决定是否重建播放器会话；内容一致时仍可返回 content（例如服务端刚恢复）。
PlaybackRefreshResult planPlaybackRefresh({
  required PlayerContent? current,
  required PlayerContent refreshed,
}) {
  final String effectiveUrl = refreshed.url.isNotEmpty
      ? refreshed.url
      : refreshed.playUrl;
  if (effectiveUrl.trim().isEmpty) {
    return rejectedPlaybackRefresh('刷新返回了空播放地址');
  }
  final bool changed =
      current == null ||
      playbackContentSignature(current) != playbackContentSignature(refreshed);
  return PlaybackRefreshResult(
    content: refreshed,
    changed: changed,
    error: null,
  );
}
