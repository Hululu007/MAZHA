import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/theme/color_scheme.dart';
import 'package:m3_catvod/theme/color_tuple.dart';
import 'package:m3_catvod/theme/customization_tokens.dart';
import 'package:m3_catvod/theme/theme_style.dart';
import 'package:m3_catvod/ui/widgets/emoji_catalog.dart';
import 'package:material_ui/material_ui.dart';

/// 主题种子来源解析结果（seed + 可选六槽 tuple）。
class AppearanceColoring {
  const AppearanceColoring({required this.seed, this.tuple});

  final Color seed;
  final ColorTuple? tuple;
}

/// 种子优先级（迁移自 ImageToolbox 的取色顺序，按 MAZHA 的设置字段落地）：
/// emoji 主色 > 背景取色 > 图片取色（image monet）> 六槽 tuple >
/// 手选主色 > 系统强调色 > 默认品牌色。
AppearanceColoring resolveAppearanceColoring(
  AppearanceSettings settings, {
  Color? accent,
  Color? imageSeed,
}) {
  if (settings.useEmojiAsPrimaryColor) {
    final int? index = settings.selectedEmojiIndex;
    // R1.1：选择器返回的是完整目录（kEmojiPrimaryOptions，71 项）的下标，
    // 只查兼容的 kEmojiPrimaries（16 项）会让第 17 项之后的 emoji 静默失效。
    if (index != null && index >= 0 && index < kEmojiPrimaryOptions.length) {
      return AppearanceColoring(
        seed: Color(kEmojiPrimaryOptions[index].argb),
      );
    }
  }
  final bg = settings.appBackground;
  if (bg.enabled && bg.useBackgroundColors && !settings.dynamicColors) {
    return AppearanceColoring(seed: bg.primaryColor);
  }
  if (settings.allowImageMonet && !settings.dynamicColors && imageSeed != null) {
    return AppearanceColoring(seed: imageSeed);
  }
  final ColorTuple? tuple = settings.colorTuple;
  if (tuple != null) {
    return AppearanceColoring(seed: tuple.primaryColor, tuple: tuple);
  }
  if (settings.primaryColor != null) {
    return AppearanceColoring(seed: Color(settings.primaryColor!));
  }
  return AppearanceColoring(
    seed: accent ?? const Color(kDefaultPrimaryColor),
  );
}

/// 全局唯一的「外观设置 → ColorScheme」入口（app.dart 与 theme_preview 共用）。
///
/// [dynamicBase] 为系统动态色（DynamicColorBuilder 提供的 light/dark scheme），
/// 仅在 `settings.dynamicColors` 打开且系统支持时使用。
ColorScheme resolveAppearanceScheme(
  AppearanceSettings settings, {
  required Brightness brightness,
  Color? accent,
  Color? imageSeed,
  ColorScheme? dynamicBase,
}) {
  final bool useDynamic = settings.dynamicColors && dynamicBase != null;
  final AppearanceColoring coloring = resolveAppearanceColoring(
    settings,
    accent: accent,
    imageSeed: imageSeed,
  );
  final ColorScheme scheme = resolveColorScheme(
    brightness: brightness,
    seed: coloring.seed,
    style: settings.colorStyle,
    pureBlack: settings.pureBlack,
    tuple: useDynamic ? null : coloring.tuple,
    contrastLevel: settings.contrastLevel,
    invertColors: settings.invertColors,
    colorBlindType: settings.colorBlindType,
    dynamicBase: useDynamic ? dynamicBase : null,
    amoledExtended: settings.amoledExtended,
  );
  if (!settings.appBackground.enabled) {
    return scheme;
  }
  return _fadeSurfaceFamily(scheme, settings.appBackground.transparency);
}

/// 应用背景开启时，按 ImageToolbox `withAppBackground` 的口径把表面族颜色
/// 部分透明化：`alpha = 1 - easeOutQuad(transparency) * (dark ? 0.30 : 0.38)`。
/// transparency 0→表面完全不透明；1→深色表面保留 70% 不透明度、浅色 62%，
/// 背景最多透出 30% / 38%——保证叠加在渐变上的文字仍有对比度。
/// 背景层本身满不透明绘制（[AppBackgroundLayer]），页面 Scaffold 显式使用
/// `SurfaceLevel.page.colorOf(cs)` 时也透过 alpha 看到背景。
ColorScheme _fadeSurfaceFamily(ColorScheme scheme, double transparency) {
  final double t = transparency.clamp(0.0, 1.0);
  final double eased = 1.0 - (1.0 - t) * (1.0 - t); // EaseOutQuad
  final double wallpaperAlpha = eased * (scheme.brightness == Brightness.dark ? 0.30 : 0.38);
  final double alpha = 1.0 - wallpaperAlpha;
  Color fade(Color c) => c.withValues(alpha: c.a * alpha);
  return scheme.copyWith(
    surface: fade(scheme.surface),
    surfaceDim: fade(scheme.surfaceDim),
    surfaceBright: fade(scheme.surfaceBright),
    surfaceContainerLowest: fade(scheme.surfaceContainerLowest),
    surfaceContainerLow: fade(scheme.surfaceContainerLow),
    surfaceContainer: fade(scheme.surfaceContainer),
    surfaceContainerHigh: fade(scheme.surfaceContainerHigh),
    surfaceContainerHighest: fade(scheme.surfaceContainerHighest),
  );
}

/// 把外观设置投影成全局自定义 Token（唯一来源，供 [buildAppTheme] 使用）。
MazhaCustomizationTokens customizationTokensOf(AppearanceSettings settings) {
  return MazhaCustomizationTokens(
    borderWidth: settings.borderWidth,
    iconShape: settings.iconShape,
    shadowContainer: settings.shadowContainer,
    shadowAppBar: settings.shadowAppBar,
    shadowButton: settings.shadowButton,
    shadowFab: settings.shadowFab,
    shadowSwitch: settings.shadowSwitch,
    shadowSlider: settings.shadowSlider,
  );
}
