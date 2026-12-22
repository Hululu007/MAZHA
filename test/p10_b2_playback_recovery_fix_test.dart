import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/auto_line_switch.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/catvod/media_plan.dart';
import 'package:m3_catvod/catvod/playback_recovery.dart';
import 'package:m3_catvod/catvod/playback_refresh.dart';
import 'package:m3_catvod/ui/player/controller/next_line.dart';

MediaTransportPlan _plan({
  MediaKind kind = MediaKind.directFile,
  String url = 'https://cdn.example/video.mp4',
  Map<String, String> headers = const <String, String>{},
  bool needsProxy = false,
  String proxyReason = '',
  String mimeHint = 'video/mp4',
}) => MediaTransportPlan(
  kind: kind,
  url: url,
  headers: headers,
  needsProxy: needsProxy,
  proxyReason: proxyReason,
  refresh: MediaRefreshSource.siteSource,
  mimeHint: mimeHint,
);

PlayerContent _content({
  String url = 'https://cdn.example/video.mp4',
  String playUrl = '',
  int parse = 0,
  String jx = '',
  Map<String, String> header = const <String, String>{},
  MediaTransportPlan? transport,
}) => PlayerContent(
  parse: parse,
  url: url,
  playUrl: playUrl,
  jx: jx,
  header: header,
  transport: transport,
);

EpisodeGroup _group(String flag, List<String> names) => EpisodeGroup(
  flag: flag,
  episodes: <Episode>[
    for (final String name in names) Episode(name: name, url: '$flag/$name'),
  ],
);

void main() {
  group('B2 RecoveryBudget 生命周期', () {
    test('planner 是纯函数：决策不消耗预算也不启动窗口', () {
      final RecoveryBudget budget = RecoveryBudget();
      final RecoveryDecision d = const RecoveryPlanner().plan(
        failure: const PlaybackFailure(kind: PlaybackFailureKind.network),
        budget: budget,
        hasAuthorizationEntry: false,
        hasNextLine: false,
        manualLinePinned: false,
      );
      expect(d.action, RecoveryAction.retrySame);
      expect(budget.refreshes, 0);
      expect(budget.reResolves, 0);
      expect(budget.switches, 0);
      expect(budget.startedAt, isNull);
    });

    test('只有真正执行的自动恢复动作才被 tryConsume 消耗并启动窗口', () {
      final DateTime t0 = DateTime(2026, 1, 1, 12);
      final RecoveryBudget budget = RecoveryBudget();
      expect(budget.tryConsume(RecoveryAction.askUser, now: t0), isFalse);
      expect(
        budget.tryConsume(RecoveryAction.refreshAuthorization, now: t0),
        isFalse,
      );
      expect(budget.tryConsume(RecoveryAction.stop, now: t0), isFalse);
      expect(budget.startedAt, isNull);

      expect(budget.tryConsume(RecoveryAction.retrySame, now: t0), isTrue);
      expect(budget.refreshes, 1);
      expect(budget.startedAt, t0);
      expect(budget.tryConsume(RecoveryAction.retrySame, now: t0), isTrue);
      expect(budget.tryConsume(RecoveryAction.retrySame, now: t0), isFalse);
      expect(budget.refreshes, 2);
    });

    test('恢复窗口过期后不能再消耗，新任务重置计数与窗口', () {
      final DateTime t0 = DateTime(2026, 1, 1, 12);
      final RecoveryBudget budget = RecoveryBudget();
      expect(budget.tryConsume(RecoveryAction.switchLine, now: t0), isTrue);
      final DateTime later = t0.add(const Duration(seconds: 21));
      expect(budget.tryConsume(RecoveryAction.switchLine, now: later), isFalse);
      expect(budget.switches, 1);

      final DateTime nextTask = later.add(const Duration(minutes: 1));
      budget.beginNewTask(now: nextTask);
      expect(budget.switches, 0);
      expect(budget.refreshes, 0);
      expect(budget.reResolves, 0);
      expect(budget.expiredAt(nextTask), isFalse);
      expect(
        budget.tryConsume(RecoveryAction.switchLine, now: nextTask),
        isTrue,
      );
    });

    test('beginNewTask 不带 now 时不沿用旧窗口', () {
      final DateTime t0 = DateTime(2026, 1, 1, 12);
      final RecoveryBudget budget = RecoveryBudget();
      expect(budget.tryConsume(RecoveryAction.retrySame, now: t0), isTrue);
      budget.beginNewTask();
      expect(budget.refreshes, 0);
      expect(budget.startedAt, isNull);
      expect(budget.expiredAt(t0.add(const Duration(hours: 1))), isFalse);
      expect(
        budget.tryConsume(
          RecoveryAction.retrySame,
          now: t0.add(const Duration(hours: 1)),
        ),
        isTrue,
      );
    });

    test('noteProgress 只在窗口已过后开启新一轮，窗口内不续命', () {
      final DateTime t0 = DateTime(2026, 1, 1, 12);
      final RecoveryBudget budget = RecoveryBudget();
      expect(budget.tryConsume(RecoveryAction.retrySame, now: t0), isTrue);

      budget.noteProgress(t0.add(const Duration(seconds: 5)));
      expect(budget.refreshes, 1);
      expect(budget.startedAt, t0);

      budget.noteProgress(t0.add(const Duration(seconds: 21)));
      expect(budget.refreshes, 0);
      expect(budget.reResolves, 0);
      expect(budget.switches, 0);
      expect(budget.startedAt, isNull);

      expect(
        budget.tryConsume(
          RecoveryAction.retrySame,
          now: t0.add(const Duration(seconds: 22)),
        ),
        isTrue,
      );
      expect(budget.startedAt, t0.add(const Duration(seconds: 22)));
    });

    test('cancelled 阻止消耗，beginNewTask 清除取消标记', () {
      final DateTime t0 = DateTime(2026, 1, 1, 12);
      final RecoveryBudget budget = RecoveryBudget()..cancelled = true;
      expect(budget.tryConsume(RecoveryAction.retrySame, now: t0), isFalse);
      budget.beginNewTask();
      expect(budget.cancelled, isFalse);
      expect(budget.tryConsume(RecoveryAction.retrySame, now: t0), isTrue);
    });

    test('换线与重新解析共享同一份预算，上限用完即拒绝', () {
      final DateTime t0 = DateTime(2026, 1, 1, 12);
      final RecoveryBudget budget = RecoveryBudget();
      expect(
        budget.tryConsume(RecoveryAction.reResolveAddress, now: t0),
        isTrue,
      );
      expect(
        budget.tryConsume(RecoveryAction.reResolveAddress, now: t0),
        isTrue,
      );
      expect(
        budget.tryConsume(RecoveryAction.reResolveAddress, now: t0),
        isFalse,
      );
      expect(budget.tryConsume(RecoveryAction.switchLine, now: t0), isTrue);
      expect(budget.tryConsume(RecoveryAction.switchLine, now: t0), isTrue);
      expect(budget.tryConsume(RecoveryAction.switchLine, now: t0), isFalse);
      expect(budget.reResolves, 2);
      expect(budget.switches, 2);
    });
  });

  group('B2 刷新结果判定', () {
    test('空刷新结果被拒绝且保留原因', () {
      final PlayerContent current = _content(transport: _plan());
      final PlaybackRefreshResult r = planPlaybackRefresh(
        current: current,
        refreshed: const PlayerContent(parse: 0, url: ''),
      );
      expect(r.applied, isFalse);
      expect(r.content, isNull);
      expect(r.changed, isFalse);
      expect(r.error, '刷新返回了空播放地址');
    });

    test('url 为空时回退 playUrl 作为有效地址', () {
      final PlayerContent current = _content(transport: _plan());
      final PlaybackRefreshResult r = planPlaybackRefresh(
        current: current,
        refreshed: _content(url: '', playUrl: 'https://cdn.example/new.mp4'),
      );
      expect(r.applied, isTrue);
      expect(r.changed, isTrue);
      expect(r.error, isNull);
      expect(r.content?.playUrl, 'https://cdn.example/new.mp4');
    });

    test('URL / parse / Cookie / 格式 / 代理变化都标记 changed', () {
      final PlayerContent base = _content(
        header: const <String, String>{'Cookie': 'a=1'},
        transport: _plan(headers: const <String, String>{'Referer': 'r'}),
      );
      final List<PlayerContent> variants = <PlayerContent>[
        _content(
          url: 'https://cdn.example/v2.mp4',
          header: const <String, String>{'Cookie': 'a=1'},
          transport: _plan(headers: const <String, String>{'Referer': 'r'}),
        ),
        _content(
          parse: 1,
          header: const <String, String>{'Cookie': 'a=1'},
          transport: _plan(headers: const <String, String>{'Referer': 'r'}),
        ),
        _content(
          header: const <String, String>{'Cookie': 'a=2'},
          transport: _plan(headers: const <String, String>{'Referer': 'r'}),
        ),
        _content(
          header: const <String, String>{'Cookie': 'a=1'},
          transport: _plan(
            kind: MediaKind.hls,
            headers: const <String, String>{'Referer': 'r'},
            needsProxy: true,
            proxyReason: 'hls-rewrite',
            mimeHint: 'application/vnd.apple.mpegurl',
          ),
        ),
        _content(
          header: const <String, String>{'Cookie': 'a=1'},
          transport: _plan(
            headers: const <String, String>{'Referer': 'r'},
            needsProxy: true,
            proxyReason: 'needs-headers',
          ),
        ),
        _content(
          header: const <String, String>{'Cookie': 'a=1'},
          transport: _plan(
            url: 'http://127.0.0.1:12345/proxy',
            headers: const <String, String>{'Referer': 'r'},
          ),
        ),
      ];
      for (final PlayerContent variant in variants) {
        final PlaybackRefreshResult r = planPlaybackRefresh(
          current: base,
          refreshed: variant,
        );
        expect(r.applied, isTrue);
        expect(r.changed, isTrue);
      }
    });

    test('内容相同（header 顺序不同）不算变化', () {
      final PlayerContent base = _content(
        header: const <String, String>{'A': '1', 'Cookie': 'c=1'},
        transport: _plan(headers: const <String, String>{'B': '2', 'A': '1'}),
      );
      final PlayerContent same = _content(
        header: const <String, String>{'Cookie': 'c=1', 'A': '1'},
        transport: _plan(headers: const <String, String>{'A': '1', 'B': '2'}),
      );
      final PlaybackRefreshResult r = planPlaybackRefresh(
        current: base,
        refreshed: same,
      );
      expect(r.applied, isTrue);
      expect(r.changed, isFalse);
    });

    test('current 为空时有效刷新视为变化', () {
      final PlaybackRefreshResult r = planPlaybackRefresh(
        current: null,
        refreshed: _content(),
      );
      expect(r.applied, isTrue);
      expect(r.changed, isTrue);
    });

    test('签名包含敏感 header 值且排序稳定', () {
      final String a = playbackContentSignature(
        _content(header: const <String, String>{'Cookie': 'token=1', 'A': 'x'}),
      );
      final String b = playbackContentSignature(
        _content(header: const <String, String>{'A': 'x', 'Cookie': 'token=2'}),
      );
      expect(a, contains('Cookie:token=1'));
      expect(a, isNot(b));
    });
  });

  group('B2 多线路严格集匹配', () {
    test('exact 唯一命中：按集名对齐，与顺序无关', () {
      final EpisodeGroup target = _group('B', <String>['第3集', '第1集', '第2集']);
      final EpisodeMatchResult r = matchEpisodeInGroup(
        target,
        episodeName: '第2集',
      );
      expect(r.kind, EpisodeMatchKind.exact);
      expect(r.index, 2);
      expect(r.episode?.name, '第2集');
      expect(r.matched, isTrue);
    });

    test('写法不同但集号相同：normalized 命中', () {
      final EpisodeMatchResult a = matchEpisodeInGroup(
        _group('B', <String>['EP1', 'EP2', 'EP3']),
        episodeName: '第2集',
      );
      expect(a.kind, EpisodeMatchKind.normalized);
      expect(a.index, 1);
      expect(a.episode?.name, 'EP2');

      final EpisodeMatchResult b = matchEpisodeInGroup(
        _group('B', <String>['第1集 1080P', '第2集 1080P']),
        episodeName: 'S01E02',
      );
      expect(b.kind, EpisodeMatchKind.normalized);
      expect(b.index, 1);
      expect(b.episode?.name, '第2集 1080P');
    });

    test('目标集不存在 → unmatched，绝不回退第一集', () {
      final EpisodeGroup target = _group('B', <String>['EP1', 'EP2']);
      final EpisodeMatchResult r = matchEpisodeInGroup(
        target,
        episodeName: '第9集',
      );
      expect(r.kind, EpisodeMatchKind.unmatched);
      expect(r.episode, isNull);
      expect(r.index, isNull);
      expect(
        episodeInGroupAt(target, episodeName: '第9集', currentIndex: 0),
        isNull,
      );
      expect(
        episodeInGroupAt(target, episodeName: '第9集', currentIndex: 8),
        isNull,
      );
    });

    test('空线路或空集名 → unmatched', () {
      expect(
        matchEpisodeInGroup(_group('B', <String>[]), episodeName: '第1集').kind,
        EpisodeMatchKind.unmatched,
      );
      expect(
        matchEpisodeInGroup(
          _group('B', <String>['第1集']),
          episodeName: '   ',
        ).kind,
        EpisodeMatchKind.unmatched,
      );
    });

    test('归一化命中不唯一（歧义）→ unmatched', () {
      final EpisodeMatchResult r = matchEpisodeInGroup(
        _group('B', <String>['EP2', 'S01E02']),
        episodeName: '第2集',
      );
      expect(r.kind, EpisodeMatchKind.unmatched);
      expect(r.episode, isNull);
    });

    test('精确集名重复（歧义）→ unmatched', () {
      final EpisodeMatchResult r = matchEpisodeInGroup(
        _group('B', <String>['第2集', '第2集']),
        episodeName: '第2集',
      );
      expect(r.kind, EpisodeMatchKind.unmatched);
      expect(r.episode, isNull);
    });

    test('matchEpisodeIndex 严格匹配，无 fallback / 无首集兜底', () {
      expect(matchEpisodeIndex(<String>['EP1', 'S01E02', 'EP3'], '第2集'), 1);
      expect(matchEpisodeIndex(<String>['EP1', 'EP2'], '第9集'), -1);
      expect(matchEpisodeIndex(<String>['EP2', 'S01E02'], '第2集'), -1);
      expect(matchEpisodeIndex(const <String>[], '第1集'), -1);
      expect(matchEpisodeIndex(<String>['第1集'], '花絮'), -1);
    });
  });

  group('B2 PlayerView 静态守卫', () {
    test('不再静默回退首集，不再按换线路重置恢复预算', () {
      final String source = File('lib/ui/player/player_view.dart')
          .readAsStringSync();
      expect(source.contains('target.episodes[idx >= 0 ? idx : 0]'), isFalse);
      expect(source.contains('_recovery.resetOnNewAddress'), isFalse);
      expect(source.contains('matchEpisodeInGroup('), isTrue);
      expect(source.contains('_recovery.beginNewTask()'), isTrue);
      expect(source.contains('_recovery.tryConsume('), isTrue);
      expect(source.contains('planPlaybackRefresh('), isTrue);
      expect(source.contains('.read(catVodRepositoryProvider)'), isTrue);
      expect(source.contains('ref.refresh(playerProvider('), isFalse);
    });
  });
}
