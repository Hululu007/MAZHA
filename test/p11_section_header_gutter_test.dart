import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/ui/home/home_view.dart';
import 'package:material_ui/material_ui.dart';

/// R3：SectionHeader 的尾部按钮不再为内屏竖挂 Dock 让位。
/// 历史（P11）这里曾按 DockGutterScope 把「更多」整体左推。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('标题行尾部按钮贴右内边距 16，不随 Dock 变化', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(600, 300));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: <Locale>[Locale('zh'), Locale('en')],
        home: Scaffold(
          body: SectionHeader(title: '自检分类', trailing: Text('更多')),
        ),
      ),
    );
    await tester.pump();

    final double right = tester.getRect(find.text('更多')).right;
    expect(right, lessThanOrEqualTo(600 - 16 + 1));
    expect(right, greaterThan(600 - 16 - 60));
  });
}
