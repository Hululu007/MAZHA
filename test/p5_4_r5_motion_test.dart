import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/ui/expressive/expressive_haptics.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_progress.dart';

Widget _host(Widget child, {required bool reduce}) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: Material(
      color: const Color(0xFF000000),
      child: Center(child: child),
    ),
  ),
);

double _wavePhase(WidgetTester tester) {
  return tester
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .map((CustomPaint c) => c.painter)
      .whereType<PlayerProgressPainter>()
      .first
      .wavePhase;
}

Widget _bar() => SizedBox(
  width: 400,
  child: RefProgressBar(
    position: const Duration(seconds: 30),
    duration: const Duration(seconds: 100),
    onSeek: (_) {},
  ),
);

void main() {
  setUp(ExpressiveHaptics.resetForTest);

  testWidgets('R1 Reduced Motion：拖动进度不启动持续波形（wavePhase 保持 0）', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_host(_bar(), reduce: true));
    // 先启用 reduce motion 的 MediaQuery 已被 ExpressiveSpringProfile 读取。
    final Offset center = tester.getCenter(find.byType(RefProgressBar));
    final TestGesture g = await tester.startGesture(
      center + const Offset(-100, 0),
    );
    await tester.pump();
    await g.moveBy(const Offset(200, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(_wavePhase(tester), 0, reason: '禁止无限循环波动');
    await g.up();
    await tester.pump(const Duration(milliseconds: 200));
  });

  testWidgets('R2 正常模式：同一手势会推进波形相位', (WidgetTester tester) async {
    await tester.pumpWidget(_host(_bar(), reduce: false));
    final Offset center = tester.getCenter(find.byType(RefProgressBar));
    final TestGesture g = await tester.startGesture(
      center + const Offset(-100, 0),
    );
    await tester.pump();
    await g.moveBy(const Offset(200, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(_wavePhase(tester), greaterThan(0));
    await g.up();
    await tester.pump(const Duration(milliseconds: 200));
  });
}
