import 'package:m3_catvod/theme/theme_style.dart';
import 'package:m3_catvod/ui/shape.dart';
import 'package:material_ui/material_ui.dart';

/// 统一「自定义外观」Token —— 由 [AppearanceSettings] 投影出来的唯一主题
/// 扩展（挂到 `ThemeData.extensions`，组件只读这里，不允许另存状态）。
///
/// 字段对应 ImageToolbox 自定义分组：
/// - [borderWidth]：容器/卡片/弹窗描边宽度（0..1.5dp）
/// - [iconShape]：图标/入口容器形状（[AppIconShape]）
/// - 6 个阴影开关：容器 / AppBar / 按钮 / FAB / 开关 / 滑块
///   （MAZHA 的 M3 表面是零阴影平面语言，6 个开关在 `withAppCustomization`
///   里分别映射到 Card/Dialog/Sheet/Menu 高度、AppBar 滚动高度、按钮高度、
///   FAB 高度；开关与滑块的阴影以 Token 暴露并在自定义页实时预览里体现）
class MazhaCustomizationTokens extends ThemeExtension<MazhaCustomizationTokens> {
  const MazhaCustomizationTokens({
    this.borderWidth = 0,
    this.iconShape = AppIconShape.squircle,
    this.shadowContainer = true,
    this.shadowAppBar = true,
    this.shadowButton = true,
    this.shadowFab = true,
    this.shadowSwitch = true,
    this.shadowSlider = true,
  });

  static const MazhaCustomizationTokens defaults = MazhaCustomizationTokens();

  final double borderWidth;
  final AppIconShape iconShape;
  final bool shadowContainer;
  final bool shadowAppBar;
  final bool shadowButton;
  final bool shadowFab;
  final bool shadowSwitch;
  final bool shadowSlider;

  static MazhaCustomizationTokens of(BuildContext context) =>
      Theme.of(context).extension<MazhaCustomizationTokens>() ?? defaults;

  @override
  MazhaCustomizationTokens copyWith({
    double? borderWidth,
    AppIconShape? iconShape,
    bool? shadowContainer,
    bool? shadowAppBar,
    bool? shadowButton,
    bool? shadowFab,
    bool? shadowSwitch,
    bool? shadowSlider,
  }) {
    return MazhaCustomizationTokens(
      borderWidth: borderWidth ?? this.borderWidth,
      iconShape: iconShape ?? this.iconShape,
      shadowContainer: shadowContainer ?? this.shadowContainer,
      shadowAppBar: shadowAppBar ?? this.shadowAppBar,
      shadowButton: shadowButton ?? this.shadowButton,
      shadowFab: shadowFab ?? this.shadowFab,
      shadowSwitch: shadowSwitch ?? this.shadowSwitch,
      shadowSlider: shadowSlider ?? this.shadowSlider,
    );
  }

  @override
  MazhaCustomizationTokens lerp(
    covariant ThemeExtension<MazhaCustomizationTokens>? other,
    double t,
  ) {
    if (other is! MazhaCustomizationTokens) {
      return this;
    }
    return MazhaCustomizationTokens(
      borderWidth: borderWidth + (other.borderWidth - borderWidth) * t,
      iconShape: t < 0.5 ? iconShape : other.iconShape,
      shadowContainer: t < 0.5 ? shadowContainer : other.shadowContainer,
      shadowAppBar: t < 0.5 ? shadowAppBar : other.shadowAppBar,
      shadowButton: t < 0.5 ? shadowButton : other.shadowButton,
      shadowFab: t < 0.5 ? shadowFab : other.shadowFab,
      shadowSwitch: t < 0.5 ? shadowSwitch : other.shadowSwitch,
      shadowSlider: t < 0.5 ? shadowSlider : other.shadowSlider,
    );
  }
}

/// 图标/入口容器形状（由 [MazhaCustomizationTokens.iconShape] 决定）。
ShapeBorder iconContainerShapeOf(
  BuildContext context, {
  double radius = 14,
}) {
  final AppIconShape shape = MazhaCustomizationTokens.of(context).iconShape;
  return iconContainerShape(shape, radius: radius);
}

ShapeBorder iconContainerShape(AppIconShape shape, {double radius = 14}) {
  return switch (shape) {
    AppIconShape.squircle => RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(radius),
    ),
    AppIconShape.rounded => RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    ),
    AppIconShape.cut => BeveledRectangleBorder(
      borderRadius: BorderRadius.circular(radius * 0.35),
    ),
    AppIconShape.circle => const CircleBorder(),
    AppIconShape.pill => const StadiumBorder(),
  };
}

extension AppCustomizationThemeExt on ThemeData {
  /// 把自定义 Token 应用到 ThemeData：描边宽度 + 四类阴影开关，
  /// 并把 Token 写进 `extensions`（保持既有 [ElevatedColorScheme] 扩展）。
  ThemeData withAppCustomization(MazhaCustomizationTokens tokens) {
    final ColorScheme cs = colorScheme;
    final BorderSide side = tokens.borderWidth > 0
        ? BorderSide(
            color: cs.outlineVariant,
            width: tokens.borderWidth.clamp(0.0, 2.0),
          )
        : BorderSide.none;
    ShapeBorder outlined(ShapeBorder? shape, ShapeBorder fallback) {
      final ShapeBorder base = shape ?? fallback;
      return base is OutlinedBorder ? base.copyWith(side: side) : base;
    }

    final Map<Type, ThemeExtension> nextExtensions =
        Map<Type, ThemeExtension>.from(extensions)
          ..[MazhaCustomizationTokens] = tokens;

    return copyWith(
      cardTheme: cardTheme.copyWith(
        shape: outlined(cardTheme.shape, AppShape.md),
        elevation: tokens.shadowContainer ? 2 : 0,
      ),
      dialogTheme: dialogTheme.copyWith(
        shape: outlined(dialogTheme.shape, AppShape.all(AppCorner.alert)),
        elevation: tokens.shadowContainer ? 6 : 0,
      ),
      bottomSheetTheme: bottomSheetTheme.copyWith(
        shape: outlined(bottomSheetTheme.shape, AppShape.top(AppCorner.xxl)),
        modalElevation: tokens.shadowContainer ? 2 : 0,
      ),
      popupMenuTheme: popupMenuTheme.copyWith(
        shape: outlined(popupMenuTheme.shape, AppShape.md),
        elevation: tokens.shadowContainer ? 4 : 0,
      ),
      appBarTheme: appBarTheme.copyWith(
        elevation: 0,
        scrolledUnderElevation: tokens.shadowAppBar ? 3 : 0,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: (filledButtonTheme.style ?? const ButtonStyle()).copyWith(
          elevation: WidgetStatePropertyAll<double>(
            tokens.shadowButton ? 2 : 0,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: (elevatedButtonTheme.style ?? const ButtonStyle()).copyWith(
          elevation: WidgetStatePropertyAll<double>(
            tokens.shadowButton ? 2 : 0,
          ),
        ),
      ),
      floatingActionButtonTheme: floatingActionButtonTheme.copyWith(
        elevation: tokens.shadowFab ? 6 : 0,
      ),
      extensions: nextExtensions.values.toList(growable: false),
    );
  }
}
