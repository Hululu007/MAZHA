import 'dart:math' as math;

import 'package:m3_catvod/theme/color_tuple.dart';
import 'package:m3_catvod/theme/theme_style.dart';
import 'package:material_color_utilities/material_color_utilities.dart' as mcu;
import 'package:material_ui/material_ui.dart';

/// 统一主题引擎 —— 迁移 ImageToolbox `DynamicTheme.kt` 的配色管线：
///
/// 1. 基础方案：系统动态色（`dynamicBase`）> 六槽 `ColorTuple` 派生 >
///    `ColorScheme.fromSeed`（种子 + [ColorStyle] 9 种配色方案 + [contrastLevel]）
/// 2. `withDynamicErrorColors`（按风格取 error hue/chroma 并混入 primary）
/// 3. `withExpressiveOnColors`（onPrimary/onSecondary/onTertiary 取对比度 ≥ 4.5 的 tone）
/// 4. `withContrastingSurfaces`（仅浅色：surface 族重新取 tone，chroma ≤ 12）
/// 5. `toAmoledScheme`（AMOLED 黑化，暗色）
/// 6. `toColorBlindScheme`（8 种色盲矩阵）
/// 7. `invertSchemeColors`（反色，`xor 0x00FFFFFF`）
/// 8. `outlineVariant` 重算（onSecondaryContainer 20% 叠在 surface 上）
///
/// 全部是纯函数：同一份 [AppearanceSettings] 输入一定得到同一份 ColorScheme，
/// 全局只经 `appearanceProvider` → 这里 → `buildAppTheme`，不存在第二套状态源。
ColorScheme resolveColorScheme({
  required Brightness brightness,
  required Color seed,
  ColorStyle style = ColorStyle.content,
  bool pureBlack = false,
  ColorTuple? tuple,
  double contrastLevel = 0.0,
  bool invertColors = false,
  ColorBlindType? colorBlindType,
  ColorScheme? dynamicBase,
  bool amoledExtended = false,
}) {
  final bool isDark = brightness == Brightness.dark;

  ColorScheme base;
  if (dynamicBase != null) {
    base = dynamicBase;
  } else if (tuple != null) {
    base = _schemeFromTuple(
      tuple: tuple,
      isDark: isDark,
      style: style,
      contrastLevel: contrastLevel,
    );
  } else {
    base = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
      dynamicSchemeVariant: style.variant,
      contrastLevel: contrastLevel.clamp(-1.0, 1.0),
    );
  }
  return postProcessColorScheme(
    base,
    style: style,
    contrastLevel: contrastLevel,
    pureBlack: pureBlack,
    invertColors: invertColors,
    colorBlindType: colorBlindType,
    surfaceSeed: tuple?.surface,
    errorSeed: tuple?.error,
    allowInvert: dynamicBase == null,
    amoledExtended: amoledExtended,
  );
}

/// 后处理管线（基础方案之后的全部步骤），供 `resolveColorScheme` 复用。
ColorScheme postProcessColorScheme(
  ColorScheme base, {
  required ColorStyle style,
  double contrastLevel = 0.0,
  bool pureBlack = false,
  bool invertColors = false,
  ColorBlindType? colorBlindType,
  int? surfaceSeed,
  int? errorSeed,
  bool allowInvert = true,
  bool amoledExtended = false,
}) {
  final bool isDark = base.brightness == Brightness.dark;
  ColorScheme scheme = _withDynamicErrorColors(base, style, isDark, errorSeed);
  scheme = _withExpressiveOnColors(scheme, isDark);
  if (!isDark) {
    scheme = _withContrastingSurfaces(scheme, surfaceSeed);
  }
  if (pureBlack && isDark) {
    scheme = toAmoledScheme(scheme);
    if (amoledExtended) {
      scheme = _extendAmoled(scheme);
    }
  }
  if (colorBlindType != null) {
    scheme = toColorBlindScheme(scheme, colorBlindType);
  }
  if (invertColors && allowInvert) {
    scheme = invertSchemeColors(scheme);
  }
  // ImageToolbox: outlineVariant = onSecondaryContainer@0.2 compositeOver surface。
  scheme = scheme.copyWith(
    outlineVariant: Color.alphaBlend(
      scheme.onSecondaryContainer.withValues(alpha: 0.2),
      scheme.surface,
    ),
  );
  return scheme;
}

/// 由六槽 [ColorTuple] 构造基础 ColorScheme。
///
/// TonalSpot 用自定义调色板直接构造 `DynamicScheme`（与 ImageToolbox 相同：
/// 主/副/第三/中性/中性变体/错误调色板全部来自 tuple）；其余 8 种风格走
/// material_color_utilities 对应 `SchemeXxx`（与 ImageToolbox 行为一致）。
ColorScheme _schemeFromTuple({
  required ColorTuple tuple,
  required bool isDark,
  required ColorStyle style,
  required double contrastLevel,
}) {
  final int primary = tuple.primary;
  final mcu.Hct hct = mcu.Hct.fromInt(primary);
  final double hue = hct.hue;
  final double chroma = hct.chroma;

  final mcu.TonalPalette a1 = _paletteFromInt(primary);
  final mcu.TonalPalette a2 = tuple.secondary != null
      ? _paletteFromInt(tuple.secondary!)
      : mcu.TonalPalette.of(hue, (chroma / 3.0).clamp(14.0, 28.0));
  final mcu.TonalPalette a3 = tuple.tertiary != null
      ? _paletteFromInt(tuple.tertiary!)
      : mcu.TonalPalette.of(
          (hue + 60) % 360,
          (chroma / 2.0).clamp(20.0, 42.0),
        );
  final mcu.TonalPalette n1 = tuple.surface != null
      ? _paletteFromInt(tuple.surface!)
      : mcu.TonalPalette.of(hue, (chroma / 12.0).clamp(0.0, 4.0));
  final mcu.TonalPalette n2 = _paletteFromInt(n1.get(90));
  final mcu.TonalPalette nv = tuple.neutralVariant != null
      ? _paletteFromInt(tuple.neutralVariant!)
      : n2;
  final mcu.TonalPalette? e = tuple.error != null
      ? _paletteFromInt(tuple.error!)
      : null;

  final double level = contrastLevel.clamp(-1.0, 1.0);
  final mcu.DynamicScheme scheme;
  if (style == ColorStyle.tonalSpot) {
    scheme = mcu.DynamicScheme(
      sourceColorHct: hct,
      variant: mcu.Variant.tonalSpot,
      contrastLevel: level,
      isDark: isDark,
      primaryPalette: a1,
      secondaryPalette: a2,
      tertiaryPalette: a3,
      neutralPalette: n1,
      neutralVariantPalette: nv,
      errorPalette: e,
    );
  } else {
    scheme = _variantScheme(style, hct, isDark, level);
  }
  return _colorSchemeFromDynamicScheme(scheme);
}

mcu.DynamicScheme _variantScheme(
  ColorStyle style,
  mcu.Hct hct,
  bool isDark,
  double contrastLevel,
) {
  return switch (style) {
    ColorStyle.neutral => mcu.SchemeNeutral(
      sourceColorHct: hct,
      isDark: isDark,
      contrastLevel: contrastLevel,
    ),
    ColorStyle.vibrant => mcu.SchemeVibrant(
      sourceColorHct: hct,
      isDark: isDark,
      contrastLevel: contrastLevel,
    ),
    ColorStyle.expressive => mcu.SchemeExpressive(
      sourceColorHct: hct,
      isDark: isDark,
      contrastLevel: contrastLevel,
    ),
    ColorStyle.rainbow => mcu.SchemeRainbow(
      sourceColorHct: hct,
      isDark: isDark,
      contrastLevel: contrastLevel,
    ),
    ColorStyle.fruitSalad => mcu.SchemeFruitSalad(
      sourceColorHct: hct,
      isDark: isDark,
      contrastLevel: contrastLevel,
    ),
    ColorStyle.monochrome => mcu.SchemeMonochrome(
      sourceColorHct: hct,
      isDark: isDark,
      contrastLevel: contrastLevel,
    ),
    ColorStyle.fidelity => mcu.SchemeFidelity(
      sourceColorHct: hct,
      isDark: isDark,
      contrastLevel: contrastLevel,
    ),
    ColorStyle.content => mcu.SchemeContent(
      sourceColorHct: hct,
      isDark: isDark,
      contrastLevel: contrastLevel,
    ),
    ColorStyle.tonalSpot => mcu.SchemeTonalSpot(
      sourceColorHct: hct,
      isDark: isDark,
      contrastLevel: contrastLevel,
    ),
  };
}

/// `mcu.DynamicScheme` → Flutter `ColorScheme`（与 material_ui 内部同一取色口径）。
ColorScheme _colorSchemeFromDynamicScheme(mcu.DynamicScheme scheme) {
  Color pick(mcu.DynamicColor color) => Color(color.getArgb(scheme));
  return ColorScheme(
    brightness: scheme.isDark ? Brightness.dark : Brightness.light,
    primary: pick(mcu.MaterialDynamicColors.primary),
    onPrimary: pick(mcu.MaterialDynamicColors.onPrimary),
    primaryContainer: pick(mcu.MaterialDynamicColors.primaryContainer),
    onPrimaryContainer: pick(mcu.MaterialDynamicColors.onPrimaryContainer),
    secondary: pick(mcu.MaterialDynamicColors.secondary),
    onSecondary: pick(mcu.MaterialDynamicColors.onSecondary),
    secondaryContainer: pick(mcu.MaterialDynamicColors.secondaryContainer),
    onSecondaryContainer: pick(mcu.MaterialDynamicColors.onSecondaryContainer),
    tertiary: pick(mcu.MaterialDynamicColors.tertiary),
    onTertiary: pick(mcu.MaterialDynamicColors.onTertiary),
    tertiaryContainer: pick(mcu.MaterialDynamicColors.tertiaryContainer),
    onTertiaryContainer: pick(mcu.MaterialDynamicColors.onTertiaryContainer),
    error: pick(mcu.MaterialDynamicColors.error),
    onError: pick(mcu.MaterialDynamicColors.onError),
    errorContainer: pick(mcu.MaterialDynamicColors.errorContainer),
    onErrorContainer: pick(mcu.MaterialDynamicColors.onErrorContainer),
    surface: pick(mcu.MaterialDynamicColors.surface),
    onSurface: pick(mcu.MaterialDynamicColors.onSurface),
    surfaceDim: pick(mcu.MaterialDynamicColors.surfaceDim),
    surfaceBright: pick(mcu.MaterialDynamicColors.surfaceBright),
    surfaceContainerLowest: pick(mcu.MaterialDynamicColors.surfaceContainerLowest),
    surfaceContainerLow: pick(mcu.MaterialDynamicColors.surfaceContainerLow),
    surfaceContainer: pick(mcu.MaterialDynamicColors.surfaceContainer),
    surfaceContainerHigh: pick(mcu.MaterialDynamicColors.surfaceContainerHigh),
    surfaceContainerHighest: pick(mcu.MaterialDynamicColors.surfaceContainerHighest),
    onSurfaceVariant: pick(mcu.MaterialDynamicColors.onSurfaceVariant),
    outline: pick(mcu.MaterialDynamicColors.outline),
    outlineVariant: pick(mcu.MaterialDynamicColors.outlineVariant),
    shadow: pick(mcu.MaterialDynamicColors.shadow),
    scrim: pick(mcu.MaterialDynamicColors.scrim),
    inverseSurface: pick(mcu.MaterialDynamicColors.inverseSurface),
    onInverseSurface: pick(mcu.MaterialDynamicColors.inverseOnSurface),
    inversePrimary: pick(mcu.MaterialDynamicColors.inversePrimary),
    surfaceTint: pick(mcu.MaterialDynamicColors.surfaceTint),
    primaryFixed: pick(mcu.MaterialDynamicColors.primaryFixed),
    primaryFixedDim: pick(mcu.MaterialDynamicColors.primaryFixedDim),
    onPrimaryFixed: pick(mcu.MaterialDynamicColors.onPrimaryFixed),
    onPrimaryFixedVariant: pick(mcu.MaterialDynamicColors.onPrimaryFixedVariant),
    secondaryFixed: pick(mcu.MaterialDynamicColors.secondaryFixed),
    secondaryFixedDim: pick(mcu.MaterialDynamicColors.secondaryFixedDim),
    onSecondaryFixed: pick(mcu.MaterialDynamicColors.onSecondaryFixed),
    onSecondaryFixedVariant: pick(mcu.MaterialDynamicColors.onSecondaryFixedVariant),
    tertiaryFixed: pick(mcu.MaterialDynamicColors.tertiaryFixed),
    tertiaryFixedDim: pick(mcu.MaterialDynamicColors.tertiaryFixedDim),
    onTertiaryFixed: pick(mcu.MaterialDynamicColors.onTertiaryFixed),
    onTertiaryFixedVariant: pick(mcu.MaterialDynamicColors.onTertiaryFixedVariant),
  );
}

int _blendArgb(int a, int b, double fraction) {
  final double t = fraction.clamp(0.0, 1.0);
  int lerp(int x, int y) => (x + (y - x) * t).round().clamp(0, 255);
  return (lerp((a >> 24) & 0xFF, (b >> 24) & 0xFF) << 24) |
      (lerp((a >> 16) & 0xFF, (b >> 16) & 0xFF) << 16) |
      (lerp((a >> 8) & 0xFF, (b >> 8) & 0xFF) << 8) |
      lerp(a & 0xFF, b & 0xFF);
}

/// WCAG 对比度（用于 expressive on-colors 的 4.5 阈值判断）。
double _contrastRatio(Color a, Color b) {
  double lum(Color c) {
    double channel(double v) =>
        v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
  }

  final double la = lum(a);
  final double lb = lum(b);
  final double lighter = la > lb ? la : lb;
  final double darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

/// ImageToolbox `withDynamicErrorColors`。
ColorScheme _withDynamicErrorColors(
  ColorScheme scheme,
  ColorStyle style,
  bool isDark,
  int? errorSeed,
) {
  final double hue;
  if (errorSeed != null) {
    hue = mcu.Hct.fromInt(errorSeed).hue;
  } else {
    hue = dynamicErrorHueOf(
      mcu.Hct.fromInt(scheme.primary.toARGB32()).hue,
    );
  }
  final mcu.TonalPalette palette = mcu.TonalPalette.of(
    hue,
    dynamicErrorChromaOf(style),
  );
  final int errorTone = isDark ? 70 : 30;
  final int onErrorTone = isDark ? 22 : 84;
  final int errorContainerTone = isDark ? 30 : 78;
  final int onErrorContainerTone = isDark ? 84 : 22;
  final int primary = scheme.primary.toARGB32();
  final int primaryContainer = scheme.primaryContainer.toARGB32();
  return scheme.copyWith(
    error: Color(
      _blendArgb(palette.get(errorTone), primary, 0.15),
    ),
    onError: Color(palette.get(onErrorTone)),
    errorContainer: Color(
      _blendArgb(palette.get(errorContainerTone), primaryContainer, 0.15),
    ),
    onErrorContainer: Color(palette.get(onErrorContainerTone)),
  );
}

/// ImageToolbox `withExpressiveOnColors`。
ColorScheme _withExpressiveOnColors(ColorScheme scheme, bool isDark) {
  Color? expressiveOn(Color color) {
    final mcu.TonalPalette palette = _paletteFromInt(
      color.toARGB32(),
    );
    final List<int> tones = isDark
        ? <int>[for (int t = 22; t >= 10; t--) t]
        : const <int>[96, 97, 98];
    for (final int tone in tones) {
      final Color candidate = Color(palette.get(tone));
      if (_contrastRatio(candidate, color) >= 4.5) {
        return candidate;
      }
    }
    return null;
  }

  return scheme.copyWith(
    onPrimary: expressiveOn(scheme.primary) ?? scheme.onPrimary,
    onSecondary: expressiveOn(scheme.secondary) ?? scheme.onSecondary,
    onTertiary: expressiveOn(scheme.tertiary) ?? scheme.onTertiary,
  );
}

/// ImageToolbox `withContrastingSurfaces`（仅浅色；chroma 上限 12）。
ColorScheme _withContrastingSurfaces(ColorScheme scheme, int? surfaceSeed) {
  if (scheme.brightness == Brightness.dark) {
    return scheme;
  }
  final mcu.Hct seed = mcu.Hct.fromInt(
    surfaceSeed ?? scheme.surface.toARGB32(),
  );
  Color surfaceColor(double tone, [double chromaMultiplier = 1.0]) {
    final double chroma = (seed.chroma * chromaMultiplier).clamp(0.0, 12.0);
    return Color(mcu.TonalPalette.of(seed.hue, chroma).get(tone.round()));
  }

  return scheme.copyWith(
    surface: surfaceColor(97),
    surfaceBright: surfaceColor(99),
    surfaceDim: surfaceColor(82, 1.8),
    surfaceContainerLowest: surfaceColor(100),
    surfaceContainerLow: surfaceColor(94, 1.2),
    surfaceContainer: surfaceColor(91, 1.4),
    surfaceContainerHigh: surfaceColor(88, 1.6),
    surfaceContainerHighest: surfaceColor(85, 1.8),
  );
}

/// TonalPalette.fromInt（Kotlin API）的 Dart 等价：按颜色的 HCT hue/chroma 建调色板。
mcu.TonalPalette _paletteFromInt(int argb) {
  final mcu.Hct hct = mcu.Hct.fromInt(argb);
  return mcu.TonalPalette.of(hct.hue, hct.chroma);
}

/// ImageToolbox isAmoledModeExtended：把全部 surface 族彻底压成纯黑
/// （标准 AMOLED 仍保留被抬升的容器色；扩展模式连容器也黑）。
ColorScheme _extendAmoled(ColorScheme s) {
  const Color black = Color(0xFF000000);
  return s.copyWith(
    surface: black,
    surfaceDim: black,
    surfaceBright: black,
    surfaceContainerLowest: black,
    surfaceContainerLow: black,
    surfaceContainer: black,
    surfaceContainerHigh: black,
    surfaceContainerHighest: black,
  );
}
