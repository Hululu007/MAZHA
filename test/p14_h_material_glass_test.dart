import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/dev/material_glass/material_glass.dart';
import 'package:m3_catvod/dev/material_glass/material_glass_page.dart';
import 'package:m3_catvod/theme/app_theme.dart';
import 'package:m3_catvod/theme/color_scheme.dart';
import 'package:m3_catvod/theme/theme_style.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/liquid_glass.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:material_ui/material_ui.dart';

ColorScheme _scheme() {
  return resolveColorScheme(
    brightness: Brightness.dark,
    seed: const Color(kDefaultPrimaryColor),
    style: ColorStyle.vivid,
    pureBlack: true,
  );
}

double _contrast(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  final double lighter = la > lb ? la : lb;
  final double darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

Future<ValueNotifier<MaterialGlassTier>> _pumpPrototype(
  WidgetTester tester, {
  Size size = const Size(707, 822.9),
  MaterialGlassTier tier = MaterialGlassTier.standard,
  bool systemReduceMotion = false,
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final ValueNotifier<MaterialGlassTier> tierValue =
      ValueNotifier<MaterialGlassTier>(tier);
  addTearDown(tierValue.dispose);
  final ColorScheme scheme = _scheme();

  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(brightness: Brightness.dark, colorScheme: scheme),
      builder: (BuildContext context, Widget? child) {
        return ValueListenableBuilder<MaterialGlassTier>(
          valueListenable: tierValue,
          child: child ?? const SizedBox.shrink(),
          builder:
              (BuildContext context, MaterialGlassTier current, Widget? page) {
                final bool enabled = current != MaterialGlassTier.solid;
                return MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    disableAnimations: systemReduceMotion,
                    textScaler: TextScaler.linear(textScale),
                  ),
                  child: LiquidGlassScope(
                    enabled: enabled,
                    quality: current == MaterialGlassTier.ultra
                        ? LiquidGlassQuality.ultra
                        : LiquidGlassQuality.standard,
                    child: page ?? const SizedBox.shrink(),
                  ),
                );
              },
        );
      },
      home: MaterialGlassPrototypePage(tier: tierValue),
    ),
  );
  await tester.pump();
  return tierValue;
}

Future<void> _openReview(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('material-glass-review-button')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  expect(find.byKey(const Key('material-glass-review-sheet')), findsOneWidget);
}

Future<void> _closeReview(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('material-glass-review-close')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  expect(find.byKey(const Key('material-glass-review-sheet')), findsNothing);
}

void main() {
  testWidgets('MaterialGlass 仅在 scope 开启且未回退时使用玻璃，其余路径为不透明表面', (
    WidgetTester tester,
  ) async {
    final ColorScheme scheme = _scheme();
    Future<void> pump({
      required bool enabled,
      required bool forceFallback,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(
            brightness: Brightness.dark,
            colorScheme: scheme,
          ),
          home: Scaffold(
            backgroundColor: scheme.surface,
            body: Center(
              child: SizedBox(
                width: 300,
                child: LiquidGlassScope(
                  enabled: enabled,
                  child: MaterialGlass(
                    forceFallback: forceFallback,
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      '面板',
                      style: TextStyle(color: scheme.onSurface),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    await pump(enabled: true, forceFallback: false);
    expect(find.byType(LiquidGlass), findsOneWidget);
    expect(find.text('面板'), findsOneWidget);

    await pump(enabled: false, forceFallback: false);
    expect(find.byType(LiquidGlass), findsNothing);
    expect(find.text('面板'), findsOneWidget);
    final Material fallbackMaterial = tester.widget<Material>(
      find.descendant(
        of: find.byType(MaterialGlass),
        matching: find.byType(Material),
      ),
    );
    expect(fallbackMaterial.color, SurfaceLevel.block.colorOf(scheme));

    await pump(enabled: true, forceFallback: true);
    expect(find.byType(LiquidGlass), findsNothing);
    expect(find.text('面板'), findsOneWidget);
    final Material forcedMaterial = tester.widget<Material>(
      find.descendant(
        of: find.byType(MaterialGlass),
        matching: find.byType(Material),
      ),
    );
    expect(forcedMaterial.color, SurfaceLevel.block.colorOf(scheme));
  });

  testWidgets('默认播放器只有顶栏/底部两个玻璃面板，主要操作达到 48dp 且有语义', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await _pumpPrototype(tester);

    expect(find.byKey(const Key('material-glass-top-bar')), findsOneWidget);
    expect(find.byKey(const Key('material-glass-bottom-deck')), findsOneWidget);
    expect(find.byType(LiquidGlass), findsNWidgets(2));
    expect(
      find.descendant(
        of: find.byKey(const Key('material-glass-top-bar')),
        matching: find.byType(LiquidGlass),
      ),
      findsOneWidget,
    );

    final Size playSize = tester.getSize(
      find.byKey(const Key('material-glass-play-pause')),
    );
    final Size reviewSize = tester.getSize(
      find.byKey(const Key('material-glass-review-button')),
    );
    expect(playSize.width, greaterThanOrEqualTo(48));
    expect(playSize.height, greaterThanOrEqualTo(48));
    expect(reviewSize.width, greaterThanOrEqualTo(48));
    expect(reviewSize.height, greaterThanOrEqualTo(48));
    expect(find.bySemanticsLabel('暂停'), findsOneWidget);
    expect(find.bySemanticsLabel('打开评审面板'), findsOneWidget);

    final Rect playRect = tester.getRect(
      find.byKey(const Key('material-glass-play-pause')),
    );
    final Rect rateRect = tester.getRect(
      find.byKey(const Key('material-glass-rate')),
    );
    final Rect reviewRect = tester.getRect(
      find.byKey(const Key('material-glass-review-button')),
    );
    expect(
      (rateRect.center.dy - playRect.center.dy).abs(),
      lessThanOrEqualTo(1),
    );
    expect(
      (reviewRect.center.dy - playRect.center.dy).abs(),
      lessThanOrEqualTo(1),
    );
    expect(rateRect.width, lessThan(120));
    expect(reviewRect.width, lessThan(120));

    await tester.tap(find.byKey(const Key('material-glass-play-pause')));
    await tester.pump();
    expect(find.bySemanticsLabel('播放'), findsOneWidget);

    await tester.tap(find.byKey(const Key('material-glass-rate')));
    await tester.pump();
    expect(find.text('1.25×'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('宽矮窗口下顶栏/底栏不重叠且控制仍保持单行可达', (WidgetTester tester) async {
    await _pumpPrototype(
      tester,
      size: const Size(905.1, 368.8),
      systemReduceMotion: true,
    );
    final Rect top = tester.getRect(
      find.byKey(const Key('material-glass-top-bar')),
    );
    final Rect bottom = tester.getRect(
      find.byKey(const Key('material-glass-bottom-deck')),
    );
    final Rect play = tester.getRect(
      find.byKey(const Key('material-glass-play-pause')),
    );
    final Rect rate = tester.getRect(
      find.byKey(const Key('material-glass-rate')),
    );
    expect(bottom.top, greaterThan(top.bottom + 24));
    expect((rate.center.dy - play.center.dy).abs(), lessThanOrEqualTo(1));
    expect(bottom.height, lessThan(140));
    expect(tester.takeException(), isNull);
  });

  testWidgets('评审面板切换玻璃档位并同步全局 scope，实色回退后无 LiquidGlass', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<MaterialGlassTier> tierValue = await _pumpPrototype(
      tester,
    );
    await _openReview(tester);

    await tester.tap(find.byKey(const Key('material-glass-tier-ultra')));
    await tester.pump();
    expect(tierValue.value, MaterialGlassTier.ultra);
    expect(
      tester.widget<LiquidGlassScope>(find.byType(LiquidGlassScope)).quality,
      LiquidGlassQuality.ultra,
    );
    expect(find.textContaining('高质量'), findsWidgets);

    await tester.tap(find.byKey(const Key('material-glass-tier-solid')));
    await tester.pump();
    expect(tierValue.value, MaterialGlassTier.solid);
    expect(find.byType(LiquidGlass), findsNothing);
    expect(find.textContaining('实色回退'), findsWidgets);

    await tester.tap(find.byKey(const Key('material-glass-tier-standard')));
    await tester.pump();
    expect(tierValue.value, MaterialGlassTier.standard);
    expect(find.byType(LiquidGlass), findsNWidgets(2));

    await _closeReview(tester);
  });

  testWidgets('场景与内容形态可切换，列表叠加仍只保留两个玻璃面板且列表可滚动', (WidgetTester tester) async {
    await _pumpPrototype(tester, size: const Size(368.8, 905.1));
    expect(
      find.byKey(const Key('material-glass-synthetic-video')),
      findsOneWidget,
    );
    await _openReview(tester);

    await tester.tap(find.byKey(const Key('material-glass-scene-bright')));
    await tester.pump();
    expect(find.textContaining('亮场'), findsWidgets);

    await tester.tap(find.byKey(const Key('material-glass-mode-list')));
    await tester.pump();
    await _closeReview(tester);

    expect(
      find.byKey(const Key('material-glass-episode-list')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('material-glass-synthetic-video')),
      findsNothing,
    );
    expect(find.byType(LiquidGlass), findsNWidgets(2));

    final Finder scrollable = find.descendant(
      of: find.byKey(const Key('material-glass-episode-list')),
      matching: find.byType(Scrollable),
    );
    final ScrollableState state = tester.state<ScrollableState>(scrollable);
    expect(state.position.pixels, 0);
    await tester.drag(
      find.byKey(const Key('material-glass-episode-list')),
      const Offset(0, -500),
    );
    await tester.pump();
    expect(state.position.pixels, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('系统减少动效停掉常驻合成动画并成功稳定', (WidgetTester tester) async {
    await _pumpPrototype(tester, systemReduceMotion: true);
    expect(find.textContaining('减少动效'), findsOneWidget);
    await tester.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 2),
    );
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('评审面板的减少动效开关可以停止动画并反映到顶栏', (WidgetTester tester) async {
    await _pumpPrototype(tester);
    await _openReview(tester);
    final Finder reduceSwitch = find.byKey(
      const Key('material-glass-reduce-motion'),
    );
    await tester.ensureVisible(reduceSwitch);
    await tester.pump();
    await tester.tap(reduceSwitch);
    await tester.pump();
    expect(tester.widget<Switch>(reduceSwitch).value, isTrue);
    await _closeReview(tester);

    expect(find.textContaining('减少动效'), findsOneWidget);
    await tester.pumpAndSettle(
      const Duration(milliseconds: 50),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 2),
    );
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('200% 字号下折叠内外/横竖/宽矮视口与评审面板均无溢出', (WidgetTester tester) async {
    const List<Size> sizes = <Size>[
      Size(320, 640),
      Size(368.8, 905.1),
      Size(707, 822.9),
      Size(822.9, 707),
      Size(905.1, 368.8),
    ];
    for (final Size size in sizes) {
      await _pumpPrototype(tester, size: size, textScale: 2.0);
      expect(tester.takeException(), isNull, reason: '播放器在 $size、200% 字号下应无溢出');
      expect(find.byKey(const Key('material-glass-top-bar')), findsOneWidget);
      expect(
        find.byKey(const Key('material-glass-bottom-deck')),
        findsOneWidget,
      );

      await _openReview(tester);
      expect(
        tester.takeException(),
        isNull,
        reason: '评审面板在 $size、200% 字号下应无溢出',
      );
      await _closeReview(tester);
      expect(
        tester.takeException(),
        isNull,
        reason: '评审面板关闭后 $size、200% 字号下应无溢出',
      );
    }
  });

  test('实色回退与亮底遮罩的 WCAG 对比度达到正文可读要求', () {
    final ColorScheme scheme = _scheme();
    final Color fallback = SurfaceLevel.block.colorOf(scheme);
    final double fallbackPrimary = _contrast(scheme.onSurface, fallback);
    final double fallbackSecondary = _contrast(
      scheme.onSurfaceVariant,
      fallback,
    );

    final Color scrimmedWhite = Color.alphaBlend(
      scheme.scrim.withValues(alpha: ExpressiveTokens.scrim),
      Colors.white,
    );
    final Color glassOverBright = Color.alphaBlend(
      LiquidGlassStyle.tinted(scheme, scheme.surfaceContainerHigh).tint,
      scrimmedWhite,
    );
    final double glassPrimary = _contrast(scheme.onSurface, glassOverBright);
    final double glassSecondary = _contrast(
      scheme.onSurfaceVariant,
      glassOverBright,
    );

    debugPrint(
      'P14H_CONTRAST fallbackPrimary=$fallbackPrimary '
      'fallbackSecondary=$fallbackSecondary '
      'glassPrimary=$glassPrimary glassSecondary=$glassSecondary',
    );
    expect(fallbackPrimary, greaterThanOrEqualTo(7));
    expect(fallbackSecondary, greaterThanOrEqualTo(4.5));
    expect(glassPrimary, greaterThanOrEqualTo(4.5));
    expect(glassSecondary, greaterThanOrEqualTo(4.5));
  });

  test('原型文件与生产播放器入口隔离，材质来源限定为现有玻璃与表面层', () {
    const List<String> files = <String>[
      'lib/dev/material_glass/material_glass.dart',
      'lib/dev/material_glass/material_glass_page.dart',
      'lib/dev/material_glass/material_glass_main.dart',
    ];
    for (final String file in files) {
      final String source = File(file).readAsStringSync();
      expect(
        source.contains('package:m3_catvod/ui/player/'),
        isFalse,
        reason: '$file 不应导入生产播放器内部',
      );
      expect(
        source.contains('lib/ui/player'),
        isFalse,
        reason: '$file 不应引用生产播放器路径',
      );
    }
    final String component = File(files.first).readAsStringSync();
    expect(component, contains('LiquidGlassScope.of(context)'));
    expect(component, contains('LiquidGlassStyle.tinted'));
    expect(component, contains('SurfaceLevel.block'));

    final String mainSource = File('lib/main.dart').readAsStringSync();
    expect(mainSource.contains('material_glass'), isFalse);
  });
}
