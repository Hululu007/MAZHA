import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show CustomPaint, MaterialApp, Scaffold, SizedBox, Center;

import 'package:m3_catvod/ui/player/player_timeline_stops.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_progress.dart';

final Duration _d = const Duration(minutes: 2); // 120s

PlayerTimelineStop _s(
  String id,
  Duration at, {
  PlayerStopSource source = PlayerStopSource.chapter,
  String title = '',
  PlayerStopValidity validity = PlayerStopValidity.valid,
}) {
  return PlayerTimelineStop(
    id: id,
    position: at,
    title: title,
    source: source,
    validity: validity,
  );
}

PlayerProgressPainter _progressPainter(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((CustomPaint p) => p.painter)
    .whereType<PlayerProgressPainter>()
    .first;

void main() {
  group('Stops 规范化：过滤 / 去重 / 排序', () {
    test('S1 无效状态、空 id、非正时间点与超出时长的点都被过滤', () {
      final List<PlayerTimelineStop> out = normalizePlayerStops(<PlayerTimelineStop>[
        _s('a', const Duration(seconds: 10)),
        _s('b', const Duration(seconds: 20), validity: PlayerStopValidity.invalid),
        _s('  ', const Duration(seconds: 30)),
        _s('c', Duration.zero),
        _s('d', const Duration(seconds: -1)),
        _s('e', _d),
        _s('f', const Duration(seconds: 121)),
        _s('g', const Duration(seconds: 90)),
      ], duration: _d);
      expect(out.map((PlayerTimelineStop s) => s.id), <String>['a', 'g']);
    });

    test('S2 时间点按升序排列，重复时间点保留输入顺序里的第一条', () {
      final List<PlayerTimelineStop> out = normalizePlayerStops(<PlayerTimelineStop>[
        _s('late', const Duration(seconds: 90)),
        _s('dup-first', const Duration(seconds: 30), title: '先到的'),
        _s('early', const Duration(seconds: 10)),
        _s('dup-second', const Duration(seconds: 30), title: '后到的'),
      ], duration: _d);
      expect(
        out.map((PlayerTimelineStop s) => s.id),
        <String>['early', 'dup-first', 'late'],
      );
      expect(out[1].title, '先到的');
    });

    test('S3 时长未知时没有可绘制 Stops', () {
      expect(
        normalizePlayerStops(<PlayerTimelineStop>[
          _s('a', const Duration(seconds: 10)),
        ], duration: Duration.zero),
        isEmpty,
      );
      expect(
        normalizePlayerStops(<PlayerTimelineStop>[
          _s('a', const Duration(seconds: 10)),
        ], duration: const Duration(seconds: -5)),
        isEmpty,
      );
    });

    test('S4 空输入返回空，且保留来源与可选标题', () {
      expect(normalizePlayerStops(const <PlayerTimelineStop>[], duration: _d), isEmpty);
      final List<PlayerTimelineStop> out = normalizePlayerStops(<PlayerTimelineStop>[
        _s('ad', const Duration(seconds: 15), source: PlayerStopSource.marker, title: '片头'),
        _s('x', const Duration(seconds: 45), source: PlayerStopSource.external),
      ], duration: _d);
      expect(out.first.source, PlayerStopSource.marker);
      expect(out.first.title, '片头');
      expect(out.last.source, PlayerStopSource.external);
      expect(out.last.title, '');
    });

    test('S5 时间点列表只输出规范化后的位置', () {
      final List<Duration> positions = resolvePlayerStopPositions(<PlayerTimelineStop>[
        _s('b', const Duration(seconds: 90)),
        _s('x', const Duration(seconds: 30), validity: PlayerStopValidity.invalid),
        _s('a', const Duration(seconds: 30)),
        _s('z', const Duration(seconds: 300)),
      ], duration: _d);
      expect(positions, <Duration>[
        const Duration(seconds: 30),
        const Duration(seconds: 90),
      ]);
    });

    test('S6 比例投影与时间成正比例，且落在 0..1', () {
      final List<double> fractions = playerStopFractions(<PlayerTimelineStop>[
        _s('mid', const Duration(seconds: 30)),
        _s('three', const Duration(seconds: 90)),
      ], duration: _d);
      expect(fractions, <double>[0.25, 0.75]);
    });

    test('S7 同一时间点不因来源不同而重复显示', () {
      final List<PlayerTimelineStop> out = normalizePlayerStops(<PlayerTimelineStop>[
        _s('m', const Duration(seconds: 40), source: PlayerStopSource.marker),
        _s('c', const Duration(seconds: 40), source: PlayerStopSource.chapter),
      ], duration: _d);
      expect(out, hasLength(1));
      expect(out.single.id, 'm');
    });
  });

  group('Stops 与进度条渲染的对接', () {
    testWidgets('S8 规范化结果可直接喂给 RefProgressBar 并映射到正确比例', (
      WidgetTester tester,
    ) async {
      final List<Duration> positions = resolvePlayerStopPositions(<PlayerTimelineStop>[
        _s('x', const Duration(seconds: 300)), // 越界：不显示
        _s('b', const Duration(seconds: 72)),
        _s('a', const Duration(seconds: 24)),
      ], duration: _d);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 400,
                child: RefProgressBar(
                  position: const Duration(seconds: 10),
                  duration: _d,
                  stops: positions,
                  onSeek: (Duration _) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(_progressPainter(tester).stops, <double>[0.2, 0.6]);
    });

    testWidgets('S9 无 Stops 数据时进度条按普通进度条渲染（刻度为空）', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 400,
                child: RefProgressBar(
                  position: const Duration(seconds: 10),
                  duration: _d,
                  onSeek: (Duration _) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(_progressPainter(tester).stops, isEmpty);
    });
  });
}
