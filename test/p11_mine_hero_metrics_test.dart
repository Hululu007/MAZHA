import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/ui/mine/mine_view.dart';
import 'package:material_ui/material_ui.dart';

/// 「我的」页订阅源概览卡：窄屏 / 大字号下 2×2 指标网格与真实数据行不溢出、
/// 不截断（R1.1-FINAL-CORRECTION：旧三列统计已并入概览卡底部 Wrap）。
void main() {
  Future<void> pump(WidgetTester tester, {required Size size, double scale = 1}) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: MediaQuery.withClampedTextScaling(
            minScaleFactor: scale,
            maxScaleFactor: scale,
            child: const Scaffold(body: MineView()),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('369dp × 2.0 字号：概览卡 2×2 指标与解析耗时/内核行均完整显示', (WidgetTester tester) async {
    await pump(tester, size: const Size(369, 1400), scale: 2.0);

    for (final String label in <String>[
      '订阅源总数',
      '正常连通',
      '异常不可用',
      '尚未检测',
      '解析耗时',
      '内核',
    ]) {
      final Finder finder = find.text(label);
      expect(finder, findsOneWidget, reason: label);
      // 不越出屏幕右缘（大字号下仍留在卡片内）。
      expect(tester.getRect(finder).right, lessThanOrEqualTo(369.5));
    }
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('393dp × 1.0 字号：2×2 指标两列同行、解析耗时与内核同一行', (WidgetTester tester) async {
    await pump(tester, size: const Size(393, 1400));

    final double totalTop = tester.getTopLeft(find.text('订阅源总数')).dy;
    final double okTop = tester.getTopLeft(find.text('正常连通')).dy;
    final double failedTop = tester.getTopLeft(find.text('异常不可用')).dy;
    final double pendingTop = tester.getTopLeft(find.text('尚未检测')).dy;
    expect((okTop - totalTop).abs(), lessThan(4));
    expect((pendingTop - failedTop).abs(), lessThan(4));
    expect(failedTop - totalTop, greaterThan(20));

    final double costTop = tester.getTopLeft(find.text('解析耗时')).dy;
    final double kernelTop = tester.getTopLeft(find.text('内核')).dy;
    expect((kernelTop - costTop).abs(), lessThan(12));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
