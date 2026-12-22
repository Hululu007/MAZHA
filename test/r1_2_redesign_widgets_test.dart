import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/ui/expressive/expressive_motion.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/widgets/choice_menu.dart';
import 'package:m3_catvod/ui/widgets/liquid_card_flow.dart';
import 'package:material_ui/material_ui.dart';

/// R1.2 新组件守卫：
/// * [showChoiceMenu] 的 FlClash 式锚定菜单：贴近触发控件、选中态明确、
///   点击立即返回并关闭、宽度落在统一区间；
/// * [LiquidCardFlow] 的卡内液态层：正常时持续流动，减少动效时停表静止。
void main() {
  testWidgets('ChoiceMenu 锚定菜单：靠近锚点弹出、选中带勾、点击立即关闭并返回', (
    WidgetTester tester,
  ) async {
    String? result;
    String selected = 'a';

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF006A6A)),
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.only(top: 140, right: 8),
              child: Builder(
                builder: (BuildContext context) => Builder(
                  builder: (BuildContext anchorContext) => GestureDetector(
                    onTap: () async {
                      final String? picked = await showChoiceMenu<String>(
                        context: context,
                        anchorContext: anchorContext,
                        selected: selected,
                        title: '选择方案',
                        options: const <ChoiceMenuOption<String>>[
                          ChoiceMenuOption<String>(value: 'a', label: '方案 A'),
                          ChoiceMenuOption<String>(value: 'b', label: '方案 B'),
                          ChoiceMenuOption<String>(value: 'c', label: '方案 C'),
                        ],
                      );
                      result = picked;
                      if (picked != null) selected = picked;
                    },
                    child: const Text('打开菜单'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开菜单'));
    await tester.pumpAndSettle();

    expect(find.text('选择方案'), findsOneWidget);
    expect(find.text('方案 A'), findsOneWidget);
    expect(find.text('方案 B'), findsOneWidget);
    expect(find.text('方案 C'), findsOneWidget);

    // 宽度统一：锚点文字很窄时仍按最小宽度（200）展开，菜单行 = 200 - 2*6 = 188。
    final Finder selectedRow = find.ancestor(
      of: find.text('方案 A'),
      matching: find.byType(MotionPressable),
    );
    expect(selectedRow, findsOneWidget);
    final Rect rowRect = tester.getRect(selectedRow);
    expect(rowRect.width, inInclusiveRange(180, 196));

    // 菜单出现在触发控件下方，而不是屏幕顶部或遮住锚点。
    final Rect anchorRect = tester.getRect(find.text('打开菜单'));
    expect(rowRect.top, greaterThanOrEqualTo(anchorRect.bottom));

    // 当前选中项有明确勾选，且只有一项。
    final Finder checks = find.byWidgetPredicate(
      (Widget w) => w is GlyphIcon && w.glyph == AppGlyphs.check,
    );
    expect(checks, findsOneWidget);

    // 点击另一项：立即返回并关闭菜单。
    await tester.tap(find.text('方案 B'));
    await tester.pumpAndSettle();
    expect(result, 'b');
    expect(find.text('方案 A'), findsNothing);
    expect(find.text('方案 B'), findsNothing);
  });

  testWidgets('ChoiceMenu 锚定菜单：底部空间不足时翻到锚点上方', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 420));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 20, right: 8),
              child: Builder(
                builder: (BuildContext context) => Builder(
                  builder: (BuildContext anchorContext) => GestureDetector(
                    onTap: () => showChoiceMenu<int>(
                      context: context,
                      anchorContext: anchorContext,
                      selected: 0,
                      options: const <ChoiceMenuOption<int>>[
                        ChoiceMenuOption<int>(value: 0, label: '选项 0'),
                        ChoiceMenuOption<int>(value: 1, label: '选项 1'),
                        ChoiceMenuOption<int>(value: 2, label: '选项 2'),
                      ],
                    ),
                    child: const Text('底部锚点'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('底部锚点'));
    await tester.pumpAndSettle();

    final Rect anchorRect = tester.getRect(find.text('底部锚点'));
    final Rect rowRect = tester.getRect(
      find.ancestor(
        of: find.text('选项 0'),
        matching: find.byType(MotionPressable),
      ),
    );
    expect(rowRect.bottom, lessThanOrEqualTo(anchorRect.top));
  });

  testWidgets('LiquidCardFlow：正常流动，减少动效时停表静止', (
    WidgetTester tester,
  ) async {
    final ColorScheme cs = ColorScheme.fromSeed(
      seedColor: const Color(0xFF006A6A),
    );

    Widget build({required bool reduce}) {
      return MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: reduce),
          child: SizedBox(
            width: 320,
            height: 120,
            child: LiquidCardFlow(
              colors: <Color>[cs.primary, cs.tertiary, cs.secondary],
              base: cs.surfaceContainerHigh,
              sheen: cs.onSurface,
              dark: false,
            ),
          ),
        ),
      );
    }

    await tester.pumpWidget(build(reduce: false));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(LiquidCardFlow), findsOneWidget);
    expect(tester.hasRunningAnimations, isTrue);

    await tester.pumpWidget(build(reduce: true));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(LiquidCardFlow), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
    expect(LiquidCardFlow.sampleFrames, 60);
    expect(LiquidCardFlow.degradeThresholdMs, 20.0);
  });
}
