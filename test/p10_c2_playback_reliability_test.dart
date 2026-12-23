import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/catvod/media_plan.dart';
import 'package:m3_catvod/catvod/playback_error_diagnostics.dart';
import 'package:m3_catvod/catvod/playback_recovery.dart';
import 'package:m3_catvod/catvod/playback_refresh.dart';
import 'package:m3_catvod/ui/player/controller/next_line.dart';

PlayerContent _content({
  String url = 'http://127.0.0.1:8765/hls/master.m3u8',
  Map<String, String> header = const <String, String>{},
  MediaTransportPlan? transport,
}) => PlayerContent(parse: 0, url: url, header: header, transport: transport);

EpisodeGroup _group(String flag, List<String> names) => EpisodeGroup(
  flag: flag,
  episodes: <Episode>[
    for (final String name in names) Episode(name: name, url: '$flag/$name'),
  ],
);

PlaybackErrorNative _native({
  int? status,
  String code = 'ERROR_CODE_IO_BAD_HTTP_STATUS',
  List<PlaybackErrorCause> causes = const <PlaybackErrorCause>[],
}) => PlaybackErrorNative(
  available: true,
  hasError: true,
  httpStatusCode: status,
  errorCode: code,
  causes: causes,
);

PlaybackFailure _failure({
  int? status,
  String code = 'ERROR_CODE_IO_BAD_HTTP_STATUS',
  List<PlaybackErrorCause> causes = const <PlaybackErrorCause>[],
}) => diagnosePlaybackError(
  rawMessage: 'Source error',
  mediaType: 'hls',
  sourceType: 'remote',
  native: _native(status: status, code: code, causes: causes),
).toPlaybackFailure();

RecoveryDecision _plan(
  PlaybackFailure failure,
  RecoveryBudget budget, {
  bool hasNextLine = true,
  bool manualLinePinned = false,
}) => const RecoveryPlanner().plan(
  failure: failure,
  budget: budget,
  hasAuthorizationEntry: false,
  hasNextLine: hasNextLine,
  manualLinePinned: manualLinePinned,
);

void main() {
  group('C2 播放地址刷新：新地址/新 header/新 cookie', () {
    test('epA3 首次 403 后重解析返回的新 URL 与 Cookie 被完整接受', () {
      final PlayerContent current = _content(
        url: 'http://127.0.0.1:8765/hls/expired.m3u8?try=1',
        header: const <String, String>{
          'X-P10C': 'ok',
          'Cookie': 'p10c=old; gen=1',
        },
      );
      final PlayerContent refreshed = _content(
        url: 'http://127.0.0.1:8765/hls/master.m3u8?try=2',
        header: const <String, String>{
          'X-P10C': 'ok',
          'Cookie': 'p10c=refreshed; gen=2',
        },
      );

      final PlaybackRefreshResult r = planPlaybackRefresh(
        current: current,
        refreshed: refreshed,
      );

      expect(r.applied, isTrue);
      expect(r.changed, isTrue);
      expect(r.error, isNull);
      expect(r.content!.url, 'http://127.0.0.1:8765/hls/master.m3u8?try=2');
      expect(r.content!.header['Cookie'], 'p10c=refreshed; gen=2');
      expect(r.content!.header['X-P10C'], 'ok');
    });

    test('只换 header（Cookie 代际变化）也会判定 changed', () {
      final PlayerContent current = _content(
        header: const <String, String>{
          'X-P10C': 'ok',
          'Cookie': 'p10c=old; gen=1',
        },
      );
      final PlayerContent refreshed = _content(
        header: const <String, String>{
          'X-P10C': 'ok',
          'Cookie': 'p10c=refreshed; gen=2',
        },
      );

      final PlaybackRefreshResult r = planPlaybackRefresh(
        current: current,
        refreshed: refreshed,
      );

      expect(r.applied, isTrue);
      expect(r.changed, isTrue);
      expect(r.content!.header['Cookie'], contains('gen=2'));
    });

    test('刷新结果地址为空时拒绝，且不覆盖当前播放数据', () {
      final PlayerContent current = _content(
        url: 'http://127.0.0.1:8765/hls/master.m3u8',
        header: const <String, String>{'Cookie': 'p10c=1; gen=1'},
      );

      final PlaybackRefreshResult r = planPlaybackRefresh(
        current: current,
        refreshed: _content(url: '   '),
      );

      expect(r.applied, isFalse);
      expect(r.changed, isFalse);
      expect(r.error, contains('空播放地址'));
      expect(current.url, 'http://127.0.0.1:8765/hls/master.m3u8');
    });

    test('内容完全一致时 applied=true 但 changed=false', () {
      final PlayerContent current = _content(
        header: const <String, String>{'Cookie': 'p10c=1; gen=1'},
      );
      final PlayerContent refreshed = _content(
        header: const <String, String>{'Cookie': 'p10c=1; gen=1'},
      );

      final PlaybackRefreshResult r = planPlaybackRefresh(
        current: current,
        refreshed: refreshed,
      );

      expect(r.applied, isTrue);
      expect(r.changed, isFalse);
    });
  });

  group('C2 换线严格同集匹配', () {
    test('线路B 的 EP02 与当前「第2集」归一化命中且不按位置硬套', () {
      final EpisodeMatchResult r = matchEpisodeInGroup(
        _group('B', <String>['EP01', 'EP02', 'EP03']),
        episodeName: '第2集',
      );

      expect(r.kind, EpisodeMatchKind.normalized);
      expect(r.matched, isTrue);
      expect(r.index, 1);
      expect(r.episode!.name, 'EP02');
    });

    test('线路C 缺第2集时返回 unmatched，不得回落到第一集', () {
      final EpisodeMatchResult r = matchEpisodeInGroup(
        _group('C', <String>['第1集', '第3集']),
        episodeName: '第2集',
      );

      expect(r.kind, EpisodeMatchKind.unmatched);
      expect(r.matched, isFalse);
      expect(r.episode, isNull);
      expect(r.index, isNull);
    });

    test('同一线路存在重复的等价集名时拒绝猜测', () {
      final EpisodeMatchResult r = matchEpisodeInGroup(
        _group('D', <String>['EP2', 'S01E02']),
        episodeName: '第2集',
      );

      expect(r.kind, EpisodeMatchKind.unmatched);
      expect(r.matched, isFalse);
    });

    test('空集名或空线路直接 unmatched', () {
      expect(
        matchEpisodeInGroup(
          _group('B', <String>['第1集']),
          episodeName: '  ',
        ).matched,
        isFalse,
      );
      expect(
        matchEpisodeInGroup(
          _group('B', <String>[]),
          episodeName: '第1集',
        ).matched,
        isFalse,
      );
    });
  });

  group('C2 诊断→恢复计划：404 地址问题的有限预算', () {
    test('真实 HTTP 404 映射 notFound；重解析 2 次后自动换线，再耗尽变 askUser', () {
      final PlaybackFailure failure = _failure(status: 404);
      expect(failure.kind, PlaybackFailureKind.notFound);
      expect(failure.statusCode, 404);

      final RecoveryBudget budget = RecoveryBudget();
      expect(_plan(failure, budget).action, RecoveryAction.reResolveAddress);
      expect(budget.tryConsume(RecoveryAction.reResolveAddress), isTrue);
      expect(_plan(failure, budget).action, RecoveryAction.reResolveAddress);
      expect(budget.tryConsume(RecoveryAction.reResolveAddress), isTrue);

      final RecoveryDecision switched = _plan(failure, budget);
      expect(switched.action, RecoveryAction.switchLine);
      expect(switched.allowAuto, isTrue);
      expect(budget.tryConsume(RecoveryAction.switchLine), isTrue);

      // 换线后仍 404：重解析额度不恢复，但本任务还可再自动换一次线路。
      final RecoveryDecision switchedAgain = _plan(failure, budget);
      expect(switchedAgain.action, RecoveryAction.switchLine);
      expect(budget.tryConsume(RecoveryAction.switchLine), isTrue);

      expect(_plan(failure, budget).action, RecoveryAction.askUser);
    });

    test('手动钉住线路时不自动换线，预算耗尽后交还用户', () {
      final PlaybackFailure failure = _failure(status: 404);
      final RecoveryBudget budget = RecoveryBudget();
      expect(budget.tryConsume(RecoveryAction.reResolveAddress), isTrue);
      expect(budget.tryConsume(RecoveryAction.reResolveAddress), isTrue);

      final RecoveryDecision d = _plan(failure, budget, manualLinePinned: true);

      expect(d.action, RecoveryAction.askUser);
      expect(budget.switches, 0);
    });

    test('没有下一条线路时不假装能自动换线', () {
      final PlaybackFailure failure = _failure(status: 404);
      final RecoveryBudget budget = RecoveryBudget();
      expect(budget.tryConsume(RecoveryAction.reResolveAddress), isTrue);
      expect(budget.tryConsume(RecoveryAction.reResolveAddress), isTrue);

      final RecoveryDecision d = _plan(failure, budget, hasNextLine: false);

      expect(d.action, RecoveryAction.askUser);
    });

    test('同一任务完成一次换线后重新解析次数不会恢复', () {
      final PlaybackFailure failure = _failure(status: 404);
      final RecoveryBudget budget = RecoveryBudget();
      budget.tryConsume(RecoveryAction.reResolveAddress);
      budget.tryConsume(RecoveryAction.reResolveAddress);
      budget.tryConsume(RecoveryAction.switchLine);

      // 新线路仍然 404：本任务内重解析额度已尽，只剩最后一次换线。
      expect(_plan(failure, budget).action, RecoveryAction.switchLine);
      expect(budget.tryConsume(RecoveryAction.switchLine), isTrue);
      expect(_plan(failure, budget).action, RecoveryAction.askUser);
    });

    test('beginNewTask 后预算按新任务重置', () {
      final PlaybackFailure failure = _failure(status: 404);
      final RecoveryBudget budget = RecoveryBudget();
      budget.tryConsume(RecoveryAction.reResolveAddress);
      budget.tryConsume(RecoveryAction.reResolveAddress);
      budget.tryConsume(RecoveryAction.switchLine);
      budget.tryConsume(RecoveryAction.switchLine);
      expect(_plan(failure, budget).action, RecoveryAction.askUser);

      budget.beginNewTask();
      expect(_plan(failure, budget).action, RecoveryAction.reResolveAddress);
    });
  });

  group('C2 诊断→恢复计划：TLS / 代理 / 无真实状态码', () {
    test('TLS 证书错误交还用户，不自动无限重试', () {
      final PlaybackFailure failure = _failure(
        code: 'ERROR_CODE_IO_UNSPECIFIED',
        causes: const <PlaybackErrorCause>[
          PlaybackErrorCause(
            className: 'javax.net.ssl.SSLHandshakeException',
            message: 'certificate verify failed',
          ),
        ],
      );
      expect(failure.kind, PlaybackFailureKind.tls);

      final RecoveryBudget budget = RecoveryBudget();
      final RecoveryDecision d = _plan(failure, budget);
      expect(d.action, RecoveryAction.askUser);
      expect(budget.startedAt, isNull);
    });

    test('本地代理错误优先重解析地址，预算内允许自动动作', () {
      final PlaybackErrorDiagnostics d = diagnosePlaybackError(
        rawMessage: 'Source error',
        mediaType: 'hls',
        sourceType: 'localProxy',
        native: _native(code: 'ERROR_CODE_IO_NETWORK_CONNECTION_FAILED'),
        localProxy: true,
      );
      expect(d.category, PlaybackErrorCategory.proxy);

      final RecoveryBudget budget = RecoveryBudget();
      final RecoveryDecision plan = _plan(d.toPlaybackFailure(), budget);
      expect(plan.action, RecoveryAction.reResolveAddress);
    });

    test('Release 只给 Source error 且无原生状态时保持 unknown，不伪造 404', () {
      final PlaybackErrorDiagnostics d = diagnosePlaybackError(
        rawMessage: 'PlatformException(VideoError, Source error)',
        mediaType: 'unknown',
        sourceType: 'unknown',
      );

      expect(d.category, PlaybackErrorCategory.unknown);
      expect(d.httpStatusCode, isNull);
      expect(d.errorMessage, isNot(contains('平台')));
      expect(d.toPlaybackFailure().kind, PlaybackFailureKind.unknown);
      expect(
        _plan(d.toPlaybackFailure(), RecoveryBudget()).action,
        RecoveryAction.askUser,
      );
    });
  });

  group('C2 媒体传输计划（本地夹具对应的真实行为）', () {
    test('带 header 的 HLS 计划走代理且 reason=needs-headers', () {
      final MediaTransportPlan plan = MediaPlanBuilder.build(
        url: 'http://127.0.0.1:8765/hls/master.m3u8',
        headers: const <String, String>{'X-P10C': 'ok'},
        refresh: MediaRefreshSource.siteSource,
      );

      expect(plan.kind, MediaKind.hls);
      expect(plan.needsProxy, isTrue);
      expect(plan.proxyReason, 'needs-headers');
      expect(plan.headers['X-P10C'], 'ok');
    });

    test('不带 header 的 HLS 计划仍需代理（hls-rewrite）', () {
      final MediaTransportPlan plan = MediaPlanBuilder.build(
        url: 'http://127.0.0.1:8765/hls/master.m3u8',
        refresh: MediaRefreshSource.siteSource,
      );

      expect(plan.kind, MediaKind.hls);
      expect(plan.needsProxy, isTrue);
      expect(plan.proxyReason, 'hls-rewrite');
    });

    test('DASH MPD 识别为 dash；带 header 的计划 reason=needs-headers', () {
      final MediaTransportPlan plan = MediaPlanBuilder.build(
        url: 'http://127.0.0.1:8765/dash/manifest.mpd',
        headers: const <String, String>{'X-P10C': 'ok'},
        refresh: MediaRefreshSource.siteSource,
      );

      expect(plan.kind, MediaKind.dash);
      expect(plan.needsProxy, isTrue);
      expect(plan.proxyReason, 'needs-headers');
    });

    test('query 形式 format=dash 与 mimeHint 也能识别 DASH/HLS', () {
      expect(
        MediaPlanBuilder.detectKind(
          url: 'http://127.0.0.1:8765/play?format=dash',
        ),
        MediaKind.dash,
      );
      expect(
        MediaPlanBuilder.detectKind(
          url: 'http://127.0.0.1:8765/play',
          mimeHint: 'application/vnd.apple.mpegurl',
        ),
        MediaKind.hls,
      );
    });
  });
}
