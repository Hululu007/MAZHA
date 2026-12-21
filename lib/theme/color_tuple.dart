import 'package:m3_catvod/theme/theme_style.dart';
import 'package:material_color_utilities/material_color_utilities.dart' as mcu;
import 'package:material_ui/material_ui.dart';

/// 六槽颜色元组 —— 迁移自 ImageToolbox `ColorTuple`（`lib/dynamic-theme/.../DynamicTheme.kt`）：
/// primary 必填，其余槽位可空（为空时用 HCT 派生，见 [ColorTuple.fromPrimary]）。
///
/// 所有颜色用 ARGB int（`0xAARRGGBB`）保存，便于 JSON 持久化。
class ColorTuple {
  const ColorTuple({
    required this.primary,
    this.secondary,
    this.tertiary,
    this.surface,
    this.neutralVariant,
    this.error,
  });

  final int primary;
  final int? secondary;
  final int? tertiary;
  final int? surface;
  final int? neutralVariant;
  final int? error;

  /// 按 ImageToolbox `ColorTupleDefaults` 的派生规则补齐缺失槽位：
  /// - secondary: 主色 hue + chroma/3（14..28），tone 80
  /// - tertiary: (hue+60)%360 + chroma/2（20..42），tone 80
  /// - surface / neutralVariant: 主色 hue + min(chroma/12, 4)，tone 90
  /// - error: 动态 error hue + 风格 error chroma，tone 82
  factory ColorTuple.fromPrimary(
    int primary, {
    ColorStyle style = ColorStyle.tonalSpot,
  }) {
    return ColorTuple(
      primary: primary,
      secondary: calculateSecondaryColor(primary),
      tertiary: calculateTertiaryColor(primary),
      surface: calculateSurfaceColor(primary),
      neutralVariant: calculateNeutralVariantColor(primary),
      error: calculateErrorColor(primary, style: style),
    );
  }

  Color get primaryColor => Color(primary);

  ColorTuple copyWith({
    int? primary,
    Object? secondary = _unset,
    Object? tertiary = _unset,
    Object? surface = _unset,
    Object? neutralVariant = _unset,
    Object? error = _unset,
  }) {
    return ColorTuple(
      primary: primary ?? this.primary,
      secondary: secondary == _unset ? this.secondary : secondary as int?,
      tertiary: tertiary == _unset ? this.tertiary : tertiary as int?,
      surface: surface == _unset ? this.surface : surface as int?,
      neutralVariant: neutralVariant == _unset
          ? this.neutralVariant
          : neutralVariant as int?,
      error: error == _unset ? this.error : error as int?,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'primary': primary,
    'secondary': secondary,
    'tertiary': tertiary,
    'surface': surface,
    'neutralVariant': neutralVariant,
    'error': error,
  };

  static ColorTuple? fromJson(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final int? primary = (raw['primary'] as num?)?.toInt();
    if (primary == null) {
      return null;
    }
    int? slot(String key) => (raw[key] as num?)?.toInt();
    return ColorTuple(
      primary: primary,
      secondary: slot('secondary'),
      tertiary: slot('tertiary'),
      surface: slot('surface'),
      neutralVariant: slot('neutralVariant'),
      error: slot('error'),
    );
  }

  List<int> get previewColors => <int>[
    primary,
    ?secondary,
    ?tertiary,
  ];

  @override
  bool operator ==(Object other) =>
      other is ColorTuple &&
      other.primary == primary &&
      other.secondary == secondary &&
      other.tertiary == tertiary &&
      other.surface == surface &&
      other.neutralVariant == neutralVariant &&
      other.error == error;

  @override
  int get hashCode =>
      Object.hash(primary, secondary, tertiary, surface, neutralVariant, error);
}

const Object _unset = Object();

/// ImageToolbox `ColorTupleDefaults.defaultColorTuples` 的 16 个默认主色。
const List<int> kColorTupleDefaultPrimaries = <int>[
  0xFFF8130D,
  0xFF7A000B,
  0xFF8A3A00,
  0xFFFF7900,
  0xFFFCF721,
  0xFF88DD20,
  0xFF16B16E,
  0xFF01A0A3,
  0xFF005FFF,
  0xFFFA64E1,
  0xFFD7036A,
  0xFFDB94FE,
  0xFF7B2BEC,
  0xFF022B6D,
  0xFFFFFFFF,
  0xFF000000,
];

/// 16 个默认元组（其余槽位由主色派生）。
final List<ColorTuple> kDefaultColorTuples = <ColorTuple>[
  for (final int primary in kColorTupleDefaultPrimaries)
    ColorTuple.fromPrimary(primary),
];

/// ImageToolbox `dynamicErrorChroma`：不同配色风格的 error chroma。
double dynamicErrorChromaOf(ColorStyle style) => switch (style) {
  ColorStyle.neutral => 56,
  ColorStyle.tonalSpot => 72,
  ColorStyle.expressive => 76,
  ColorStyle.vibrant => 80,
  _ => 72,
};

/// ImageToolbox `dynamicErrorHue`：按主色 hue 分段取 error hue。
double dynamicErrorHueOf(double hue) {
  const List<double> breakpoints = <double>[0, 3, 13, 23, 33, 43, 153, 273, 360];
  const List<double> hues = <double>[12, 22, 32, 12, 22, 32, 22, 12];
  int index = 0;
  for (int i = 0; i < breakpoints.length; i++) {
    if (hue >= breakpoints[i]) {
      index = i;
    }
  }
  return hues[index.clamp(0, hues.length - 1)];
}

mcu.Hct _hctOf(int argb) => mcu.Hct.fromInt(argb);

/// secondary: 主色 hue + chroma/3（14..28），tone 80。
int calculateSecondaryColor(int primary) {
  final mcu.Hct hct = _hctOf(primary);
  final double chroma = (hct.chroma / 3.0).clamp(14.0, 28.0);
  return mcu.TonalPalette.of(hct.hue, chroma).get(80);
}

/// tertiary: (hue+60)%360 + chroma/2（20..42），tone 80。
int calculateTertiaryColor(int primary) {
  final mcu.Hct hct = _hctOf(primary);
  final double hue = (hct.hue + 60) % 360;
  final double chroma = (hct.chroma / 2.0).clamp(20.0, 42.0);
  return mcu.TonalPalette.of(hue, chroma).get(80);
}

/// surface: 主色 hue + min(chroma/12, 4)，tone 90。
int calculateSurfaceColor(int primary) {
  final mcu.Hct hct = _hctOf(primary);
  final double chroma = (hct.chroma / 12.0).clamp(0.0, 4.0);
  return mcu.TonalPalette.of(hct.hue, chroma).get(90);
}

/// neutralVariant 与 surface 相同（ImageToolbox `calculateNeutralVariantColor`）。
int calculateNeutralVariantColor(int primary) => calculateSurfaceColor(primary);

/// error: 动态 error hue + 风格 error chroma，tone 82。
int calculateErrorColor(
  int primary, {
  ColorStyle style = ColorStyle.tonalSpot,
}) {
  final mcu.Hct hct = _hctOf(primary);
  return mcu.TonalPalette.of(
    dynamicErrorHueOf(hct.hue),
    dynamicErrorChromaOf(style),
  ).get(82);
}

int _blend(int a, int b, double fraction) {
  final double t = fraction.clamp(0.0, 1.0);
  int lerp(int x, int y) => (x + (y - x) * t).round().clamp(0, 255);
  final int aa = (a >> 24) & 0xFF;
  final int ar = (a >> 16) & 0xFF;
  final int ag = (a >> 8) & 0xFF;
  final int ab = a & 0xFF;
  final int ba = (b >> 24) & 0xFF;
  final int br = (b >> 16) & 0xFF;
  final int bg = (b >> 8) & 0xFF;
  final int bb = b & 0xFF;
  return (lerp(aa, ba) << 24) |
      (lerp(ar, br) << 16) |
      (lerp(ag, bg) << 8) |
      lerp(ab, bb);
}

/// 色盲模拟类型（ImageToolbox `ColorBlindType` 8 种）。
enum ColorBlindType {
  protanomaly('红色弱'),
  deuteranomaly('绿色弱'),
  tritanomaly('蓝色弱'),
  protanopia('红色盲'),
  deuteranopia('绿色盲'),
  tritanopia('蓝色盲'),
  achromatomaly('全色弱'),
  achromatopsia('全色盲');

  const ColorBlindType(this.label);

  final String label;
}

/// 存档里色盲类型名 → 枚举；null / 未知 = 不启用。
ColorBlindType? colorBlindTypeFromName(String? name) {
  for (final ColorBlindType type in ColorBlindType.values) {
    if (type.name == name) {
      return type;
    }
  }
  return null;
}

/// ImageToolbox `ColorBlindUtils` 的 8 组 RGB 变换矩阵（行主序 3x3）。
const Map<ColorBlindType, List<double>> kColorBlindMatrices =
    <ColorBlindType, List<double>>{
      ColorBlindType.protanomaly: <double>[
        0.817, 0.183, 0.0,
        0.333, 0.667, 0.0,
        0.0, 0.125, 0.875,
      ],
      ColorBlindType.deuteranomaly: <double>[
        0.8, 0.2, 0.0,
        0.258, 0.742, 0.0,
        0.0, 0.142, 0.858,
      ],
      ColorBlindType.tritanomaly: <double>[
        0.967, 0.033, 0.0,
        0.0, 0.733, 0.267,
        0.0, 0.183, 0.817,
      ],
      ColorBlindType.protanopia: <double>[
        0.567, 0.433, 0.0,
        0.558, 0.442, 0.0,
        0.0, 0.242, 0.758,
      ],
      ColorBlindType.deuteranopia: <double>[
        0.625, 0.375, 0.0,
        0.7, 0.3, 0.0,
        0.0, 0.3, 0.7,
      ],
      ColorBlindType.tritanopia: <double>[
        0.95, 0.05, 0.0,
        0.0, 0.433, 0.567,
        0.0, 0.475, 0.525,
      ],
      ColorBlindType.achromatomaly: <double>[
        0.618, 0.320, 0.062,
        0.163, 0.775, 0.062,
        0.163, 0.320, 0.516,
      ],
      ColorBlindType.achromatopsia: <double>[
        0.299, 0.587, 0.114,
        0.299, 0.587, 0.114,
        0.299, 0.587, 0.114,
      ],
    };

/// 对单个颜色应用色盲矩阵（保留 alpha，RGB 比例 0..1 线性变换后 clamp）。
int applyColorBlindMatrix(int argb, ColorBlindType type) {
  final List<double> m = kColorBlindMatrices[type]!;
  final double r = ((argb >> 16) & 0xFF) / 255.0;
  final double g = ((argb >> 8) & 0xFF) / 255.0;
  final double b = (argb & 0xFF) / 255.0;
  final double nr = (m[0] * r + m[1] * g + m[2] * b).clamp(0.0, 1.0);
  final double ng = (m[3] * r + m[4] * g + m[5] * b).clamp(0.0, 1.0);
  final double nb = (m[6] * r + m[7] * g + m[8] * b).clamp(0.0, 1.0);
  return (argb & 0xFF000000) |
      ((nr * 255).round() << 16) |
      ((ng * 255).round() << 8) |
      (nb * 255).round();
}

/// 对整个 ColorScheme 应用色盲变换（ImageToolbox `toColorBlind`）。
ColorScheme toColorBlindScheme(ColorScheme s, ColorBlindType type) {
  Color f(Color c) => Color(applyColorBlindMatrix(c.toARGB32(), type));
  return s.copyWith(
    primary: f(s.primary),
    onPrimary: f(s.onPrimary),
    primaryContainer: f(s.primaryContainer),
    onPrimaryContainer: f(s.onPrimaryContainer),
    primaryFixed: f(s.primaryFixed),
    primaryFixedDim: f(s.primaryFixedDim),
    onPrimaryFixed: f(s.onPrimaryFixed),
    onPrimaryFixedVariant: f(s.onPrimaryFixedVariant),
    secondary: f(s.secondary),
    onSecondary: f(s.onSecondary),
    secondaryContainer: f(s.secondaryContainer),
    onSecondaryContainer: f(s.onSecondaryContainer),
    secondaryFixed: f(s.secondaryFixed),
    secondaryFixedDim: f(s.secondaryFixedDim),
    onSecondaryFixed: f(s.onSecondaryFixed),
    onSecondaryFixedVariant: f(s.onSecondaryFixedVariant),
    tertiary: f(s.tertiary),
    onTertiary: f(s.onTertiary),
    tertiaryContainer: f(s.tertiaryContainer),
    onTertiaryContainer: f(s.onTertiaryContainer),
    tertiaryFixed: f(s.tertiaryFixed),
    tertiaryFixedDim: f(s.tertiaryFixedDim),
    onTertiaryFixed: f(s.onTertiaryFixed),
    onTertiaryFixedVariant: f(s.onTertiaryFixedVariant),
    error: f(s.error),
    onError: f(s.onError),
    errorContainer: f(s.errorContainer),
    onErrorContainer: f(s.onErrorContainer),
    surface: f(s.surface),
    onSurface: f(s.onSurface),
    surfaceDim: f(s.surfaceDim),
    surfaceBright: f(s.surfaceBright),
    surfaceContainerLowest: f(s.surfaceContainerLowest),
    surfaceContainerLow: f(s.surfaceContainerLow),
    surfaceContainer: f(s.surfaceContainer),
    surfaceContainerHigh: f(s.surfaceContainerHigh),
    surfaceContainerHighest: f(s.surfaceContainerHighest),
    onSurfaceVariant: f(s.onSurfaceVariant),
    outline: f(s.outline),
    outlineVariant: f(s.outlineVariant),
    shadow: f(s.shadow),
    scrim: f(s.scrim),
    inverseSurface: f(s.inverseSurface),
    onInverseSurface: f(s.onInverseSurface),
    inversePrimary: f(s.inversePrimary),
    surfaceTint: f(s.surfaceTint),
  );
}

/// ImageToolbox `invertColors`：对全部槽位做 `xor 0x00FFFFFF`。
ColorScheme invertSchemeColors(ColorScheme s) {
  Color f(Color c) => Color(c.toARGB32() ^ 0x00FFFFFF);
  return s.copyWith(
    primary: f(s.primary),
    onPrimary: f(s.onPrimary),
    primaryContainer: f(s.primaryContainer),
    onPrimaryContainer: f(s.onPrimaryContainer),
    primaryFixed: f(s.primaryFixed),
    primaryFixedDim: f(s.primaryFixedDim),
    onPrimaryFixed: f(s.onPrimaryFixed),
    onPrimaryFixedVariant: f(s.onPrimaryFixedVariant),
    secondary: f(s.secondary),
    onSecondary: f(s.onSecondary),
    secondaryContainer: f(s.secondaryContainer),
    onSecondaryContainer: f(s.onSecondaryContainer),
    secondaryFixed: f(s.secondaryFixed),
    secondaryFixedDim: f(s.secondaryFixedDim),
    onSecondaryFixed: f(s.onSecondaryFixed),
    onSecondaryFixedVariant: f(s.onSecondaryFixedVariant),
    tertiary: f(s.tertiary),
    onTertiary: f(s.onTertiary),
    tertiaryContainer: f(s.tertiaryContainer),
    onTertiaryContainer: f(s.onTertiaryContainer),
    tertiaryFixed: f(s.tertiaryFixed),
    tertiaryFixedDim: f(s.tertiaryFixedDim),
    onTertiaryFixed: f(s.onTertiaryFixed),
    onTertiaryFixedVariant: f(s.onTertiaryFixedVariant),
    error: f(s.error),
    onError: f(s.onError),
    errorContainer: f(s.errorContainer),
    onErrorContainer: f(s.onErrorContainer),
    surface: f(s.surface),
    onSurface: f(s.onSurface),
    surfaceDim: f(s.surfaceDim),
    surfaceBright: f(s.surfaceBright),
    surfaceContainerLowest: f(s.surfaceContainerLowest),
    surfaceContainerLow: f(s.surfaceContainerLow),
    surfaceContainer: f(s.surfaceContainer),
    surfaceContainerHigh: f(s.surfaceContainerHigh),
    surfaceContainerHighest: f(s.surfaceContainerHighest),
    onSurfaceVariant: f(s.onSurfaceVariant),
    outline: f(s.outline),
    outlineVariant: f(s.outlineVariant),
    shadow: f(s.shadow),
    scrim: f(s.scrim),
    inverseSurface: f(s.inverseSurface),
    onInverseSurface: f(s.onInverseSurface),
    inversePrimary: f(s.inversePrimary),
    surfaceTint: f(s.surfaceTint),
  );
}

/// ImageToolbox `toAmoled(amoledMode)`：AMOLED 黑化。
///
/// 仅暗色生效：surface/background 纯黑，primary/secondary/tertiary/error 族与
/// surfaceContainer* 等按 0.3 / 0.5 比例向黑混合，on* 与 outline 按 0.1 / 0.2 混合。
ColorScheme toAmoledScheme(ColorScheme s) {
  int darken(int argb, double f) => _blend(argb, 0xFF000000, f);
  Color fd(Color c, double f) => Color(darken(c.toARGB32(), f));
  const int black = 0xFF000000;
  return s.copyWith(
    primary: fd(s.primary, 0.3),
    primaryContainer: fd(s.primaryContainer, 0.3),
    inversePrimary: fd(s.inversePrimary, 0.3),
    secondary: fd(s.secondary, 0.3),
    secondaryContainer: fd(s.secondaryContainer, 0.3),
    tertiary: fd(s.tertiary, 0.3),
    tertiaryContainer: fd(s.tertiaryContainer, 0.3),
    error: fd(s.error, 0.3),
    errorContainer: fd(s.errorContainer, 0.3),
    primaryFixed: fd(s.primaryFixed, 0.3),
    primaryFixedDim: fd(s.primaryFixedDim, 0.3),
    secondaryFixed: fd(s.secondaryFixed, 0.3),
    secondaryFixedDim: fd(s.secondaryFixedDim, 0.3),
    tertiaryFixed: fd(s.tertiaryFixed, 0.3),
    tertiaryFixedDim: fd(s.tertiaryFixedDim, 0.3),
    onPrimary: fd(s.onPrimary, 0.1),
    onPrimaryContainer: fd(s.onPrimaryContainer, 0.1),
    onSecondary: fd(s.onSecondary, 0.1),
    onSecondaryContainer: fd(s.onSecondaryContainer, 0.1),
    onTertiary: fd(s.onTertiary, 0.1),
    onTertiaryContainer: fd(s.onTertiaryContainer, 0.1),
    onSurface: fd(s.onSurface, 0.1),
    onSurfaceVariant: fd(s.onSurfaceVariant, 0.1),
    onInverseSurface: fd(s.onInverseSurface, 0.1),
    onError: fd(s.onError, 0.1),
    onErrorContainer: fd(s.onErrorContainer, 0.1),
    onPrimaryFixed: fd(s.onPrimaryFixed, 0.1),
    onPrimaryFixedVariant: fd(s.onPrimaryFixedVariant, 0.1),
    onSecondaryFixed: fd(s.onSecondaryFixed, 0.1),
    onSecondaryFixedVariant: fd(s.onSecondaryFixedVariant, 0.1),
    onTertiaryFixed: fd(s.onTertiaryFixed, 0.1),
    onTertiaryFixedVariant: fd(s.onTertiaryFixedVariant, 0.1),
    outline: fd(s.outline, 0.2),
    outlineVariant: fd(s.outlineVariant, 0.2),
    surface: const Color(black),
    inverseSurface: fd(s.inverseSurface, 0.5),
    scrim: fd(s.scrim, 0.5),
    surfaceBright: fd(s.surfaceBright, 0.5),
    surfaceDim: fd(s.surfaceDim, 0.5),
    surfaceContainerLowest: fd(s.surfaceContainerLowest, 0.5),
    surfaceContainerLow: fd(s.surfaceContainerLow, 0.5),
    surfaceContainer: fd(s.surfaceContainer, 0.5),
    surfaceContainerHigh: fd(s.surfaceContainerHigh, 0.5),
    surfaceContainerHighest: fd(s.surfaceContainerHighest, 0.5),
  );
}

/// 向黑色混合（供 AMOLED 与背景透明测试使用）。
int blendWithBlack(int argb, double fraction) =>
    _blend(argb, 0xFF000000, fraction);

/// Emoji 主色候选（ImageToolbox `useEmojiAsPrimaryColor` 的本地化实现）：
/// 选择 emoji 后以其代表色作为主题主色种子。
class EmojiPrimary {
  const EmojiPrimary(this.emoji, this.argb);

  final String emoji;
  final int argb; // 0xAARRGGBB
}

const List<EmojiPrimary> kEmojiPrimaries = <EmojiPrimary>[
  EmojiPrimary('🍎', 0xFFE53935),
  EmojiPrimary('🍊', 0xFFFB8C00),
  EmojiPrimary('🍋', 0xFFFDD835),
  EmojiPrimary('🥑', 0xFF7CB342),
  EmojiPrimary('🌿', 0xFF2E7D32),
  EmojiPrimary('🐬', 0xFF29B6F6),
  EmojiPrimary('🫐', 0xFF3949AB),
  EmojiPrimary('🍇', 0xFF8E24AA),
  EmojiPrimary('🌸', 0xFFEC407A),
  EmojiPrimary('🔥', 0xFFD84315),
  EmojiPrimary('☕', 0xFF6D4C41),
  EmojiPrimary('🌙', 0xFF303F9F),
  EmojiPrimary('⭐', 0xFFFFB300),
  EmojiPrimary('🍀', 0xFF43A047),
  EmojiPrimary('🧊', 0xFF4DD0E1),
  EmojiPrimary('🎨', 0xFFAB47BC),
];
