import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/catvod/catvod_repository.dart';
import 'package:m3_catvod/catvod/route_context.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/ui/player/player_view.dart';

/// P10-H 真实站点逐站兼容性认证（仅 `--dart-define=M3_COMPAT_SWEEP=true` 构建）。
///
/// 它不是生产功能：按设备当前真实订阅的真实站点顺序逐站调用
/// home / category / search / detail / player，并把可解析的条目推入生产
/// PlayerView，用现有 `PLAYER state` 日志判断真实起播与位置推进。
/// 日志以 `COMPAT_SWEEP_*` 前缀输出到 logcat（I/flutter），由宿主 watcher 收集。
/// 可用 `M3_COMPAT_FROM` / `M3_COMPAT_TO`（1 起始的站点序号，含端点）只跑子集。
const bool kCompatSweep = bool.fromEnvironment('M3_COMPAT_SWEEP');

const Duration _stageTimeout = Duration(seconds: 25);
const Duration _detailTimeout = Duration(seconds: 30);
const Duration _searchTimeout = Duration(seconds: 30);
const Duration _playbackTimeout = Duration(seconds: 30);
const int _compatFrom = int.fromEnvironment('M3_COMPAT_FROM', defaultValue: 1);
const int _compatTo = int.fromEnvironment('M3_COMPAT_TO', defaultValue: 999);

bool _sweepStarted = false;

void _emit(String tag, Map<String, Object?> data) {
  debugPrint('COMPAT_SWEEP_$tag ${jsonEncode(data)}');
}

String _scrub(String input) {
  final String single = input.replaceAll('\r', ' ').replaceAll('\n', ' ');
  final String noUrl = single.replaceAll(RegExp(r'https?://\S+'), '<url>');
  if (noUrl.length <= 240) return noUrl;
  return '${noUrl.substring(0, 240)}…';
}

String _apiKind(String? api) {
  final String value = (api ?? '').trim();
  if (value.isEmpty) return 'empty';
  if (value.startsWith('csp_')) return 'csp';
  if (value.startsWith('js')) return 'js';
  if (value.startsWith('py')) return 'py';
  if (value.startsWith('http://') || value.startsWith('https://')) {
    return value.endsWith('.js') || value.contains('.js?')
        ? 'js-url'
        : 'http-url';
  }
  return 'other';
}

String _errorKind(Object error) {
  if (error is TimeoutException) return 'timeout';
  return error.runtimeType.toString();
}

String _playErrorKind(Object error) {
  final String s = error.toString();
  if (error is TimeoutException) return 'timeout';
  if (s.contains('安全校验') || s.contains('blocked')) return 'security';
  if (s.contains('网盘') || s.contains('夸克') || s.contains('quark')) return 'pan';
  if (s.contains('授权') || s.contains('登录') || s.contains('会员')) return 'auth';
  if (s.contains('解析')) return 'parse';
  return error.runtimeType.toString();
}

class _PlaybackWatch {
  _PlaybackWatch({
    required this.index,
    required this.run,
    required this.group,
    required this.siteKey,
    this.onVerified,
  });

  final int index;
  final int run;
  final int group;
  final String siteKey;
  final void Function(int pos, int dur)? onVerified;

  final Completer<void> done = Completer<void>();
  final Stopwatch sincePush = Stopwatch()..start();

  bool verified = false;
  int states = 0;
  int playingSamples = 0;
  int lastPos = 0;
  int lastDur = 0;
  int _lastPlayingPos = -1;
  String lastErr = '';

  static final RegExp _statePattern = RegExp(
    r'^PLAYER state\[(.*?)\]\s+pos=(\d+)\s+buf=(\d+)\s+dur=(\d+)\s+'
    r'init=(\w+)\s+playing=(\w+)\s+buffering=(\w+)\s+speed=([\d.eE+-]+)\s+'
    r'vol=([\d.eE+-]+)\s+err=(.*?)\s+aspect=',
  );

  void _appendErr(String text) {
    final String clean = _scrub(text);
    if (clean.isEmpty) return;
    if (lastErr.isEmpty) {
      lastErr = clean;
    } else if (!lastErr.contains(clean)) {
      lastErr = _scrub('$lastErr | $clean');
    }
  }

  void onMessage(String message) {
    if (message.startsWith('PLAYER init failed')) {
      _appendErr(message);
      if (!done.isCompleted) done.complete();
      return;
    }
    if (message.startsWith('PLAYER phase ') && message.contains('-> failed')) {
      final int diagAt = message.indexOf('diag=');
      _appendErr(diagAt >= 0 ? message.substring(diagAt + 5) : message);
      if (!done.isCompleted) done.complete();
      return;
    }
    if (!message.startsWith('PLAYER state[')) return;
    final RegExpMatch? match = _statePattern.firstMatch(message);
    if (match == null) return;
    states++;
    final int pos = int.tryParse(match.group(2) ?? '') ?? 0;
    final int dur = int.tryParse(match.group(4) ?? '') ?? 0;
    final bool playing = (match.group(6) ?? '') == 'true';
    final String err = (match.group(10) ?? '').trim();
    lastPos = pos;
    lastDur = dur;
    if (err.isNotEmpty) _appendErr(err);
    if (playing && pos > 0) {
      playingSamples++;
      if (_lastPlayingPos >= 0 && pos > _lastPlayingPos && !verified) {
        verified = true;
        onVerified?.call(pos, dur);
        if (!done.isCompleted) done.complete();
      }
      if (pos > _lastPlayingPos) _lastPlayingPos = pos;
    }
  }

  void finishWithoutVerification() {
    if (!done.isCompleted) done.complete();
  }
}

class _DebugHook {
  _DebugHook(this.tracker) : _original = debugPrint {
    debugPrint = _handle;
  }

  final _SweepTracker tracker;
  final DebugPrintCallback _original;

  void _handle(String? message, {int? wrapWidth}) {
    _original(message, wrapWidth: wrapWidth);
    if (message != null) tracker.onMessage(message);
  }

  void dispose() {
    debugPrint = _original;
  }
}

class _SweepTracker {
  _PlaybackWatch? current;

  void onMessage(String message) {
    current?.onMessage(message);
  }
}

Future<NavigatorState> _waitNavigator() async {
  for (int i = 0; i < 300; i++) {
    final NavigatorState? navigator = appNavigatorKey.currentState;
    if (navigator != null && navigator.mounted) return navigator;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  throw StateError('navigator not available');
}

Future<void> runCompatSweep(ProviderContainer container) async {
  if (_sweepStarted) return;
  _sweepStarted = true;

  final Stopwatch total = Stopwatch()..start();
  final _SweepTracker tracker = _SweepTracker();
  final _DebugHook hook = _DebugHook(tracker);
  try {
    // P10-H 的进度游标：pan 类守护 Spider 可能主动 finish Activity，
    // 重启后要从上次未完成的下一站继续，避免 49 站扫描永远卡回第 1 站。
    File? stateFile;
    final Map<String, Object?> state = <String, Object?>{
      'version': 1,
      'next': _compatFrom,
      'completed': <int>[],
      'aborted': <Map<String, Object?>>[],
      'running': null,
    };
    try {
      final Directory support = await getApplicationSupportDirectory();
      stateFile = File('${support.path}/compat_sweep_state.json');
      if (stateFile.existsSync()) {
        final Object? decoded = jsonDecode(stateFile.readAsStringSync());
        if (decoded is Map) {
          final List<int> done = <int>[];
          for (final Object? e
              in (decoded['completed'] as List? ?? const <Object?>[])) {
            if (e is num) done.add(e.toInt());
          }
          final List<Map<String, Object?>> aborted = <Map<String, Object?>>[];
          for (final Object? e
              in (decoded['aborted'] as List? ?? const <Object?>[])) {
            if (e is Map) aborted.add(Map<String, Object?>.from(e));
          }
          int next = (decoded['next'] as num?)?.toInt() ?? _compatFrom;
          final Object? running = decoded['running'];
          if (running is num && !done.contains(running.toInt())) {
            final int ri = running.toInt();
            aborted.add(<String, Object?>{
              'i': ri,
              'why': 'activity_closed_before_site_end',
              'at': DateTime.now().toIso8601String(),
            });
            _emit('ABORTED', <String, Object?>{
              'i': ri,
              'why': 'activity_closed_before_site_end',
            });
            next = ri + 1;
          }
          state['next'] = next;
          state['completed'] = done;
          state['aborted'] = aborted;
        }
      }
    } on Object catch (error) {
      _emit('STATE_ERROR', <String, Object?>{'em': _scrub(error.toString())});
    }
    int resumeFrom = (state['next'] as num?)?.toInt() ?? _compatFrom;
    if (resumeFrom < _compatFrom) resumeFrom = _compatFrom;
    final List<int> completed =
        (state['completed'] as List?)?.cast<int>() ?? <int>[];
    final List<Map<String, Object?>> aborted =
        ((state['aborted'] as List?) ?? const <Object?>[])
            .whereType<Map>()
            .map((Map e) => Map<String, Object?>.from(e))
            .toList();
    void persist() {
      state['completed'] = completed;
      state['aborted'] = aborted;
      state['next'] = resumeFrom;
      state['updated'] = DateTime.now().toIso8601String();
      try {
        stateFile?.parent.createSync(recursive: true);
        stateFile?.writeAsStringSync(jsonEncode(state));
      } on Object catch (error) {
        _emit('STATE_ERROR', <String, Object?>{'em': _scrub(error.toString())});
      }
    }

    _emit('BEGIN', <String, Object?>{
      'version': 3,
      'started': DateTime.now().toIso8601String(),
      'resume_from': resumeFrom,
      'completed': completed.length,
      'aborted': aborted.length,
    });
    final NavigatorState navigator = await _waitNavigator();
    final ParsedConfig? parsed = await container
        .read(activeSubscriptionConfigProvider.future)
        .timeout(const Duration(seconds: 150));
    if (parsed == null) {
      _emit('FATAL', <String, Object?>{'reason': 'no_active_config'});
      return;
    }
    final List<TvBoxSite> sites = parsed.config.sites;
    _emit('PLAN', <String, Object?>{
      'count': sites.length,
      'parses': parsed.config.parses.length,
      'lives': parsed.config.lives.length,
      'from': _compatFrom,
      'to': _compatTo,
      'resume_from': resumeFrom,
    });
    final CatVodRepository repo = container.read(catVodRepositoryProvider);
    int visited = 0;

    for (int i = 0; i < sites.length; i++) {
      final int index = i + 1;
      if (index < _compatFrom || index > _compatTo) continue;
      if (index < resumeFrom || completed.contains(index)) continue;
      state['running'] = index;
      persist();
      visited++;
      await _probeSite(
        index: index,
        site: sites[i],
        repo: repo,
        navigator: navigator,
        tracker: tracker,
      );
      if (!completed.contains(index)) completed.add(index);
      state['running'] = null;
      resumeFrom = index + 1;
      persist();
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    state['running'] = null;
    persist();
    _emit('DONE', <String, Object?>{
      'count': sites.length,
      'visited': visited,
      'from': _compatFrom,
      'to': _compatTo,
      'resume_from': resumeFrom,
      'ms': total.elapsedMilliseconds,
    });
  } on Object catch (error, stack) {
    _emit('FATAL', <String, Object?>{
      'ek': _errorKind(error),
      'em': _scrub(error.toString()),
      'stack': _scrub(stack.toString()),
    });
  } finally {
    tracker.current?.finishWithoutVerification();
    tracker.current = null;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    hook.dispose();
  }
}

Future<void> _probeSite({
  required int index,
  required TvBoxSite site,
  required CatVodRepository repo,
  required NavigatorState navigator,
  required _SweepTracker tracker,
}) async {
  final String siteKey = site.key;
  _emit('SITE', <String, Object?>{
    'i': index,
    'k': siteKey,
    'name': _scrub(site.name),
    't': site.type,
    's': site.searchable,
    'api': _apiKind(site.api),
    'hdr': site.header != null,
  });

  HomeContent? home;
  String homeSt = 'FAIL';
  String homeEk = '';
  String homeEm = '';
  int cats = 0;
  int homeList = 0;
  int homeMs = 0;
  final Stopwatch swHome = Stopwatch()..start();
  try {
    home = await repo.home(siteKey).timeout(_stageTimeout);
    homeMs = swHome.elapsedMilliseconds;
    cats = home.categories.length;
    homeList = home.list.length;
    homeSt = (cats > 0 || homeList > 0) ? 'PASS' : 'EMPTY';
  } on Object catch (error) {
    homeMs = swHome.elapsedMilliseconds;
    homeEk = _errorKind(error);
    homeEm = _scrub(error.toString());
  }
  _emit('HOME', <String, Object?>{
    'i': index,
    'st': homeSt,
    'cats': cats,
    'list': homeList,
    'ms': homeMs,
    if (homeEk.isNotEmpty) 'ek': homeEk,
    if (homeEm.isNotEmpty) 'em': homeEm,
  });

  // 取分类前 2 个候选：首个有内容的即为 PASS
  String catSt = 'NOT_APPLICABLE';
  String catEk = '';
  String catEm = '';
  List<Vod> catList = const <Vod>[];
  int catMs = 0;
  int catTried = 0;
  String catTid = '';
  if (home != null && home.categories.isNotEmpty) {
    catSt = 'EMPTY';
    for (final VodCategory category in home.categories.take(2)) {
      catTried++;
      if (catTid.isEmpty) catTid = category.typeId;
      final Stopwatch sw = Stopwatch()..start();
      try {
        final CategoryContent result = await repo
            .category(siteKey: siteKey, tid: category.typeId, page: 1)
            .timeout(_stageTimeout);
        catMs += sw.elapsedMilliseconds;
        if (result.list.isNotEmpty) {
          catList = result.list;
          catTid = category.typeId;
          catSt = 'PASS';
          break;
        }
      } on Object catch (error) {
        catMs += sw.elapsedMilliseconds;
        catSt = 'FAIL';
        catEk = _errorKind(error);
        catEm = _scrub(error.toString());
      }
    }
  }
  _emit('CAT', <String, Object?>{
    'i': index,
    'st': catSt,
    'tid': catTid,
    'tried': catTried,
    'list': catList.length,
    'ms': catMs,
    if (catEk.isNotEmpty) 'ek': catEk,
    if (catEm.isNotEmpty) 'em': catEm,
  });

  Vod? seedCandidate;
  if (home != null && home.list.isNotEmpty) {
    seedCandidate = home.list.first;
  } else if (catList.isNotEmpty) {
    seedCandidate = catList.first;
  }

  // 搜索：searchable=1 才测
  String searchSt = 'NOT_APPLICABLE';
  String searchEk = '';
  String searchEm = '';
  String keyword = '';
  List<Vod> searchList = const <Vod>[];
  int searchMs = 0;
  if (site.searchable == 1) {
    keyword = (seedCandidate?.vodName ?? '').trim();
    if (keyword.isEmpty) keyword = '多喜';
    if (keyword.length > 30) keyword = keyword.substring(0, 30);
    final Stopwatch sw = Stopwatch()..start();
    try {
      searchList = await repo
          .search(siteKey: siteKey, keyword: keyword)
          .timeout(_searchTimeout);
      searchMs = sw.elapsedMilliseconds;
      searchSt = searchList.isNotEmpty ? 'PASS' : 'EMPTY';
    } on Object catch (error) {
      searchMs = sw.elapsedMilliseconds;
      searchSt = 'FAIL';
      searchEk = _errorKind(error);
      searchEm = _scrub(error.toString());
    }
  }
  _emit('SEARCH', <String, Object?>{
    'i': index,
    'st': searchSt,
    'kw': keyword,
    'list': searchList.length,
    'ms': searchMs,
    if (searchEk.isNotEmpty) 'ek': searchEk,
    if (searchEm.isNotEmpty) 'em': searchEm,
  });

  // 候选池：搜索结果优先，其次首页、分类；最多 3 个，按 vodId 去重。
  final List<Vod> pool = <Vod>[];
  void addPool(Iterable<Vod> source) {
    for (final Vod v in source) {
      if (pool.length >= 3) return;
      final String id = v.vodId.trim();
      if (id.isEmpty) continue;
      if (pool.any((Vod e) => e.vodId == v.vodId)) continue;
      pool.add(v);
    }
  }

  addPool(searchList);
  if (home != null) addPool(home.list);
  addPool(catList);

  String detailSt = pool.isEmpty ? 'NOT_APPLICABLE' : 'EMPTY';
  String detailEk = '';
  String detailEm = '';
  int detailMs = 0;
  int detailTried = 0;
  int totalEps = 0;
  int detailGroups = 0;
  bool detailPassEmitted = false;

  int lineAttempts = 0;
  int lineOk = 0;
  int playAttempts = 0;
  String playSt = 'NOT_TESTED';
  String playEm = '';
  String playKind = '';

  for (int ci = 0; ci < pool.length; ci++) {
    if (playSt == 'PASS') break;
    final Vod candidate = pool[ci];
    detailTried++;
    final Stopwatch sw = Stopwatch()..start();
    Vod? detailVod;
    List<EpisodeGroup> groups = const <EpisodeGroup>[];
    try {
      detailVod = await repo
          .detail(siteKey, candidate.vodId)
          .timeout(_detailTimeout);
      detailMs += sw.elapsedMilliseconds;
      if (detailVod != null) {
        groups = detailVod.episodeGroups;
        if (groups.isNotEmpty) {
          detailSt = 'PASS';
          detailEk = '';
          detailEm = '';
          detailGroups = groups.length;
          int eps = 0;
          for (final EpisodeGroup group in groups) {
            eps += group.episodes.length;
          }
          totalEps = eps;
          _emit('DETAIL', <String, Object?>{
            'i': index,
            'st': 'PASS',
            'groups': groups.length,
            'episodes': eps,
            'tried': detailTried,
            'ms': detailMs,
          });
          detailPassEmitted = true;
        } else if (detailSt != 'PASS') {
          detailSt = 'EMPTY';
        }
      } else if (detailSt != 'PASS') {
        detailSt = 'EMPTY';
      }
    } on Object catch (error) {
      detailMs += sw.elapsedMilliseconds;
      detailEk = _errorKind(error);
      detailEm = _scrub(error.toString());
      if (detailSt != 'PASS') detailSt = 'FAIL';
    }
    if (detailVod == null || groups.isEmpty) continue;
    final Vod currentVod = detailVod;

    final List<_ResolvedLine> resolved = <_ResolvedLine>[];
    for (int gi = 0; gi < groups.length && gi < 5; gi++) {
      final EpisodeGroup group = groups[gi];
      Episode? ep;
      for (final Episode candidateEp in group.episodes) {
        if (candidateEp.url.trim().isNotEmpty) {
          ep = candidateEp;
          break;
        }
      }
      if (ep == null) {
        _emit('LINE', <String, Object?>{
          'i': index,
          'cand': ci,
          'g': gi,
          'flag': _scrub(group.flag),
          'st': 'EMPTY',
          'ms': 0,
        });
        continue;
      }
      lineAttempts++;
      final Stopwatch swLine = Stopwatch()..start();
      const int maxLineTries = 3;
      final String lineFlag = _scrub(group.flag);
      for (int attempt = 1; attempt <= maxLineTries; attempt++) {
        try {
          final PlayerContent content = await repo
              .player(siteKey: siteKey, flag: group.flag, id: ep.url)
              .timeout(_stageTimeout);
          final int ms = swLine.elapsedMilliseconds;
          final String kind = content.transport?.kind.name ?? 'none';
          if (content.url.trim().isEmpty) {
            _emit('LINE', <String, Object?>{
              'i': index,
              'cand': ci,
              'g': gi,
              'flag': lineFlag,
              'st': 'EMPTY',
              'parse': content.parse,
              'kind': kind,
              'urlLen': 0,
              'ms': ms,
            });
            break;
          }
          lineOk++;
          resolved.add(
            _ResolvedLine(
              groupIndex: gi,
              group: group,
              episode: ep,
              kind: kind,
              content: content,
            ),
          );
          _emit('LINE', <String, Object?>{
            'i': index,
            'cand': ci,
            'g': gi,
            'flag': lineFlag,
            'st': 'RESOLVED',
            'parse': content.parse,
            'kind': kind,
            'urlLen': content.url.trim().length,
            'ms': ms,
          });
          break;
        } on Object catch (error) {
          final String message = error.toString();
          final bool retryable =
              message.contains('源站忙') || message.contains('仍在执行');
          if (retryable && attempt < maxLineTries) {
            await Future<void>.delayed(const Duration(milliseconds: 1500));
            continue;
          }
          _emit('LINE', <String, Object?>{
            'i': index,
            'cand': ci,
            'g': gi,
            'flag': lineFlag,
            'st': 'FAIL',
            'ek': _playErrorKind(error),
            'tries': attempt,
            'ms': swLine.elapsedMilliseconds,
            'em': _scrub(message),
          });
          break;
        }
      }
    }

    for (int ri = 0; ri < resolved.length && ri < 2; ri++) {
      if (playAttempts >= 3) break;
      final _ResolvedLine line = resolved[ri];
      playAttempts++;
      final int runNo = playAttempts;
      final _PlaybackWatch watch = _PlaybackWatch(
        index: index,
        run: runNo,
        group: line.groupIndex,
        siteKey: siteKey,
        onVerified: (int pos, int dur) => _emit('PLAY_MARK', <String, Object?>{
          'i': index,
          'run': runNo,
          'k': siteKey,
          'g': line.groupIndex,
          'pos': pos,
          'dur': dur,
        }),
      );
      tracker.current = watch;
      Future<void>? routeFuture;
      String failure = '';
      try {
        final RouteContext ctx = RouteContext.fromRoute(
          null,
          siteKey: siteKey,
          flag: line.group.flag,
          episodeUrl: line.episode.url,
          vodId: currentVod.vodId,
          vodName: currentVod.vodName,
          vodPic: currentVod.vodPic,
        );
        routeFuture = navigator.push<void>(
          MaterialPageRoute<void>(
            builder: (_) => PlayerView(
              siteKey: siteKey,
              flag: line.group.flag,
              episodeId: line.episode.url,
              episodeUrl: line.episode.url,
              vodName: currentVod.vodName,
              episodeName: line.episode.name,
              vod: currentVod,
              route: ctx,
              initialContent: line.content,
            ),
          ),
        );
        unawaited(routeFuture.then<void>((_) {}, onError: (Object _) {}));
        bool timedOut = false;
        try {
          await watch.done.future.timeout(_playbackTimeout);
        } on TimeoutException {
          timedOut = true;
        }
        final bool passed = watch.verified;
        if (passed) {
          await Future<void>.delayed(const Duration(milliseconds: 3000));
        } else {
          failure = watch.lastErr.isNotEmpty
              ? watch.lastErr
              : (timedOut ? 'playback_timeout' : 'no_verified_position');
          await Future<void>.delayed(const Duration(milliseconds: 300));
        }
        _emit('PLAY', <String, Object?>{
          'i': index,
          'run': runNo,
          'cand': ci,
          'g': line.groupIndex,
          'st': passed ? 'PASS' : 'FAIL',
          'kind': line.kind,
          'states': watch.states,
          'samples': watch.playingSamples,
          'pos': watch.lastPos,
          'dur': watch.lastDur,
          'ms': watch.sincePush.elapsedMilliseconds,
          if (failure.isNotEmpty) 'em': failure,
        });
        if (passed) {
          playSt = 'PASS';
          playEm = '';
          playKind = line.kind;
        } else {
          playSt = 'FAIL';
          playEm = failure;
        }
      } on Object catch (error) {
        playSt = 'FAIL';
        playEm = _scrub(error.toString());
        _emit('PLAY', <String, Object?>{
          'i': index,
          'run': runNo,
          'cand': ci,
          'g': line.groupIndex,
          'st': 'FAIL',
          'ek': _playErrorKind(error),
          'em': playEm,
        });
      } finally {
        try {
          if (navigator.canPop()) navigator.pop();
        } on Object {
          // ignore
        }
        if (routeFuture != null) {
          try {
            await routeFuture.timeout(const Duration(seconds: 3));
          } on Object {
            // ignore
          }
        }
        await Future<void>.delayed(const Duration(milliseconds: 1100));
        tracker.current = null;
      }
      if (playSt == 'PASS') break;
    }
  }

  if (!detailPassEmitted) {
    _emit('DETAIL', <String, Object?>{
      'i': index,
      'st': detailSt,
      'groups': detailGroups,
      'episodes': totalEps,
      'tried': detailTried,
      'ms': detailMs,
      if (detailEk.isNotEmpty) 'ek': detailEk,
      if (detailEm.isNotEmpty) 'em': detailEm,
    });
  }

  _emit('SITE_END', <String, Object?>{
    'i': index,
    'k': siteKey,
    'home': homeSt,
    'cat': catSt,
    'search': searchSt,
    'detail': detailSt,
    'line_attempts': lineAttempts,
    'line_ok': lineOk,
    'play_runs': playAttempts,
    'play': playSt,
    'play_kind': playKind,
    if (playEm.isNotEmpty) 'em': playEm,
  });
}

class _ResolvedLine {
  const _ResolvedLine({
    required this.groupIndex,
    required this.group,
    required this.episode,
    required this.kind,
    required this.content,
  });

  final int groupIndex;
  final EpisodeGroup group;
  final Episode episode;
  final String kind;
  final PlayerContent content;
}
