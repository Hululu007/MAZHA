// P5-4-R1：Expressive 造型家族 + 画面比例即点即切 + 拖动波形。
//
// 这组用例只断言两件真事：
//   1. 形状来自**同一家族**并用真实手势驱动 morph（不是每键一个随机造型）；
//   2. 画面比例按确定性顺序即点即切（末尾回到开头），波形反馈只在拖动时存在，
//      松手立刻归零、不残留重绘。
//
// 反例必须失败：把按钮换成圆角矩形、把波形搬进静止态、把循环顺序写错，
// 都会让这里的断言红。

import 'dart:io';
import 'dart:ui' show PathMetric;

import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/ui/expressive/expressive_shape.dart';
import 'package:m3_catvod/ui/player/controller/player_facade.dart'
    show PlayerAspectMode;
import 'package:m3_catvod/ui/player/stage_v2/aspect_cycle.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_palette.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_progress.dart';
import 'package:material_ui/material_ui.dart';

/// 形状周长：形状变了周长必然变（相同尺寸下），比截图比对稳定。
double _perimeter(ExpressivePolygon shape, {double side = 52}) {
  final Path path = ExpressiveShapes.scaledPath(shape, Size(side, side));
  double total = 0;
  for (final PathMetric metric in path.computeMetrics()) {
    total += metric.length;
  }
  return total;
}

/// 当前被裁出来的轮廓周长（读控件真实的裁切结果，不读参数）。
double _clipPerimeter(WidgetTester tester) {
  final ClipPath clip = tester.widget<ClipPath>(find.byType(ClipPath).first);
  final Path path = clip.clipper!.getClip(const Size(52, 52));
  double total = 0;
  for (final PathMetric metric in path.computeMetrics()) {
    total += metric.length;
  }
  return total;
}

Widget _host(Widget child, {bool disableAnimations = false}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Scaffold(backgroundColor: const Color(0xFF000000), body: child),
    ),
  );
}

PlayerProgressPainter _painter(WidgetTester tester) {
  final CustomPaint paint = tester.widget<CustomPaint>(
    find
        .descendant(
          of: find.byType(RefProgressBar),
          matching: find.byType(CustomPaint),
        )
        .first,
  );
  return paint.painter! as PlayerProgressPainter;
}

Widget _bar({bool enabled = true, Duration buffered = Duration.zero}) {
  return RefProgressBar(
    position: const Duration(minutes: 1),
    duration: const Duration(minutes: 4),
    buffered: buffered,
    enabled: enabled,
    onSeek: (_) {},
  );
}

/// 源码文本（守卫用）。测试工作目录是仓库根。
String _src(String relativePath) => File(relativePath).readAsStringSync();

void main() {
  // R3：花瓣/Clover/Cookie 造型已被用户否决并移除（见 p5_4_r3_hud_test.dart 的 I1 守卫），
  // 本文件只保留仍然有效的「比例循环」与「拖动波形」两组行为断言。
  group('C 画面比例循环（即点即切）', () {
    test('C1 顺序是 自适应 → 16:9 → 4:3 → 充满，且末尾回到开头', () {
      expect(kPlayerAspectCycle, <PlayerAspectMode>[
        PlayerAspectMode.auto,
        PlayerAspectMode.ratio16x9,
        PlayerAspectMode.ratio4x3,
        PlayerAspectMode.fill,
      ]);
      expect(nextAspectMode(PlayerAspectMode.auto), PlayerAspectMode.ratio16x9);
      expect(
        nextAspectMode(PlayerAspectMode.ratio16x9),
        PlayerAspectMode.ratio4x3,
      );
      expect(nextAspectMode(PlayerAspectMode.ratio4x3), PlayerAspectMode.fill);
      expect(
        nextAspectMode(PlayerAspectMode.fill),
        PlayerAspectMode.auto,
        reason: '最后一档之后必须回到第一档',
      );
    });

    test('C2 走满一圈回到原点', () {
      PlayerAspectMode mode = PlayerAspectMode.auto;
      final List<PlayerAspectMode> seen = <PlayerAspectMode>[mode];
      for (int i = 0; i < kPlayerAspectCycle.length - 1; i++) {
        mode = nextAspectMode(mode);
        seen.add(mode);
      }
      expect(seen.toSet(), kPlayerAspectCycle.toSet());
      expect(nextAspectMode(mode), PlayerAspectMode.auto);
    });

    test('C3 只给一个档位时，下一档就是它自己（不越界、不抛异常）', () {
      expect(
        nextAspectMode(
          PlayerAspectMode.auto,
          order: <PlayerAspectMode>[PlayerAspectMode.fill],
        ),
        PlayerAspectMode.fill,
      );
    });

    test('C4 舞台用同一顺序表，比例入口即点即切（不再开面板）', () {
      final String stage = _src(
        'lib/ui/player/widgets/player_stage.dart',
      );
      expect(stage.contains('nextAspectMode(current)'), isTrue);
      expect(stage.contains('showPlayerAspectPanel('), isFalse);
      expect(stage.contains('_aspectCycling'), isTrue);
      expect(stage.contains('_locked'), isTrue);

      final String cycle = _src(
        'lib/ui/player/stage_v2/aspect_cycle.dart',
      );
      expect(cycle.contains('kPlayerAspectCycle'), isTrue);
      expect(cycle.contains('PlayerAspectMode.fill'), isTrue);
    });
  });

  group('D 拖动抓取态', () {
    testWidgets('D1 静止时没有抓取态、也没有持续重绘', (WidgetTester tester) async {
      await tester.pumpWidget(_host(Center(child: _bar())));
      await tester.pump(const Duration(milliseconds: 100));
      expect(_painter(tester).grab, lessThan(0.1));
      expect(_painter(tester).bubbleVisible, isFalse);
      expect(
        tester.binding.transientCallbackCount,
        0,
        reason: '不拖动时不应有动画在跑',
      );
    });

    testWidgets('D2 拖动时抓取态在推进、松手后回位并停表', (WidgetTester tester) async {
      await tester.pumpWidget(_host(Center(child: _bar())));
      final TestGesture gesture = await tester.startGesture(
        tester.getCenter(find.byType(RefProgressBar)),
      );
      await gesture.moveBy(const Offset(40, 0));
      await tester.pump();
      final double first = _painter(tester).grab;
      await tester.pump(const Duration(milliseconds: 60));
      final double second = _painter(tester).grab;
      expect(second, greaterThan(first), reason: '拖动中抓取态应在推进');
      await tester.pump(const Duration(milliseconds: 300));
      expect(_painter(tester).grab, greaterThan(0.9));
      expect(_painter(tester).bubbleVisible, isTrue);

      await gesture.up();
      await tester.pump();
      for (int i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(_painter(tester).grab, lessThan(0.05), reason: '抓取弹簧应回位');
      expect(_painter(tester).bubbleVisible, isFalse);
      // 再等一拍：若还有动画在空转，transientCallbackCount 会大于 0。
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        tester.binding.transientCallbackCount,
        0,
        reason: '松手后必须停表，不能继续空转',
      );
    });

    testWidgets('D3 禁用状态不响应拖动、不出现抓取态', (WidgetTester tester) async {
      await tester.pumpWidget(_host(Center(child: _bar(enabled: false))));
      final TestGesture gesture = await tester.startGesture(
        tester.getCenter(find.byType(RefProgressBar)),
      );
      await gesture.moveBy(const Offset(60, 0));
      await tester.pump(const Duration(milliseconds: 80));
      expect(_painter(tester).grab, 0);
      expect(_painter(tester).bubbleVisible, isFalse);
      await gesture.up();
      await tester.pump();
    });

    testWidgets('D4 真实数据不变：已播与缓冲仍来自入参', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(
          Center(
            child: _bar(buffered: const Duration(minutes: 3)),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      final PlayerProgressPainter painter = _painter(tester);
      expect(painter.fraction, closeTo(0.25, 0.001));
      expect(painter.bufferedFraction, closeTo(0.75, 0.001));
    });
  });
}
