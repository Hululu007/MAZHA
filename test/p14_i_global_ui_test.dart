import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Tristate;

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/ui/expressive/expressive_buttons.dart';
import 'package:m3_catvod/ui/expressive/expressive_chips.dart';
import 'package:m3_catvod/ui/expressive/expressive_motion.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget child, {double textScale = 1, bool reduceMotion = false}) {
  return MaterialApp(
    theme: ThemeData(
      colorSchemeSeed: const Color(0xFFB3123F),
      brightness: Brightness.dark,
      useMaterial3: true,
    ),
    builder: (BuildContext context, Widget? child) {
      return MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reduceMotion,
        ),
        child: child!,
      );
    },
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: child,
          ),
        ),
      ),
    ),
  );
}

SemanticsData _semantics(WidgetTester tester, Finder finder) =>
    tester.getSemantics(finder).getSemanticsData();

double _luminance(Color color) {
  double channel(double value) => value <= 0.03928
      ? value / 12.92
      : math.pow((value + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}

double _contrast(Color a, Color b) {
  final double la = _luminance(a);
  final double lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  testWidgets('按钮只暴露一个完整语义节点，加载/禁用态不报可操作', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    int taps = 0;
    await tester.pumpWidget(
      _host(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ExpressiveButton(
              key: const Key('p14i-button-enabled'),
              label: '播放',
              onPressed: () => taps++,
            ),
            ExpressiveButton(
              key: const Key('p14i-button-loading'),
              label: '保存',
              loading: true,
              onPressed: () => taps++,
            ),
            const ExpressiveButton(
              key: Key('p14i-button-disabled'),
              label: '禁用',
              onPressed: null,
            ),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.bySemanticsLabel('播放'), findsOneWidget);
    final SemanticsData enabled = _semantics(
      tester,
      find.byKey(const Key('p14i-button-enabled')),
    );
    expect(enabled.label, '播放');
    expect(enabled.flagsCollection.isButton, isTrue);
    expect(enabled.flagsCollection.isEnabled, Tristate.isTrue);
    expect(enabled.hasAction(SemanticsAction.tap), isTrue);

    expect(find.bySemanticsLabel('保存，进行中'), findsOneWidget);
    final SemanticsData loading = _semantics(
      tester,
      find.byKey(const Key('p14i-button-loading')),
    );
    expect(loading.label, '保存，进行中');
    expect(loading.flagsCollection.isEnabled, Tristate.isFalse);
    expect(loading.hasAction(SemanticsAction.tap), isFalse);

    expect(find.bySemanticsLabel('禁用'), findsOneWidget);
    final SemanticsData disabled = _semantics(
      tester,
      find.byKey(const Key('p14i-button-disabled')),
    );
    expect(disabled.label, '禁用');
    expect(disabled.flagsCollection.isEnabled, Tristate.isFalse);
    expect(disabled.hasAction(SemanticsAction.tap), isFalse);

    await tester.tap(find.byKey(const Key('p14i-button-enabled')));
    await tester.pump(const Duration(milliseconds: 120));
    expect(taps, 1);
    await tester.tap(find.byKey(const Key('p14i-button-loading')));
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tap(find.byKey(const Key('p14i-button-disabled')));
    await tester.pump(const Duration(milliseconds: 120));
    expect(taps, 1);
    handle.dispose();
  });

  testWidgets('旧版图标按钮的 tooltip 标签与 selected 共用一个节点', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    int taps = 0;
    await tester.pumpWidget(
      _host(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ExpressiveIconButton(
              key: const Key('p14i-icon-selected'),
              icon: const Icon(Icons.star_rounded),
              tooltip: '收藏',
              selected: true,
              onPressed: () => taps++,
            ),
            const ExpressiveIconButton(
              key: Key('p14i-icon-disabled'),
              icon: Icon(Icons.star_border_rounded),
              tooltip: '禁用图标',
              onPressed: null,
            ),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.bySemanticsLabel('收藏'), findsOneWidget);
    final SemanticsData selected = _semantics(
      tester,
      find.byKey(const Key('p14i-icon-selected')),
    );
    expect(selected.label, '收藏');
    expect(selected.flagsCollection.isButton, isTrue);
    expect(selected.flagsCollection.isSelected, Tristate.isTrue);
    expect(selected.flagsCollection.isEnabled, Tristate.isTrue);
    expect(selected.hasAction(SemanticsAction.tap), isTrue);

    expect(find.bySemanticsLabel('禁用图标'), findsOneWidget);
    final SemanticsData disabled = _semantics(
      tester,
      find.byKey(const Key('p14i-icon-disabled')),
    );
    expect(disabled.flagsCollection.isEnabled, Tristate.isFalse);
    expect(disabled.flagsCollection.isSelected, Tristate.isFalse);
    expect(disabled.hasAction(SemanticsAction.tap), isFalse);

    await tester.tap(find.byKey(const Key('p14i-icon-selected')));
    await tester.pumpAndSettle();
    expect(taps, 1);
    handle.dispose();
  });

  testWidgets('标签的 label/count/selected/loading 合并在唯一语义节点', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    int taps = 0;
    await tester.pumpWidget(
      _host(
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            ExpressiveChip(
              key: const Key('p14i-chip-selected'),
              label: '来源',
              count: 3,
              selected: true,
              onTap: () => taps++,
            ),
            ExpressiveChip(
              key: const Key('p14i-chip-disabled'),
              label: '禁用项',
              enabled: false,
              onTap: () => taps++,
            ),
            ExpressiveChip(
              key: const Key('p14i-chip-loading'),
              label: '加载',
              count: 2,
              loading: true,
              onTap: () => taps++,
            ),
            const ExpressiveChip(
              key: Key('p14i-chip-status'),
              label: '状态',
              count: 4,
              role: ExpressiveChipRole.status,
            ),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.bySemanticsLabel('来源，3'), findsOneWidget);
    final SemanticsData selected = _semantics(
      tester,
      find.byKey(const Key('p14i-chip-selected')),
    );
    expect(selected.label, '来源，3');
    expect(selected.flagsCollection.isButton, isTrue);
    expect(selected.flagsCollection.isSelected, Tristate.isTrue);
    expect(selected.flagsCollection.isEnabled, Tristate.isTrue);
    expect(selected.hasAction(SemanticsAction.tap), isTrue);

    expect(find.bySemanticsLabel('禁用项'), findsOneWidget);
    final SemanticsData disabled = _semantics(
      tester,
      find.byKey(const Key('p14i-chip-disabled')),
    );
    expect(disabled.label, '禁用项');
    expect(disabled.flagsCollection.isEnabled, Tristate.isFalse);
    expect(disabled.hasAction(SemanticsAction.tap), isFalse);

    expect(find.bySemanticsLabel('加载，2，进行中'), findsOneWidget);
    final SemanticsData loading = _semantics(
      tester,
      find.byKey(const Key('p14i-chip-loading')),
    );
    expect(loading.label, '加载，2，进行中');
    expect(loading.flagsCollection.isEnabled, Tristate.isFalse);
    expect(loading.hasAction(SemanticsAction.tap), isFalse);

    expect(find.bySemanticsLabel('状态，4'), findsOneWidget);
    final SemanticsData status = _semantics(
      tester,
      find.byKey(const Key('p14i-chip-status')),
    );
    expect(status.label, '状态，4');
    expect(status.flagsCollection.isButton, isFalse);
    expect(status.hasAction(SemanticsAction.tap), isFalse);
    expect(
      find.descendant(
        of: find.byKey(const Key('p14i-chip-status')),
        matching: find.byType(MotionPressable),
      ),
      findsNothing,
    );
    expect(find.bySemanticsLabel('3'), findsNothing);
    expect(find.bySemanticsLabel('2'), findsNothing);

    await tester.tap(find.byKey(const Key('p14i-chip-selected')));
    await tester.pump(const Duration(milliseconds: 120));
    expect(taps, 1);
    handle.dispose();
  });

  testWidgets('可移除标签把「移除」保留为独立按钮并只触发移除回调', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    int chipTaps = 0;
    int removeTaps = 0;
    await tester.pumpWidget(
      _host(
        ExpressiveChip(
          key: const Key('p14i-chip-input'),
          label: '已选标签',
          role: ExpressiveChipRole.input,
          onTap: () => chipTaps++,
          onRemove: () => removeTaps++,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.bySemanticsLabel('已选标签'), findsOneWidget);
    expect(
      _semantics(tester, find.byKey(const Key('p14i-chip-input'))).label,
      '已选标签',
    );
    expect(find.bySemanticsLabel('移除'), findsOneWidget);
    final Finder remove = find.byWidgetPredicate(
      (Widget widget) => widget is Semantics && widget.properties.label == '移除',
    );
    expect(remove, findsOneWidget);
    final SemanticsData removeData = _semantics(tester, remove);
    expect(removeData.label, '移除');
    expect(removeData.flagsCollection.isButton, isTrue);
    expect(removeData.flagsCollection.isEnabled, Tristate.isTrue);
    expect(removeData.hasAction(SemanticsAction.tap), isTrue);

    await tester.tap(remove);
    await tester.pumpAndSettle();
    expect(removeTaps, 1);
    expect(chipTaps, 0);
    handle.dispose();
  });

  testWidgets('标签组选中状态与标签同节点，切换后 selected 移动到新选项', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    Set<String> selected = <String>{'B'};
    await tester.pumpWidget(
      _host(
        SizedBox(
          width: 360,
          child: StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) {
              return ExpressiveChipGroup<String>(
                values: const <String>['A', 'B'],
                labelOf: (String value) => '选项$value',
                semanticLabelOf: (String value) => '来源$value',
                selected: selected,
                scrollable: false,
                onChanged: (Set<String> next) {
                  setState(() => selected = next);
                },
              );
            },
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.bySemanticsLabel('来源A'), findsOneWidget);
    expect(find.bySemanticsLabel('来源B'), findsOneWidget);
    expect(find.bySemanticsLabel('选项A'), findsNothing);
    final SemanticsData a = _semantics(tester, find.bySemanticsLabel('来源A'));
    final SemanticsData b = _semantics(tester, find.bySemanticsLabel('来源B'));
    expect(a.flagsCollection.isSelected, Tristate.isFalse);
    expect(b.flagsCollection.isSelected, Tristate.isTrue);
    expect(a.flagsCollection.isButton, isTrue);

    await tester.tap(find.text('选项A'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(selected, <String>{'A'});
    expect(
      _semantics(
        tester,
        find.bySemanticsLabel('来源A'),
      ).flagsCollection.isSelected,
      Tristate.isTrue,
    );
    expect(
      _semantics(
        tester,
        find.bySemanticsLabel('来源B'),
      ).flagsCollection.isSelected,
      Tristate.isFalse,
    );
    handle.dispose();
  });

  testWidgets('相连按钮组每段有独立语义节点且最小高度为 48dp', (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    int selected = 0;
    await tester.pumpWidget(
      _host(
        SizedBox(
          width: 320,
          child: StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) {
              return ExpressiveConnectedGroup<int>(
                values: const <int>[0, 1, 2],
                labels: const <String>['标清', '高清', '超清'],
                selected: selected,
                onChanged: (int value) => setState(() => selected = value),
              );
            },
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.bySemanticsLabel('标清'), findsOneWidget);
    expect(find.bySemanticsLabel('高清'), findsOneWidget);
    final SemanticsData hd = _semantics(tester, find.bySemanticsLabel('高清'));
    expect(hd.label, '高清');
    expect(hd.flagsCollection.isButton, isTrue);
    expect(hd.flagsCollection.isSelected, Tristate.isFalse);
    expect(hd.hasAction(SemanticsAction.tap), isTrue);
    expect(
      tester.getSize(find.byType(ExpressiveConnectedGroup<int>)).height,
      greaterThanOrEqualTo(ExpressiveTokens.minTapTarget),
    );

    await tester.tap(find.text('超清'));
    await tester.pumpAndSettle();
    expect(selected, 2);
    expect(
      _semantics(
        tester,
        find.bySemanticsLabel('超清'),
      ).flagsCollection.isSelected,
      Tristate.isTrue,
    );
    expect(
      _semantics(
        tester,
        find.bySemanticsLabel('标清'),
      ).flagsCollection.isSelected,
      Tristate.isFalse,
    );
    handle.dispose();
  });

  testWidgets('键盘 Tab 聚焦后 Enter/Space 触发按钮并显示焦点环', (WidgetTester tester) async {
    final FocusHighlightStrategy oldStrategy =
        FocusManager.instance.highlightStrategy;
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    int taps = 0;
    try {
      await tester.pumpWidget(
        _host(ExpressiveButton(label: '键盘激活', onPressed: () => taps++)),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('motion-pressable-focus-ring')),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(taps, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(taps, 2);
    } finally {
      FocusManager.instance.highlightStrategy = oldStrategy;
    }
  });

  testWidgets('200% 字号下按钮、标签、状态丸与分段组增高且不溢出', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _host(
        SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              ExpressiveButton(label: '播放并加入稍后观看的长文案', onPressed: () {}),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  ExpressiveChip(label: '来源', count: 12, onTap: () {}),
                  ExpressiveChip(label: '非常长的筛选条件名称超长', onTap: () {}),
                  const ExpressiveStatusPill(label: '状态', count: 3),
                ],
              ),
              const SizedBox(height: 16),
              ExpressiveConnectedGroup<int>(
                values: const <int>[0, 1, 2],
                labels: const <String>['标清频道', '高清蓝光', '超清原盘'],
                selected: 0,
                onChanged: (int value) {},
              ),
              const SizedBox(height: 16),
              ExpressiveChip(
                label: '已选标签',
                role: ExpressiveChipRole.input,
                onTap: () {},
                onRemove: () {},
              ),
            ],
          ),
        ),
        textScale: 2,
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(ExpressiveButton)).height,
      greaterThan(ExpressiveTokens.controlHeightMd),
    );
    expect(
      tester.getSize(find.byType(ExpressiveConnectedGroup<int>)).height,
      greaterThanOrEqualTo(ExpressiveTokens.minTapTarget),
    );
    expect(
      tester.getSize(find.byType(ExpressiveStatusPill)).height,
      greaterThanOrEqualTo(ExpressiveTokens.minTapTarget),
    );
  });

  testWidgets('减少动效时相连组选中指示器直接跳位', (WidgetTester tester) async {
    await tester.pumpWidget(
      _host(
        SizedBox(
          width: 320,
          child: ExpressiveConnectedGroup<int>(
            values: const <int>[0, 1],
            labels: const <String>['A', 'B'],
            selected: 0,
            onChanged: (int value) {},
          ),
        ),
        reduceMotion: true,
      ),
    );
    final AnimatedPositioned indicator = tester.widget<AnimatedPositioned>(
      find.descendant(
        of: find.byType(ExpressiveConnectedGroup<int>),
        matching: find.byType(AnimatedPositioned),
      ),
    );
    expect(indicator.duration, Duration.zero);
  });

  test('明暗主题下共享按钮/标签/状态丸文字对比度不低于 4.5:1', () {
    final List<String> failures = <String>[];
    for (final Brightness brightness in <Brightness>[
      Brightness.light,
      Brightness.dark,
    ]) {
      final ColorScheme cs = ColorScheme.fromSeed(
        seedColor: const Color(0xFFB3123F),
        brightness: brightness,
      );
      final List<(String, Color, Color)> pairs = <(String, Color, Color)>[
        (
          '主按钮',
          ExpressiveColors.onFilled(cs),
          ExpressiveColors.filledContainer(cs),
        ),
        (
          '次按钮',
          ExpressiveColors.onTonal(cs),
          ExpressiveColors.tonalContainer(cs),
        ),
        (
          '抬升按钮',
          ExpressiveColors.onElevated(cs),
          ExpressiveColors.elevatedContainer(cs),
        ),
        ('描边/文字按钮', ExpressiveColors.outlinedText(cs), cs.surface),
        ('未选标签', cs.onSurfaceVariant, cs.surfaceContainerHigh),
        ('选中标签', cs.onSecondaryContainer, cs.secondaryContainer),
      ];
      for (final ExpressiveStatusTone tone in <ExpressiveStatusTone>[
        ExpressiveStatusTone.neutral,
        ExpressiveStatusTone.accent,
        ExpressiveStatusTone.success,
        ExpressiveStatusTone.warning,
        ExpressiveStatusTone.danger,
        ExpressiveStatusTone.outline,
      ]) {
        final (Color bg, Color fg, Color? _) = expressiveStatusColors(cs, tone);
        pairs.add(('状态丸 ${tone.name}', fg, Color.alphaBlend(bg, cs.surface)));
      }
      for (final (String name, Color fg, Color bg) in pairs) {
        final double ratio = _contrast(fg, bg);
        if (ratio < 4.5) {
          failures.add(
            '${brightness.name} $name = ${ratio.toStringAsFixed(2)}',
          );
        }
      }
    }
    expect(failures, isEmpty, reason: failures.join('; '));
  });

  test('源码守卫：共享组件关闭手势层语义并使用单一外置语义', () {
    final String motion = File('lib/ui/expressive/expressive_motion.dart')
        .readAsStringSync();
    final String buttons = File('lib/ui/expressive/expressive_buttons.dart')
        .readAsStringSync();
    final String chips = File('lib/ui/expressive/expressive_chips.dart')
        .readAsStringSync();

    expect(motion, contains('this.includeSemantics = true'));
    expect(motion, contains('FocusableActionDetector'));
    expect(motion, contains('LogicalKeyboardKey.enter'));
    expect(motion, contains('excludeFromSemantics: true'));
    expect(buttons, contains('includeSemantics: false'));
    expect(buttons, contains("label: loading ? '\$label，进行中' : label"));
    expect(chips, contains('includeSemantics: false'));
    expect(chips, contains('explicitChildNodes: canRemove'));
    expect(chips, contains('ExcludeSemantics(child: body)'));
  });
}
