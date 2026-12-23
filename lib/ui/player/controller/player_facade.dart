import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import 'package:m3_catvod/catvod/media_plan.dart';
import 'package:m3_catvod/catvod/playback_error_diagnostics.dart';
import 'package:m3_catvod/diag/diag_event.dart' hide MediaKind;
import 'package:m3_catvod/diag/diag_log.dart';
import 'package:m3_catvod/diag/playback_diag.dart';

import 'playback_error_bridge.dart';
import 'player_snapshot.dart';

/// 画面比例档位（UI-2C-1：从 stage 本地状态收敛到 facade 的唯一入口）。
///
/// 四档都与真实渲染一致：
/// - [auto]：跟随视频自身宽高比（默认，行为与重构前一致）；
/// - [ratio16x9] / [ratio4x3]：按固定宽高比做 letterbox；
/// - [fill]：铺满容器（cover 裁切），不是「假装自适应」的空档位。
enum PlayerAspectMode { auto, ratio16x9, ratio4x3, fill }

/// 判断播放 URL 是否应显式声明为 HLS（B2-1）。
///
/// 只认两种**显式**信号，绝不因为 URL 里出现 "m3u8" 字样就判定：
/// 1. 查询参数 `do` 的值等于 `m3u8`（本项目本地代理的清单路由）；
/// 2. 路径以 `.m3u8` 结尾（忽略大小写）。
///
/// 判定只读 URL：不改写 URL、不丢弃查询参数、不看 headers；解析失败按非 HLS 处理。
bool isHlsSourceUrl(String url) {
  final Uri? uri = Uri.tryParse(url.trim());
  if (uri == null) {
    return false;
  }
  return _hasDoValue(uri, 'm3u8') || _pathLooksLikeHls(uri.path);
}

/// 判断播放 URL 是否应显式声明为 DASH（B3）。
///
/// 与 HLS 同口径：只认查询参数 `do=mpd`（代理清单路由）或路径以 `.mpd` 结尾，
/// 不因 URL 任意位置出现 "mpd" 字样而误判；解析失败按非 DASH 处理。
bool isDashSourceUrl(String url) {
  final Uri? uri = Uri.tryParse(url.trim());
  if (uri == null) {
    return false;
  }
  return _hasDoValue(uri, 'mpd') || _pathLooksLikeDash(uri.path);
}

/// 媒体传输计划提示 → `video_player` 的显式格式提示。
///
/// 计划已判定（hls/dash/directFile）时以计划为准；计划未知/缺失时回退 URL 显式信号；
/// `directFile` 不强制格式（返回 null，交给平台按容器探测）。
VideoFormat? videoFormatHintFor(String url, {MediaKind? mediaKind}) {
  if (mediaKind == MediaKind.hls) {
    return VideoFormat.hls;
  }
  if (mediaKind == MediaKind.dash) {
    return VideoFormat.dash;
  }
  if (mediaKind == MediaKind.directFile) {
    return null;
  }
  if (isHlsSourceUrl(url)) {
    return VideoFormat.hls;
  }
  if (isDashSourceUrl(url)) {
    return VideoFormat.dash;
  }
  return null;
}

bool _pathLooksLikeHls(String path) => path.toLowerCase().endsWith('.m3u8');
bool _pathLooksLikeDash(String path) => path.toLowerCase().endsWith('.mpd');

/// 精确匹配 `do=m3u8` / `do=mpd`：`xdo=m3u8`、`q=m3u8`、`url=….m3u8` 都不算。
/// 重复 `do` 时与 `ProxyServer.parseQuery` 保持一致：首个 key 生效。
bool _hasDoValue(Uri uri, String expected) {
  final String query = uri.query;
  if (query.isEmpty) {
    return false;
  }
  for (final String pair in query.split('&')) {
    if (pair.isEmpty) {
      continue;
    }
    final int eq = pair.indexOf('=');
    final String key = eq < 0 ? pair : pair.substring(0, eq);
    if (key != 'do') {
      continue;
    }
    final String raw = eq < 0 ? '' : pair.substring(eq + 1);
    return _decodeLoose(raw).trim().toLowerCase() == expected;
  }
  return false;
}

/// 只解一次百分号编码；非法序列原样返回（判定不能因为编码问题抛异常）。
String _decodeLoose(String value) {
  try {
    return Uri.decodeQueryComponent(value);
  } on ArgumentError {
    return value;
  } on FormatException {
    return value;
  }
}

/// 播放能力的最小门面。
///
/// 只暴露当前 `video_player` **已经具备**的能力：
/// initialize / play / pause / seekTo / setPlaybackSpeed / setVolume / 画面比例 / dispose / 状态监听。
/// 字幕、音轨、弹幕、解码档位等底层不存在的能力**不在这里伪造**。
abstract class PlayerFacade {
  /// 真实播放状态的只读快照（由 controller 的 listener 驱动）。
  ValueListenable<PlayerSnapshot> get snapshot;

  /// 画面渲染需要 controller 本体（`VideoPlayer` widget 的入参）。
  VideoPlayerController? get controller;

  /// 当前画面比例档位（只读，UI 只订阅不自己存）。
  ValueListenable<PlayerAspectMode> get aspectMode;

  Future<void> initialize();

  Future<void> play();

  Future<void> pause();

  Future<void> seekTo(Duration position);

  Future<void> setPlaybackSpeed(double speed);

  Future<void> setVolume(double volume);

  /// 切换画面比例：只改渲染档位，不重建 controller、不影响播放进度。
  Future<void> setAspectMode(PlayerAspectMode mode);

  Future<void> dispose();
}

/// 基于 `video_player` 的实现：把 `VideoPlayerValue` 映射成 [PlayerSnapshot]。
class VideoPlayerFacade implements PlayerFacade {
  VideoPlayerFacade({
    required this.url,
    required this.headers,
    this.mediaKind,
    PlaybackErrorBridge? errorBridge,
    DateTime Function()? clock,
  }) : errorBridge = errorBridge ?? resolvePlaybackErrorBridge(),
       clock = clock ?? DateTime.now;

  final String url;
  final Map<String, String> headers;

  /// B3：传输计划判定的媒体类型；为空时回退 URL 显式信号（兼容旧调用）。
  final MediaKind? mediaKind;

  /// P10-C1：读取原生 Media3 错误的只读桥；测试可注入假实现。
  final PlaybackErrorBridge errorBridge;
  final DateTime Function() clock;

  final ValueNotifier<PlayerSnapshot> _snapshot = ValueNotifier<PlayerSnapshot>(
    const PlayerSnapshot(),
  );
  final ValueNotifier<PlayerAspectMode> _aspectMode =
      ValueNotifier<PlayerAspectMode>(PlayerAspectMode.auto);
  VideoPlayerController? _controller;
  bool _disposed = false;
  bool _initializing = false;
  Duration _lastEmittedPosition = Duration.zero;

  /// 最近一次错误文本与诊断缓存：同一错误重复回调时不重复探测原生桥。
  String _lastRawError = '';
  PlaybackErrorDiagnostics? _lastDiagnostics;
  VideoPlayerController? _diagnosticsController;

  @override
  ValueListenable<PlayerSnapshot> get snapshot => _snapshot;

  @override
  ValueListenable<PlayerAspectMode> get aspectMode => _aspectMode;

  @override
  VideoPlayerController? get controller => _controller;

  /// 构造 controller（B3）：HLS/DASH 显式带 `formatHint`，其它保持默认（交给平台推断）。
  ///
  /// 只走 `video_player` 的公开 API：不 fork 插件、不改原生、不改 URL、不动 headers。
  @visibleForTesting
  static VideoPlayerController buildNetworkController(
    String url,
    Map<String, String> headers, {
    MediaKind? mediaKind,
  }) {
    return VideoPlayerController.networkUrl(
      Uri.parse(url),
      httpHeaders: headers,
      formatHint: videoFormatHintFor(url, mediaKind: mediaKind),
    );
  }

  @override
  Future<void> initialize() async {
    if (_disposed) {
      return;
    }
    final VideoFormat? hint = videoFormatHintFor(url, mediaKind: mediaKind);
    final bool fromTransport =
        mediaKind != null && mediaKind != MediaKind.unknown;
    final String kindName = hint == VideoFormat.hls
        ? 'hls'
        : (hint == VideoFormat.dash ? 'dash' : 'other');
    final String hintName = hint == VideoFormat.hls
        ? 'hls'
        : (hint == VideoFormat.dash ? 'dash' : 'none');
    // B3：媒体类型优先取传输计划，计划未知时回退 URL 显式信号。
    PlaybackDiag.instance.emit(
      DiagEvent.mediaTypeDetected,
      stage: DiagStage.playback,
      outcome: DiagOutcome.success,
      payload: <String, Object?>{
        'kind': kindName,
        'by': fromTransport ? 'transport' : 'url',
        'hint': hintName,
      },
    );
    final VideoPlayerController c = buildNetworkController(
      url,
      headers,
      mediaKind: mediaKind,
    );
    _controller = c;
    sourceLog(
      'SOURCE_03_B header.datasource n=${headers.length} '
      'keys=${headers.keys.join('|')} host=${Uri.tryParse(url)?.host ?? '-'} '
      'hint=$hintName',
    );
    // 唯一监听点：controller → snapshot。UI 侧不再各自 addListener。
    c.addListener(_onValue);
    _initializing = true;
    try {
      await c.initialize();
      sourceLog(
        'SOURCE_03_B media3.prepare ok host=${Uri.tryParse(url)?.host ?? '-'} '
        'hdr=${headers.length}',
      );
      _onValue();
    } catch (error) {
      final String? detail = c.value.errorDescription;
      final String raw = (detail == null || detail.trim().isEmpty)
          ? '$error'
          : detail;
      final PlaybackErrorDiagnostics diagnostics = await _diagnose(
        c,
        raw,
        stageName: 'media3_prepare',
      );
      _lastRawError = raw;
      _lastDiagnostics = diagnostics;
      _diagnosticsController = c;
      sourceLog(
        'SOURCE_03_B media3.prepare failed category=${diagnostics.category.wire} '
        'http=${diagnostics.httpStatusCode ?? '-'} '
        'code=${diagnostics.rawErrorCode.isEmpty ? '-' : diagnostics.rawErrorCode} '
        'source=${diagnostics.errorSource} host=${Uri.tryParse(url)?.host ?? '-'}',
      );
      _emitPlaybackErrorDiag(diagnostics, error, stageName: 'media3_prepare');
      _emit(
        PlayerSnapshot(
          errorDescription: diagnostics.displayText,
          errorDiagnostics: diagnostics,
        ),
      );
      rethrow;
    } finally {
      _initializing = false;
    }
  }

  void _onValue() {
    final VideoPlayerController? c = _controller;
    if (c == null || _disposed) {
      return;
    }
    final VideoPlayerValue v = c.value;
    _lastEmittedPosition = v.position;
    final PlayerSnapshot base = PlayerSnapshot.fromValue(v);
    final String raw = (v.errorDescription ?? '').trim();
    if (raw.isEmpty) {
      _lastRawError = '';
      _lastDiagnostics = null;
      _diagnosticsController = null;
      _snapshot.value = base;
      return;
    }
    if (_initializing) {
      // 初始化阶段由 initialize() 的 catch 统一做原生诊断，避免并发探测。
      // 诊断完成前不把裸 `Source error` 抛给 UI/恢复策略。
      _snapshot.value = base.copyWith(
        errorDescription: '',
        clearErrorDiagnostics: true,
      );
      return;
    }
    final PlaybackErrorDiagnostics? cached = _lastDiagnostics;
    if (raw == _lastRawError &&
        cached != null &&
        identical(_diagnosticsController, c)) {
      _snapshot.value = base.copyWith(
        errorDescription: cached.displayText,
        errorDiagnostics: cached,
      );
      return;
    }
    _snapshot.value = base.copyWith(
      errorDescription: '',
      clearErrorDiagnostics: true,
    );
    _lastRawError = raw;
    _lastDiagnostics = null;
    _diagnosticsController = c;
    unawaited(_diagnoseMidPlayback(c, raw));
  }

  String _mediaTypeForDiagnostics() {
    final VideoFormat? hint = videoFormatHintFor(url, mediaKind: mediaKind);
    return mediaTypeLabel(
      mediaKind?.name,
      hint: hint == VideoFormat.hls
          ? 'hls'
          : (hint == VideoFormat.dash ? 'dash' : null),
    );
  }

  bool _isLocalProxyUrl() {
    final Uri? uri = Uri.tryParse(url);
    if (uri == null) {
      return false;
    }
    final String host = uri.host.toLowerCase();
    final bool loopback =
        host == '127.0.0.1' ||
        host == 'localhost' ||
        host == '::1' ||
        host == '0.0.0.0';
    if (!loopback) {
      return false;
    }
    // 与 Android ProxyUrls.isLocalProxy 保持一致：壳内代理统一走 /proxy。
    // 仅按 loopback 判断会把本地测试直链误标成代理，进而把连接类错误
    // 错误归因为 PROXY。
    return uri.path.startsWith('/proxy');
  }

  Future<PlaybackErrorDiagnostics> _diagnose(
    VideoPlayerController c,
    String raw, {
    required String stageName,
  }) async {
    PlaybackErrorNative native = const PlaybackErrorNative.unavailable(
      'not_probed',
    );
    if (!_disposed) {
      try {
        // ignore: invalid_use_of_visible_for_testing_member
        native = await errorBridge.read(c.playerId);
      } catch (_) {
        native = const PlaybackErrorNative.unavailable('bridge_error');
      }
    }
    return diagnosePlaybackError(
      rawMessage: raw,
      native: native,
      mediaType: _mediaTypeForDiagnostics(),
      sourceType: _isLocalProxyUrl() ? 'localProxy' : 'remote',
      localProxy: _isLocalProxyUrl(),
      stage: stageName,
      occurredAt: clock(),
    );
  }

  Future<void> _diagnoseMidPlayback(VideoPlayerController c, String raw) async {
    final PlaybackErrorDiagnostics diagnostics = await _diagnose(
      c,
      raw,
      stageName: 'playback',
    );
    if (_disposed || !identical(_controller, c)) {
      return;
    }
    final String currentRaw = (c.value.errorDescription ?? '').trim();
    if (currentRaw != raw) {
      return;
    }
    if (!identical(_diagnosticsController, c)) {
      return;
    }
    _lastDiagnostics = diagnostics;
    final PlayerSnapshot base = PlayerSnapshot.fromValue(c.value);
    _snapshot.value = base.copyWith(
      errorDescription: diagnostics.displayText,
      errorDiagnostics: diagnostics,
    );
    sourceLog(
      'SOURCE_03_B playback.error category=${diagnostics.category.wire} '
      'http=${diagnostics.httpStatusCode ?? '-'} '
      'code=${diagnostics.rawErrorCode.isEmpty ? '-' : diagnostics.rawErrorCode} '
      'source=${diagnostics.errorSource}',
    );
    _emitPlaybackErrorDiag(diagnostics, raw, stageName: 'playback');
  }

  void _emitPlaybackErrorDiag(
    PlaybackErrorDiagnostics diagnostics,
    Object error, {
    required String stageName,
  }) {
    final DiagErrorSummary diagError = DiagErrorSummary.of(error);
    PlaybackDiag.instance.emit(
      DiagEvent.playbackError,
      stage: DiagStage.playback,
      outcome: DiagOutcome.failed,
      payload: <String, Object?>{
        'cls': diagError.cls,
        'code': diagError.code,
        'msg_digest': diagError.digest,
        'stage_name': stageName,
        ...diagnostics.toDiagPayload(),
      },
    );
  }

  void _emit(PlayerSnapshot s) {
    if (!_disposed) {
      _snapshot.value = s;
    }
  }

  /// 最近一次从 controller 读到的位置（供外部做节流保存，不额外监听）。
  Duration get lastPosition => _lastEmittedPosition;

  @override
  Future<void> play() async => _controller?.play();

  @override
  Future<void> pause() async => _controller?.pause();

  @override
  Future<void> seekTo(Duration position) async => _controller?.seekTo(position);

  @override
  Future<void> setPlaybackSpeed(double speed) async =>
      _controller?.setPlaybackSpeed(speed);

  @override
  Future<void> setVolume(double volume) async => _controller?.setVolume(volume);

  @override
  Future<void> setAspectMode(PlayerAspectMode mode) async {
    if (_disposed) {
      return;
    }
    // 只改渲染档位：controller 生命周期与播放进度都不动。
    _aspectMode.value = mode;
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    final VideoPlayerController? c = _controller;
    _controller = null;
    if (c != null) {
      // 顺序固定：先摘监听再释放，避免 dispose 期间回调打进已卸载的 UI。
      c.removeListener(_onValue);
      try {
        await c.pause();
        await c.setVolume(0);
      } catch (_) {
        // 已释放或平台侧异常：忽略，继续走 dispose。
      }
      await c.dispose();
    }
    _aspectMode.dispose();
    _snapshot.dispose();
  }
}
