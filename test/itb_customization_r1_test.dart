import 'dart:io';

import 'package:flutter/widgets.dart' show BuildContext, Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/theme/app_background.dart';
import 'package:m3_catvod/theme/app_background_palettes.dart';
import 'package:m3_catvod/theme/app_theme.dart';
import 'package:m3_catvod/theme/appearance_scheme.dart';
import 'package:m3_catvod/theme/color_scheme.dart';
import 'package:m3_catvod/theme/color_tuple.dart';
import 'package:m3_catvod/theme/customization_tokens.dart';
import 'package:m3_catvod/theme/dynamic_accent.dart';
import 'package:m3_catvod/theme/theme_style.dart';
import 'package:m3_catvod/ui/expressive/expressive_buttons.dart';
import 'package:m3_catvod/ui/theme/theme_center_view.dart';
import 'package:m3_catvod/ui/widgets/emoji_catalog.dart';
import 'package:material_color_utilities/material_color_utilities.dart' as mcu;
import 'package:material_ui/material_ui.dart' as mui;
import 'package:material_ui/material_ui.dart' show DynamicSchemeVariant;
import 'package:shared_preferences/shared_preferences.dart';

/// 复刻 app.dart 的主题接线：外观变化 → resolveAppearanceScheme → buildAppTheme。
class _ThemeHost extends ConsumerWidget {
  const _ThemeHost({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppearanceSettings app = ref.watch(appearanceProvider);
    final mui.Color? accent = ref.watch(systemAccentProvider).value;
    final mui.ThemeData theme = buildAppTheme(
      colorScheme: resolveAppearanceScheme(
        app,
        brightness: mui.Brightness.light,
        accent: accent,
      ),
      brightness: mui.Brightness.light,
      customization: customizationTokensOf(app),
      appBackgroundEnabled: app.appBackground.enabled,
    );
    return mui.MaterialApp(theme: theme, home: child);
  }
}

String _hexOfInt(int argb) =>
    '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

double _relativeLuminance(mui.Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) * (v + 0.055) * (v + 0.055);
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

double _contrast(mui.Color a, mui.Color b) {
  final double la = _relativeLuminance(a);
  final double lb = _relativeLuminance(b);
  final double hi = la > lb ? la : lb;
  final double lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

Future<void> _pumpCustomization(WidgetTester tester, ProviderContainer c) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: const _ThemeHost(child: ThemeCenterView()),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 60));
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    240,
    scrollable: find.byType(mui.Scrollable).first,
  );
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('配色方案（ImageToolbox PaletteStyle 9 种）', () {
    test('9 个枚举值与 DynamicSchemeVariant 一一对应', () {
      expect(ColorStyle.values.length, 9);
      expect(ColorStyle.tonalSpot.variant, DynamicSchemeVariant.tonalSpot);
      expect(ColorStyle.neutral.variant, DynamicSchemeVariant.neutral);
      expect(ColorStyle.vibrant.variant, DynamicSchemeVariant.vibrant);
      expect(ColorStyle.expressive.variant, DynamicSchemeVariant.expressive);
      expect(ColorStyle.rainbow.variant, DynamicSchemeVariant.rainbow);
      expect(ColorStyle.fruitSalad.variant, DynamicSchemeVariant.fruitSalad);
      expect(ColorStyle.monochrome.variant, DynamicSchemeVariant.monochrome);
      expect(ColorStyle.fidelity.variant, DynamicSchemeVariant.fidelity);
      expect(ColorStyle.content.variant, DynamicSchemeVariant.content);
    });

    test('旧存档值按迁移映射解析，默认仍为 content', () {
      expect(ColorStyle.fromLegacyName('vivid'), ColorStyle.content);
      expect(ColorStyle.fromLegacyName('tinted'), ColorStyle.content);
      expect(ColorStyle.fromLegacyName('soft'), ColorStyle.tonalSpot);
      expect(ColorStyle.fromLegacyName('monochrome'), ColorStyle.monochrome);
      expect(ColorStyle.fromLegacyName('expressive'), ColorStyle.expressive);
      expect(ColorStyle.fromLegacyName(null), ColorStyle.content);
      expect(ColorStyle.fromLegacyName('no-such-style'), ColorStyle.content);
      expect(ColorStyle.vivid, ColorStyle.content);
      expect(ColorStyle.soft, ColorStyle.tonalSpot);
      expect(const AppearanceSettings().colorStyle, ColorStyle.content);
    });
  });

  group('六槽颜色元组（ColorTuple）', () {
    test('16 个默认主色与派生槽位', () {
      expect(kColorTupleDefaultPrimaries.length, 16);
      expect(kColorTupleDefaultPrimaries.first, 0xFFF8130D);
      expect(kColorTupleDefaultPrimaries.last, 0xFF000000);
      expect(kDefaultColorTuples.length, 16);
      final ColorTuple first = kDefaultColorTuples.first;
      expect(first.primary, 0xFFF8130D);
      expect(first.secondary, calculateSecondaryColor(0xFFF8130D));
      expect(first.tertiary, calculateTertiaryColor(0xFFF8130D));
      expect(first.surface, calculateSurfaceColor(0xFFF8130D));
      expect(first.neutralVariant, calculateNeutralVariantColor(0xFFF8130D));
      expect(first.error, calculateErrorColor(0xFFF8130D));
      for (final ColorTuple t in kDefaultColorTuples) {
        expect(t.secondary, isNotNull);
        expect(t.tertiary, isNotNull);
        expect(t.surface, isNotNull);
        expect(t.neutralVariant, isNotNull);
        expect(t.error, isNotNull);
      }
    });

    test('从主色派生是确定性的，风格影响 error chroma', () {
      final ColorTuple a = ColorTuple.fromPrimary(0xFF16B16E);
      final ColorTuple b = ColorTuple.fromPrimary(0xFF16B16E);
      expect(a, b);
      final ColorTuple tonal = ColorTuple.fromPrimary(
        0xFF16B16E,
        style: ColorStyle.tonalSpot,
      );
      final ColorTuple neutral = ColorTuple.fromPrimary(
        0xFF16B16E,
        style: ColorStyle.neutral,
      );
      final mcu.Hct hct = mcu.Hct.fromInt(0xFF16B16E);
      expect(
        tonal.error,
        mcu.TonalPalette.of(dynamicErrorHueOf(hct.hue), 72).get(82),
      );
      expect(
        neutral.error,
        mcu.TonalPalette.of(dynamicErrorHueOf(hct.hue), 56).get(82),
      );
      expect(dynamicErrorChromaOf(ColorStyle.neutral), 56);
      expect(dynamicErrorChromaOf(ColorStyle.tonalSpot), 72);
      expect(dynamicErrorChromaOf(ColorStyle.expressive), 76);
      expect(dynamicErrorChromaOf(ColorStyle.vibrant), 80);
      expect(dynamicErrorChromaOf(ColorStyle.rainbow), 72);
    });

    test('JSON 往返与空值', () {
      const ColorTuple tuple = ColorTuple(
        primary: 0xFF112233,
        secondary: 0xFF445566,
        tertiary: 0xFF778899,
        surface: 0xFFAABBCC,
        neutralVariant: 0xFFDDEEFF,
        error: 0xFFFF0000,
      );
      expect(ColorTuple.fromJson(tuple.toJson()), tuple);
      expect(ColorTuple.fromJson(null), isNull);
      expect(ColorTuple.fromJson('oops'), isNull);
      expect(ColorTuple.fromJson(<String, Object?>{'secondary': 1}), isNull);
      final ColorTuple partial = tuple.copyWith(secondary: null);
      expect(partial.secondary, isNull);
      expect(partial.primary, tuple.primary);
      expect(partial.toJson()['secondary'], isNull);
    });
  });

  group('色盲 / 反色 / AMOLED 主题引擎', () {
    test('8 种色盲矩阵齐全，alpha 保留', () {
      expect(kColorBlindMatrices.length, 8);
      expect(kColorBlindMatrices.keys.toSet(), ColorBlindType.values.toSet());
      final int red = applyColorBlindMatrix(0xFFFF0000, ColorBlindType.achromatopsia);
      expect(red, 0xFF4C4C4C);
      final int translucent = applyColorBlindMatrix(
        0x80FF0000,
        ColorBlindType.deuteranomaly,
      );
      expect(translucent & 0xFF000000, 0x80000000);
      expect(colorBlindTypeFromName('protanopia'), ColorBlindType.protanopia);
      expect(colorBlindTypeFromName('nope'), isNull);
    });

    test('resolveColorScheme：反色、色盲、tuple 自定义槽位', () {
      final mui.ColorScheme normal = resolveColorScheme(
        brightness: mui.Brightness.light,
        seed: const mui.Color(0xFF007AFF),
      );
      final mui.ColorScheme inverted = resolveColorScheme(
        brightness: mui.Brightness.light,
        seed: const mui.Color(0xFF007AFF),
        invertColors: true,
      );
      expect(
        inverted.primary.toARGB32(),
        normal.primary.toARGB32() ^ 0x00FFFFFF,
      );
      expect(
        inverted.surface.toARGB32(),
        normal.surface.toARGB32() ^ 0x00FFFFFF,
      );
      final mui.ColorScheme blind = resolveColorScheme(
        brightness: mui.Brightness.light,
        seed: const mui.Color(0xFF007AFF),
        colorBlindType: ColorBlindType.deuteranopia,
      );
      expect(blind.primary, isNot(normal.primary));
      expect(
        blind.primary.toARGB32(),
        applyColorBlindMatrix(normal.primary.toARGB32(), ColorBlindType.deuteranopia),
      );

      const ColorTuple plain = ColorTuple(primary: 0xFFB3261E);
      const ColorTuple twoSlot = ColorTuple(
        primary: 0xFFB3261E,
        secondary: 0xFF1B6B3A,
        tertiary: 0xFF2B4CB8,
      );
      final mui.ColorScheme plainScheme = resolveColorScheme(
        brightness: mui.Brightness.light,
        seed: const mui.Color(0xFFB3261E),
        tuple: plain,
        style: ColorStyle.tonalSpot,
      );
      final mui.ColorScheme twoSlotScheme = resolveColorScheme(
        brightness: mui.Brightness.light,
        seed: const mui.Color(0xFFB3261E),
        tuple: twoSlot,
        style: ColorStyle.tonalSpot,
      );
      expect(twoSlotScheme.secondary, isNot(plainScheme.secondary));
      expect(twoSlotScheme.tertiary, isNot(plainScheme.tertiary));

      // onPrimary/onSecondary/onTertiary 满足 4.5:1 对比度目标。
      for (final mui.ColorScheme s in <mui.ColorScheme>[
        normal,
        resolveColorScheme(
          brightness: mui.Brightness.dark,
          seed: const mui.Color(0xFF007AFF),
        ),
        twoSlotScheme,
      ]) {
        expect(_contrast(s.onPrimary, s.primary), greaterThanOrEqualTo(4.5));
      }
    });

    test('AMOLED 标准与扩展，仅暗色生效', () {
      const mui.Color seed = mui.Color(0xFF007AFF);
      final mui.ColorScheme standard = resolveColorScheme(
        brightness: mui.Brightness.dark,
        seed: seed,
        pureBlack: true,
      );
      expect(standard.surface.toARGB32(), 0xFF000000);
      expect(standard.surfaceContainer.toARGB32(), isNot(0xFF000000));
      final mui.ColorScheme extended = resolveColorScheme(
        brightness: mui.Brightness.dark,
        seed: seed,
        pureBlack: true,
        amoledExtended: true,
      );
      for (final mui.Color c in <mui.Color>[
        extended.surface,
        extended.surfaceDim,
        extended.surfaceBright,
        extended.surfaceContainerLowest,
        extended.surfaceContainerLow,
        extended.surfaceContainer,
        extended.surfaceContainerHigh,
        extended.surfaceContainerHighest,
      ]) {
        expect(c.toARGB32(), 0xFF000000);
      }
      final mui.ColorScheme light = resolveColorScheme(
        brightness: mui.Brightness.light,
        seed: seed,
        pureBlack: true,
        amoledExtended: true,
      );
      expect(light.surface.toARGB32(), isNot(0xFF000000));
    });
  });

  group('AppearanceSettings 持久化与主题库', () {
    setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

    test('新增字段默认值', () {
      const AppearanceSettings s = AppearanceSettings();
      expect(s.dynamicColors, isFalse);
      expect(s.allowImageMonet, isFalse);
      expect(s.useEmojiAsPrimaryColor, isFalse);
      expect(s.selectedEmojiIndex, isNull);
      expect(s.colorTuple, isNull);
      expect(s.colorTuples, isEmpty);
      expect(s.contrastLevel, 0.0);
      expect(s.invertColors, isFalse);
      expect(s.colorBlindType, isNull);
      expect(s.amoledExtended, isFalse);
      expect(s.amoledLevel, 0);
      expect(s.iconShape, AppIconShape.squircle);
      expect(s.mainScreenTitle, isNull);
      expect(s.borderWidth, 0.0);
      expect(s.shadowContainer, isTrue);
      expect(s.shadowAppBar, isTrue);
      expect(s.shadowButton, isTrue);
      expect(s.shadowFab, isTrue);
      expect(s.shadowSwitch, isTrue);
      expect(s.shadowSlider, isTrue);
      expect(s.appBackground.enabled, isFalse);
      expect(s.savedThemes, isEmpty);
    });

    test('toJson/fromJson 全字段往返，旧 colorStyle 值迁移', () {
      final AppearanceSettings original = AppearanceSettings(
        colorStyle: ColorStyle.expressive,
        pureBlack: true,
        amoledExtended: true,
        dynamicColors: true,
        allowImageMonet: true,
        useEmojiAsPrimaryColor: true,
        selectedEmojiIndex: 3,
        colorTuple: kDefaultColorTuples[2],
        colorTuples: <ColorTuple>[kDefaultColorTuples[1]],
        contrastLevel: 0.4,
        invertColors: true,
        colorBlindType: ColorBlindType.deuteranopia,
        iconShape: AppIconShape.cut,
        mainScreenTitle: '我的放映厅',
        borderWidth: 0.6,
        shadowContainer: false,
        shadowAppBar: false,
        shadowButton: false,
        shadowFab: false,
        shadowSwitch: false,
        shadowSlider: false,
        appBackground: const AppBackgroundSettings(
          enabled: true,
          mode: AppBackgroundMode.gradient,
          gradient: 'Classic',
          angle: 135,
          transparency: 0.35,
          blurRadius: 12,
          useBackgroundColors: true,
        ),
      );
      final AppearanceSettings back = AppearanceSettings.fromJson(original.toJson());
      expect(back.colorStyle, ColorStyle.expressive);
      expect(back.amoledLevel, 2);
      expect(back.dynamicColors, isTrue);
      expect(back.allowImageMonet, isTrue);
      expect(back.useEmojiAsPrimaryColor, isTrue);
      expect(back.selectedEmojiIndex, 3);
      expect(back.colorTuple, kDefaultColorTuples[2]);
      expect(back.colorTuples, <ColorTuple>[kDefaultColorTuples[1]]);
      expect(back.contrastLevel, 0.4);
      expect(back.invertColors, isTrue);
      expect(back.colorBlindType, ColorBlindType.deuteranopia);
      expect(back.iconShape, AppIconShape.cut);
      expect(back.mainScreenTitle, '我的放映厅');
      expect(back.borderWidth, 0.6);
      expect(back.shadowContainer, isFalse);
      expect(back.shadowSlider, isFalse);
      expect(back.appBackground.enabled, isTrue);
      expect(back.appBackground.blurRadius, 12);
      expect(back.appBackground.useBackgroundColors, isTrue);

      expect(
        AppearanceSettings.fromJson(<String, dynamic>{'colorStyle': 'soft'}).colorStyle,
        ColorStyle.tonalSpot,
      );
      expect(
        AppearanceSettings.fromJson(<String, dynamic>{'colorStyle': 'vivid'}).colorStyle,
        ColorStyle.content,
      );
    });

    test('Notifier 写入 SharedPreferences，重启后可恢复', () async {
      final ProviderContainer c = ProviderContainer();
      addTearDown(c.dispose);
      await c.read(appearanceProvider.notifier).load();
      c.read(appearanceProvider.notifier).setColorStyle(ColorStyle.rainbow);
      c.read(appearanceProvider.notifier).setAmoledLevel(2);
      c.read(appearanceProvider.notifier).setBorderWidth(5);
      c.read(appearanceProvider.notifier).setContrastLevel(-5);
      await Future<void>.delayed(Duration.zero);
      expect(c.read(appearanceProvider).colorStyle, ColorStyle.rainbow);
      expect(c.read(appearanceProvider).amoledExtended, isTrue);
      expect(c.read(appearanceProvider).borderWidth, 1.5);
      expect(c.read(appearanceProvider).contrastLevel, -1.0);

      final ProviderContainer c2 = ProviderContainer();
      addTearDown(c2.dispose);
      await c2.read(appearanceProvider.notifier).load();
      expect(c2.read(appearanceProvider).colorStyle, ColorStyle.rainbow);
      expect(c2.read(appearanceProvider).amoledLevel, 2);
    });

    test('主题库：保存、应用、删除，快照独立', () async {
      final ProviderContainer c = ProviderContainer();
      addTearDown(c.dispose);
      final AppearanceNotifier n = c.read(appearanceProvider.notifier);
      await n.load();
      n.setColorStyle(ColorStyle.expressive);
      n.setContrastLevel(0.5);
      n.setBorderWidth(1.0);
      n.saveAppTheme('夜间');
      expect(c.read(appearanceProvider).savedThemes.length, 1);
      final SavedAppTheme theme = c.read(appearanceProvider).savedThemes.first;
      expect(theme.name, '夜间');
      expect(theme.id, startsWith('t'));

      n.setAmoledLevel(2);
      n.setColorStyle(ColorStyle.monochrome);
      expect(c.read(appearanceProvider).colorStyle, ColorStyle.monochrome);

      n.applyAppTheme(theme.id);
      final AppearanceSettings applied = c.read(appearanceProvider);
      expect(applied.colorStyle, ColorStyle.expressive);
      expect(applied.contrastLevel, 0.5);
      expect(applied.amoledExtended, isFalse);
      expect(applied.savedThemes.length, 1);

      n.deleteAppTheme(theme.id);
      expect(c.read(appearanceProvider).savedThemes, isEmpty);
      n.saveAppTheme('   ');
      expect(c.read(appearanceProvider).savedThemes, isEmpty);
    });
  });

  group('全局配色入口 resolveAppearanceScheme', () {
    const AppearanceSettings base = AppearanceSettings();

    test('种子优先级：emoji > 背景取色 > 图片取色 > tuple > primaryColor > 强调色 > 默认', () {
      final AppearanceSettings emoji = base.copyWith(
        useEmojiAsPrimaryColor: true,
        selectedEmojiIndex: 0,
        primaryColor: 0xFF111111,
      );
      expect(
        resolveAppearanceColoring(emoji).seed.toARGB32(),
        kEmojiPrimaries[0].argb,
      );

      // R1.1：选择器使用完整目录（71 项）的下标，第 17 项之后也必须生效。
      final int strawberryIndex = kEmojiPrimaryOptions.indexWhere(
        (EmojiPrimaryOption option) => option.emoji == '🍓',
      );
      expect(strawberryIndex, greaterThan(kEmojiPrimaries.length - 1));
      final AppearanceSettings strawberry = base.copyWith(
        useEmojiAsPrimaryColor: true,
        selectedEmojiIndex: strawberryIndex,
        primaryColor: 0xFF111111,
      );
      expect(
        resolveAppearanceColoring(strawberry).seed.toARGB32(),
        kEmojiPrimaryOptions[strawberryIndex].argb,
      );

      final AppearanceSettings bg = base.copyWith(
        appBackground: const AppBackgroundSettings(
          enabled: true,
          gradient: 'Classic',
          useBackgroundColors: true,
        ),
        primaryColor: 0xFF111111,
      );
      expect(
        resolveAppearanceColoring(bg).seed.toARGB32(),
        const AppBackgroundSettings(enabled: true, gradient: 'Classic')
            .primaryColor
            .toARGB32(),
      );
      expect(
        resolveAppearanceColoring(bg.copyWith(dynamicColors: true)).seed.toARGB32(),
        0xFF111111,
      );

      final AppearanceSettings image = base.copyWith(
        allowImageMonet: true,
        primaryColor: 0xFF111111,
      );
      expect(
        resolveAppearanceColoring(image, imageSeed: const mui.Color(0xFF22AA55))
            .seed
            .toARGB32(),
        0xFF22AA55,
      );
      expect(
        resolveAppearanceColoring(
          image.copyWith(dynamicColors: true),
          imageSeed: const mui.Color(0xFF22AA55),
        ).seed.toARGB32(),
        0xFF111111,
      );

      final AppearanceSettings tuple = base.copyWith(
        colorTuple: kDefaultColorTuples[4],
        primaryColor: 0xFF111111,
      );
      final AppearanceColoring tupleColor = resolveAppearanceColoring(tuple);
      expect(tupleColor.seed.toARGB32(), kDefaultColorTuples[4].primary);
      expect(tupleColor.tuple, kDefaultColorTuples[4]);

      expect(
        resolveAppearanceColoring(base.copyWith(primaryColor: 0xFF111111)).seed.toARGB32(),
        0xFF111111,
      );
      expect(
        resolveAppearanceColoring(base, accent: const mui.Color(0xFF123456))
            .seed
            .toARGB32(),
        0xFF123456,
      );
      expect(resolveAppearanceColoring(base).seed.toARGB32(), kDefaultPrimaryColor);
    });

    test('系统动态色仅在开关打开且系统提供时生效；动态色下不反色', () {
      final mui.ColorScheme dynamicBase = mui.ColorScheme.fromSeed(
        seedColor: const mui.Color(0xFF33AA88),
      );
      final AppearanceSettings off = base.copyWith(invertColors: true);
      final mui.ColorScheme withoutDynamic = resolveAppearanceScheme(
        off,
        brightness: mui.Brightness.light,
        dynamicBase: dynamicBase,
      );
      expect(withoutDynamic.primary, isNot(dynamicBase.primary));

      final AppearanceSettings on = base.copyWith(
        dynamicColors: true,
        invertColors: true,
      );
      final mui.ColorScheme withDynamic = resolveAppearanceScheme(
        on,
        brightness: mui.Brightness.light,
        dynamicBase: dynamicBase,
      );
      expect(withDynamic.primary, dynamicBase.primary);
      expect(withDynamic.surface, isNot(withoutDynamic.surface));
    });
  });

  group('统一 Token 与 ThemeData', () {
    final mui.ColorScheme cs = resolveColorScheme(
      brightness: mui.Brightness.light,
      seed: const mui.Color(0xFF007AFF),
    );

    test('自定义 Token 写入 extensions，阴影与描边投影到组件主题', () {
      final mui.ThemeData theme = buildAppTheme(
        colorScheme: cs,
        brightness: mui.Brightness.light,
        customization: const MazhaCustomizationTokens(
          borderWidth: 1.2,
          iconShape: AppIconShape.pill,
          shadowContainer: false,
          shadowAppBar: false,
          shadowButton: false,
          shadowFab: false,
        ),
      );
      final MazhaCustomizationTokens? token =
          theme.extension<MazhaCustomizationTokens>();
      expect(token, isNotNull);
      expect(token!.borderWidth, 1.2);
      expect(token.iconShape, AppIconShape.pill);
      expect(token.shadowContainer, isFalse);
      expect(theme.cardTheme.elevation, 0);
      expect(theme.dialogTheme.elevation, 0);
      expect(theme.popupMenuTheme.elevation, 0);
      expect(theme.bottomSheetTheme.modalElevation, 0);
      expect(theme.appBarTheme.scrolledUnderElevation, 0);
      expect(theme.floatingActionButtonTheme.elevation, 0);
      expect(
        theme.filledButtonTheme.style!.elevation!.resolve(<mui.WidgetState>{}),
        0,
      );
      final mui.OutlinedBorder cardShape = theme.cardTheme.shape! as mui.OutlinedBorder;
      expect(cardShape.side.width, 1.2);
      expect(cardShape.side.color, cs.outlineVariant);
      expect(theme.scaffoldBackgroundColor, isNot(mui.Colors.transparent));

      final mui.ThemeData shadowed = buildAppTheme(
        colorScheme: cs,
        brightness: mui.Brightness.light,
        appBackgroundEnabled: true,
      );
      expect(shadowed.cardTheme.elevation, 2);
      expect(shadowed.dialogTheme.elevation, 6);
      expect(shadowed.popupMenuTheme.elevation, 4);
      expect(shadowed.appBarTheme.scrolledUnderElevation, 3);
      expect(shadowed.floatingActionButtonTheme.elevation, 6);
      expect(
        shadowed.filledButtonTheme.style!.elevation!.resolve(<mui.WidgetState>{}),
        2,
      );
      expect((shadowed.cardTheme.shape! as mui.OutlinedBorder).side, mui.BorderSide.none);
      expect(shadowed.scaffoldBackgroundColor, mui.Colors.transparent);
      expect(shadowed.extension<MazhaCustomizationTokens>(), isNotNull);
    });

    test('图标容器形状映射 5 种 AppIconShape', () {
      expect(iconContainerShape(AppIconShape.squircle), isA<mui.RoundedSuperellipseBorder>());
      expect(iconContainerShape(AppIconShape.rounded), isA<mui.RoundedRectangleBorder>());
      expect(iconContainerShape(AppIconShape.cut), isA<mui.BeveledRectangleBorder>());
      expect(iconContainerShape(AppIconShape.circle), isA<mui.CircleBorder>());
      expect(iconContainerShape(AppIconShape.pill), isA<mui.StadiumBorder>());
    });
  });

  group('应用背景（AppBackground）', () {
    test('渐变预设与设置往返/约束', () {
      expect(kBackgroundGradientPalettes.length, greaterThanOrEqualTo(50));
      expect(kBackgroundGradientNames.length, kBackgroundGradientPalettes.length);
      expect(kBackgroundGradientPalettes.containsKey('Classic'), isTrue);
      for (final MapEntry<String, List<int>> e in kBackgroundGradientPalettes.entries) {
        expect(e.value.length, greaterThanOrEqualTo(2), reason: e.key);
      }
      const AppBackgroundSettings defaults = AppBackgroundSettings();
      expect(defaults.resolveColors(), isNotEmpty);
      final AppBackgroundSettings photo = defaults.copyWith(
        mode: AppBackgroundMode.photo,
        scene: AppBackgroundScene.aurora,
      );
      expect(photo.resolveColors(), AppBackgroundScene.aurora.colors);
      expect(defaults.copyWith(gradient: 'nope').resolveColors(), defaults.resolveColors());
      final AppBackgroundSettings clamped = defaults.copyWith(
        transparency: 2,
        blurRadius: 99,
        angle: 400,
      );
      expect(clamped.transparency, 1.0);
      expect(clamped.blurRadius, 32.0);
      expect(clamped.angle, 360.0);
      final AppBackgroundSettings back =
          AppBackgroundSettings.fromJson(photo.toJson());
      expect(back.mode, AppBackgroundMode.photo);
      expect(back.scene, AppBackgroundScene.aurora);
      expect(
        AppBackgroundSettings.fromJson(<String, Object?>{
          'gradient': 'no-such',
          'mode': 'no-such',
          'scene': 'no-such',
        }).gradient,
        'Classic',
      );
    });

    testWidgets('AppBackgroundLayer 关闭时不包裹，开启时铺渐变/模糊且不拦截触摸', (tester) async {
      await tester.pumpWidget(
        const mui.MaterialApp(
          home: AppBackgroundLayer(
            settings: AppBackgroundSettings(),
            child: mui.Text('内容'),
          ),
        ),
      );
      expect(find.text('内容'), findsOneWidget);
      expect(find.byType(mui.Opacity), findsNothing);

      const AppBackgroundSettings enabled = AppBackgroundSettings(
        enabled: true,
        transparency: 0.4,
        blurRadius: 8,
      );
      await tester.pumpWidget(
        const mui.MaterialApp(
          home: AppBackgroundLayer(
            settings: enabled,
            child: mui.Text('内容'),
          ),
        ),
      );
      expect(find.text('内容'), findsOneWidget);
      expect(find.byType(mui.Opacity), findsNothing);
      // 透明度改为缓动控制表面族 alpha（ITB withAppBackground 口径），背景层满不透明绘制
      final mui.ColorScheme faded = resolveAppearanceScheme(
        const AppearanceSettings(
          appBackground: AppBackgroundSettings(enabled: true, transparency: 0.4),
        ),
        brightness: mui.Brightness.light,
        accent: null,
      );
      final double eased = 1 - (1 - 0.4) * (1 - 0.4);
      expect(faded.surface.a, closeTo(1 - eased * 0.38, 0.01));
      expect(find.byType(mui.ImageFiltered), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBackgroundLayer),
          matching: find.byWidgetPredicate(
            (Widget w) => w is mui.IgnorePointer && w.ignoring,
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(AppBackgroundLayer),
          matching: find.byType(mui.ExcludeSemantics),
        ),
        findsOneWidget,
      );
      final mui.DecoratedBox box = tester.widget<mui.DecoratedBox>(
        find.descendant(
          of: find.byType(AppBackgroundLayer),
          matching: find.byType(mui.DecoratedBox),
        ),
      );
      expect(box.decoration, isA<mui.BoxDecoration>());
      expect((box.decoration as mui.BoxDecoration).gradient, isA<mui.LinearGradient>());
    });
  });

  group('外观中心单页（R1.1 单页化承载 R1 自定义能力）', () {
    setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

    testWidgets('全部功能区可交互并写入唯一状态源，主题库可保存', (tester) async {
      tester.view.physicalSize = const mui.Size(420, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final ProviderContainer c = ProviderContainer(
        overrides: <Override>[
          systemAccentProvider.overrideWith((Ref ref) async => null),
        ],
      );
      addTearDown(c.dispose);
      await c.read(appearanceProvider.notifier).load();
      await _pumpCustomization(tester, c);

      expect(find.byType(ThemeCenterView), findsOneWidget);
      expect(find.text('简单变体'), findsOneWidget);

      // 配色方案：ImageToolbox Simple variants 横向选择条（点按即生效，无弹出菜单）
      final Finder styleVariant =
          find.byKey(const mui.ValueKey<String>('color-style-variant-expressive'));
      await _scrollTo(tester, styleVariant);
      await tester.tap(styleVariant);
      await tester.pumpAndSettle();
      expect(c.read(appearanceProvider).colorStyle, ColorStyle.expressive);

      // 配色元组：Simple Variants 横向选择器（直接点按即写入 colorTuple）
      final Finder tuple1 = find.byKey(
        mui.ValueKey<String>('color-swatch-${_hexOfInt(kDefaultColorTuples[1].primary)}'),
      );
      await _scrollTo(tester, tuple1);
      await tester.tap(tuple1);
      await tester.pump(const Duration(milliseconds: 60));
      expect(c.read(appearanceProvider).colorTuple, kDefaultColorTuples[1]);

      // 系统动态取色开关（同一 Row 里的 Switch）——按页面文档顺序下滑，不回滚
      final Finder dynTitle = find.text('系统动态取色');
      await _scrollTo(tester, dynTitle);
      final Finder dynRow = find.ancestor(of: dynTitle, matching: find.byType(mui.Row)).first;
      await tester.tap(find.descendant(of: dynRow, matching: find.byType(mui.Switch)));
      await tester.pump(const Duration(milliseconds: 60));
      expect(c.read(appearanceProvider).dynamicColors, isTrue);

      // 应用背景开关
      final Finder bgTitle = find.text('启用应用背景');
      await _scrollTo(tester, bgTitle);
      final Finder bgRow = find.ancestor(of: bgTitle, matching: find.byType(mui.Row)).first;
      await tester.tap(find.descendant(of: bgRow, matching: find.byType(mui.Switch)));
      await tester.pump(const Duration(milliseconds: 60));
      expect(c.read(appearanceProvider).appBackground.enabled, isTrue);

      final Finder cut = find.byKey(const mui.ValueKey<String>('itb-icon-shape-cut'));
      await _scrollTo(tester, cut);
      await tester.tap(cut);
      await tester.pump(const Duration(milliseconds: 60));
      expect(c.read(appearanceProvider).iconShape, AppIconShape.cut);

      // 主题库：输入名称 + 保存
      final Finder nameField = find.widgetWithText(mui.TextField, '主题名称');
      await _scrollTo(tester, nameField);
      await tester.enterText(nameField, '夜色');
      await tester.pump(const Duration(milliseconds: 60));
      final Finder save = find.widgetWithText(ExpressiveButton, '保存');
      await _scrollTo(tester, save);
      await tester.tap(save);
      await tester.pump(const Duration(milliseconds: 60));
      final List<SavedAppTheme> saved = c.read(appearanceProvider).savedThemes;
      expect(saved.length, 1);
      expect(saved.first.name, '夜色');
      await _scrollTo(
        tester,
        find.byKey(mui.ValueKey<String>('itb-saved-theme-${saved.first.id}')),
      );
      expect(
        find.byKey(mui.ValueKey<String>('itb-saved-theme-${saved.first.id}')),
        findsOneWidget,
      );
    });

    testWidgets('外观中心直接承载 AMOLED 三档，不再有自定义外观二级页入口', (tester) async {
      tester.view.physicalSize = const mui.Size(420, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final ProviderContainer c = ProviderContainer(
        overrides: <Override>[
          systemAccentProvider.overrideWith((Ref ref) async => null),
        ],
      );
      addTearDown(c.dispose);
      await c.read(appearanceProvider.notifier).load();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: const _ThemeHost(child: ThemeCenterView()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));

      // 二级入口已取消
      expect(find.text('打开自定义外观'), findsNothing);
      expect(File('lib/ui/theme/theme_customization_view.dart').existsSync(), isFalse);

      // AMOLED 三档（限定在 AMOLED 分段控件内，避免命中液态玻璃的「关闭」）
      final Finder amoledSeg =
          find.byKey(const mui.ValueKey<String>('amoled-level-segmented'));
      final Finder extended =
          find.descendant(of: amoledSeg, matching: find.text('扩展'));
      await _scrollTo(tester, amoledSeg);
      await tester.tap(extended);
      await tester.pump(const Duration(milliseconds: 60));
      expect(c.read(appearanceProvider).pureBlack, isTrue);
      expect(c.read(appearanceProvider).amoledExtended, isTrue);
      expect(c.read(appearanceProvider).amoledLevel, 2);

      final Finder off =
          find.descendant(of: amoledSeg, matching: find.text('关闭'));
      await tester.tap(off);
      await tester.pump(const Duration(milliseconds: 60));
      expect(c.read(appearanceProvider).pureBlack, isFalse);
      expect(c.read(appearanceProvider).amoledLevel, 0);
    });
  });

  group('接线守卫', () {
    String read(String path) => File(path).readAsStringSync();

    test('app.dart 唯一主题入口、动态色接线与背景透出', () {
      final String app = read('lib/app.dart');
      expect(app, contains('resolveAppearanceScheme('));
      expect(app, contains('DynamicColorBuilder('));
      expect(app, contains('customizationTokensOf(appearance)'));
      expect(app, contains('appBackgroundEnabled: appearance.appBackground.enabled'));
      expect(app, contains('PosterPalette.monetSeed'));
    });

    test('app_frame 接入背景层；Mine 接入主屏标题；外观中心单页承载全部分组', () {
      final String frame = read('lib/app_frame.dart');
      expect(frame, contains('AppBackgroundLayer('));
      expect(frame, contains('appearance.appBackground'));
      final String mine = read('lib/ui/mine/mine_view.dart');
      expect(mine, contains('mainScreenTitle'));
      final String center = read('lib/ui/theme/theme_center_view.dart');
      expect(center, isNot(contains('ThemeCustomizationView')));
      expect(center, contains('ThemePaletteSection('));
      expect(center, contains('ThemeColorSourcesSection('));
      expect(center, contains('ThemeBackgroundSection('));
      final String sections = read('lib/ui/theme/theme_center_sections.dart');
      expect(sections, contains('setAmoledLevel'));
      expect(sections, contains('ColorStyleVariants('));
      expect(read('lib/ui/theme/color_style_variants.dart'),
          contains('color-style-variant-'));
      expect(sections, contains('AppColorSelectionRow('));
    });

    test('外观中心覆盖全部 ImageToolbox 自定义能力', () {
      final String view = read('lib/ui/theme/theme_center_view.dart') +
          read('lib/ui/theme/theme_center_sections.dart');
      for (final String token in <String>[
        'ColorBlindType',
        'kEmojiPrimaryOptions',
        'kDefaultColorTuples',
        'AppBackgroundSettings',
        'AppIconShape',
        'borderWidth',
        'shadowButton',
        'saveAppTheme',
        'applyAppTheme',
        'setContrastLevel',
        'setInvertColors',
        'setDynamicColors',
        'setAllowImageMonet',
      ]) {
        expect(view, contains(token), reason: token);
      }
    });

    test('页面保留主题预览与设计规范约定', () {
      final String preview = read('lib/ui/theme/theme_preview.dart');
      expect(preview, contains('ref.watch(appearanceProvider)'));
      expect(preview, contains('resolveAppearanceColoring('));
      final String center = read('lib/ui/theme/theme_center_view.dart');
      expect(center, contains('const ThemeLivePreview()'));
      expect(center, contains('ExpressiveChip('));
      expect(center, contains('ExpressiveButton('));
    });
  });
}
