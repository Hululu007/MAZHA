import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:m3_catvod/theme/customization_tokens.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/shape.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:m3_catvod/ui/typography.dart';
import 'package:m3_catvod/ui/widgets/app_slider.dart';
import 'package:material_ui/material_ui.dart';

/// 页面转场（R4.3，BunPod 对齐）：只覆盖 Android，用 FadeForwards（与 BunPod
/// `PageTransitionsTheme` 的 `FadeForwardsPageTransitionsBuilder` 一致）；
/// iOS 留给 material_ui 默认回退的 Cupertino 转场，其余平台保持默认。
///
/// `backgroundColor` 显式传当前主题页面底色：FadeForwards 默认取
/// `ColorScheme.surface`，在纯黑等变体下与页面层不一致时会闪出黑缝。
PageTransitionsTheme _pageTransitionsThemeOf(ColorScheme colorScheme) {
  final Color page = SurfaceLevel.page.colorOf(colorScheme);
  return PageTransitionsTheme(
    builders: <TargetPlatform, PageTransitionsBuilder>{
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(
        backgroundColor: page,
      ),
    },
  );
}

const _actionIconTheme = ActionIconThemeData(
  backButtonIconBuilder: _backButtonIcon,
  closeButtonIconBuilder: _closeButtonIcon,
);

Widget _backButtonIcon(BuildContext context) =>
    GlyphIcon(AppGlyphs.backFor(Theme.of(context).platform));

Widget _closeButtonIcon(BuildContext context) =>
    const GlyphIcon(AppGlyphs.close);

/// 与 FlClash `watchAppTheme` 同一套拼装顺序：
/// useMaterial3 → colorScheme → 形状（超椭圆连续圆角）→ 层叠表面 → iOS 字阶。
/// 三个 with* 扩展都来自 vendored 的 `lib/ui`，改这里就等于改全站观感。
ThemeData buildAppTheme({
  required ColorScheme colorScheme,
  required Brightness brightness,
  String? fontFamily,
  MazhaCustomizationTokens customization =
      MazhaCustomizationTokens.defaults,
  bool appBackgroundEnabled = false,
}) {
  ThemeData theme = ThemeData(
    useMaterial3: true,
    pageTransitionsTheme: _pageTransitionsThemeOf(colorScheme),
    actionIconTheme: _actionIconTheme,
    colorScheme: colorScheme,
    fontFamily: fontFamily,
    sliderTheme: appSliderTheme(colorScheme),
    extensions: [
      if (brightness == Brightness.dark) ElevatedColorScheme(colorScheme.elevated),
    ],
  ).withAppShapes.withAppSurfaces.withAppTypography.withAppCustomization(
    customization,
  );
  if (appBackgroundEnabled) {
    // 应用背景层画在 AppFrame 的 Stack 底层；页面 Scaffold 需透出背景。
    theme = theme.copyWith(scaffoldBackgroundColor: Colors.transparent);
  }
  return theme;
}

/// 平台兜底字体：中文优先思源/系统黑体，避免 JetBrainsMono 之类等宽字体
/// 落到正文（FlClash 里由 `appFontFamilyFallback` 负责，这里等价实现）。
List<String> fontFamilyFallback({
  required TargetPlatform platform,
  required List<Locale> locales,
}) {
  final isZh = locales.any((locale) => locale.languageCode == 'zh');
  if (!isZh) {
    return const [];
  }
  return switch (platform) {
    TargetPlatform.android => const ['Noto Sans CJK SC', 'Source Han Sans SC'],
    TargetPlatform.iOS || TargetPlatform.macOS => const ['PingFang SC'],
    TargetPlatform.windows => const ['Microsoft YaHei'],
    TargetPlatform.linux => const ['Noto Sans CJK SC'],
    _ => const [],
  };
}

/// 当前平台（UI 里偶尔要按平台挑图标，避免到处写 `Platform.isX`）。
TargetPlatform get currentPlatform => defaultTargetPlatform;
