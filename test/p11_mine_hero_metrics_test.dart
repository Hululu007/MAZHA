import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/ui/mine/mine_view.dart';
import 'package:material_ui/material_ui.dart';

/// 「我的」页 R1.2 紧凑状态卡：窄屏 / 大字号下三组统计不溢出、不越出右缘；
/// 1.0 字号下标题 → 刻度标签 → 底部统计的垂直层级清晰。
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

  testWidgets('369dp × 2.0 字号：状态卡三组统计完整显示且不越出屏幕', (WidgetTester tester) async {
    await pump(tester, size: const Size(369, 1400), scale: 2.0);

    for (final String label in <String>['订阅源概览', '正常连通', '异常不可用', '尚未检测']) {
      final Finder finder = find.text(label);
      expect(finder, findsOneWidget, reason: label);
      // 不越出屏幕右缘（大字号下仍留在卡片内）。
      expect(tester.getRect(finder).right, lessThanOrEqualTo(369.5));
    }
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('393dp × 1.0 字号：刻度标签与底部三组统计的层级顺序', (WidgetTester tester) async {
    await pump(tester, size: const Size(393, 1400));

    final double titleTop = tester.getTopLeft(find.text('订阅源概览')).dy;
    final double lowTop = tester.getTopLeft(find.text('较差')).dy;
    final double okTop = tester.getTopLeft(find.text('正常连通')).dy;
    final double failedTop = tester.getTopLeft(find.text('异常不可用')).dy;
    final double pendingTop = tester.getTopLeft(find.text('尚未检测')).dy;

    expect((okTop - failedTop).abs(), lessThan(4));
    expect((pendingTop - failedTop).abs(), lessThan(4));
    expect(lowTop, greaterThan(titleTop + 20));
    expect(okTop, greaterThan(lowTop));

    // 刻度标签中段与高段（差/一般/优秀）在同一行。
    expect(
      (tester.getTopLeft(find.text('一般').last).dy - lowTop).abs(),
      lessThan(4),
    );
    expect(
      (tester.getTopLeft(find.text('优秀')).dy - lowTop).abs(),
      lessThan(4),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
