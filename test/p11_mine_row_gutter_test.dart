import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/mine/mine_row.dart';

/// R3：我的页 MineRow 不再读取 DockGutterScope（右侧 16dp 固定），
/// 同时保留大字号不裁字的既有约束。
Future<Rect> _pump(
  WidgetTester tester, {
  required double textScale,
  String trailing = 'JS / Py / jar',
}) async {
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
      child: MaterialApp(
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const <Locale>[Locale('zh'), Locale('en')],
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 600,
              child: MineRow(
                glyph: AppGlyphs.chevronForward,
                label: '站源运行时诊断',
                trailing: trailing,
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return tester.getRect(find.text('站源运行时诊断'));
}

void main() {
  testWidgets('行尾值固定落在右内边距 16 之内（没有 Dock gutter）', (
    WidgetTester tester,
  ) async {
    await _pump(tester, textScale: 1);
    final Rect rowBox = tester.getRect(find.byType(MineRow));
    expect(rowBox.width, closeTo(600, 0.5));

    final double trailingRight = tester
        .getRect(find.text('JS / Py / jar'))
        .right;
    expect(trailingRight, lessThanOrEqualTo(rowBox.right - 16 + 0.5));
  });

  testWidgets('1.5 倍字号下标题换行也不裁字（行高自己长）', (
    WidgetTester tester,
  ) async {
    await _pump(tester, textScale: 1.5);

    final Size rowSize = tester.getSize(find.byType(MineRow));
    expect(rowSize.height, greaterThanOrEqualTo(58));

    // 标题两行都在行内：文字块的底边不超过行底边。
    final Rect labelBox = tester.getRect(find.text('站源运行时诊断'));
    final Rect rowBox = tester.getRect(find.byType(MineRow));
    expect(labelBox.bottom, lessThanOrEqualTo(rowBox.bottom + 0.5));
    expect(tester.takeException(), isNull);
  });
}
