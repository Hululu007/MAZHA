import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/ui/expressive/expressive_motion.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring_profile.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/shape.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:m3_catvod/ui/typography.dart';

/// 弹出菜单选项（FlClash 风格语言/外观选择菜单）。
class ChoiceMenuOption<T> {
  const ChoiceMenuOption({
    required this.value,
    required this.label,
    this.preview,
  });

  final T value;
  final String label;

  /// 可选的颜色预览（如配色方案 / 配色元组）。
  final int? preview;
}

/// 锚定式紧凑单选菜单（R1.2 迁移 FlClash / prism_ui 交互，见
/// FlClash `lib/ui/list_item.dart` 的 `ListItem.options` 与
/// `plugins/prism_ui/lib/popup.dart` 的 `PopupAnchor` + `PopupMenu`）。
///
/// 规则：
/// * 菜单贴近触发控件：右缘与锚点右缘对齐，优先在下方；下方空间不足且上方
///   更宽裕时翻到上方；左右/上下都钳在屏幕边距内（8dp）。
/// * 宽度取「锚点宽度」，钳在 [minWidth, maxWidth]（默认 168–280dp），保证
///   语言、配色方案、字体、背景渐变等所有菜单尺寸一致。
/// * 卡片圆角 = 菜单项圆角（[AppCorner.md] 16）+ 内缩 8 → [AppCorner.xl] 24；
///   还有细描边与柔和投影，表面色取当前主题 [SurfaceLevel.card]。
/// * 选中项：主色淡底 + 主色文字 + 勾选图标；未选中无勾选占位，整行 48dp 命中。
/// * 整行点击、点击立即返回并关闭菜单（`Navigator.pop(value)`）。
/// * 走自绘 [PopupRoute]，不再使用 Flutter 默认 `showMenu` 的 Material 弹出形。
Future<T?> showChoiceMenu<T>({
  required BuildContext context,
  required BuildContext anchorContext,
  required List<ChoiceMenuOption<T>> options,
  required T? selected,
  String? title,
}) async {
  final NavigatorState navigator = Navigator.of(context, rootNavigator: true);
  final OverlayState? overlay = navigator.overlay;
  final RenderBox? overlayBox =
      overlay?.context.findRenderObject() as RenderBox?;
  final RenderBox? anchorBox =
      anchorContext.mounted
          ? anchorContext.findRenderObject() as RenderBox?
          : null;
  if (overlayBox == null || anchorBox == null || !anchorBox.hasSize) {
    return null;
  }
  final Offset topLeft = anchorBox.localToGlobal(Offset.zero, ancestor: overlayBox);
  final Offset bottomRight = anchorBox.localToGlobal(
    anchorBox.size.bottomRight(Offset.zero),
    ancestor: overlayBox,
  );
  final Rect anchorRect = Rect.fromPoints(topLeft, bottomRight);
  final bool reduceMotion = ExpressiveSpringProfile.reduceMotionOf(context);
  return navigator.push<T>(
    _ChoiceMenuRoute<T>(
      anchorRect: anchorRect,
      options: options,
      selected: selected,
      title: title,
      reduceMotion: reduceMotion,
      barrierColor: Theme.of(context).colorScheme.scrim.withValues(alpha: 0.07),
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    ),
  );
}

class _ChoiceMenuRoute<T> extends PopupRoute<T> {
  _ChoiceMenuRoute({
    required this.anchorRect,
    required this.options,
    required this.selected,
    required this.title,
    required this.reduceMotion,
    required this.barrierColor,
    required this.barrierLabel,
  });

  final Rect anchorRect;
  final List<ChoiceMenuOption<T>> options;
  final T? selected;
  final String? title;
  final bool reduceMotion;
  @override
  final Color? barrierColor;
  @override
  final String barrierLabel;

  @override
  bool get barrierDismissible => true;

  @override
  Duration get transitionDuration =>
      reduceMotion ? Duration.zero : const Duration(milliseconds: 220);

  @override
  Duration get reverseTransitionDuration =>
      reduceMotion ? Duration.zero : const Duration(milliseconds: 150);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return _ChoiceMenuOverlay<T>(
      anchorRect: anchorRect,
      options: options,
      selected: selected,
      title: title,
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (reduceMotion) return child;
    final Animation<double> curved = CurvedAnimation(
      parent: animation,
      curve: AppMotionCurves.enter,
      reverseCurve: AppMotionCurves.exit,
    );
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        alignment: Alignment.centerRight,
        scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
        child: child,
      ),
    );
  }
}

class _ChoiceMenuOverlay<T> extends StatelessWidget {
  const _ChoiceMenuOverlay({
    required this.anchorRect,
    required this.options,
    required this.selected,
    required this.title,
  });

  final Rect anchorRect;
  final List<ChoiceMenuOption<T>> options;
  final T? selected;
  final String? title;

  static const double _screenMargin = 8.0;
  static const double _anchorGap = 4.0;
  static const double _itemHeight = 48.0;
  static const double _titleHeight = 34.0;
  static const double _cardVerticalPadding = 8.0;
  static const double _minWidth = 168.0;
  static const double _maxWidth = 280.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size size = constraints.biggest;
        final double screenW = size.width;
        final double screenH = size.height;
        final double availableWidth = math.max(120.0, screenW - _screenMargin * 2);
        final double width = math.min(
          availableWidth,
          anchorRect.width.clamp(_minWidth, _maxWidth),
        );
        final double estimatedHeight =
            options.length * _itemHeight +
            (title != null ? _titleHeight : 0) +
            _cardVerticalPadding;
        final double maxHeight = math.max(120.0, screenH * 0.62);
        final double menuHeight = math.min(estimatedHeight, maxHeight);

        double left = anchorRect.right - width;
        left = left.clamp(_screenMargin, math.max(_screenMargin, screenW - _screenMargin - width));

        final double spaceBelow = screenH - anchorRect.bottom - _screenMargin;
        final double spaceAbove = anchorRect.top - _screenMargin;
        double top;
        if (spaceBelow >= menuHeight || spaceBelow >= spaceAbove) {
          top = anchorRect.bottom + _anchorGap;
        } else {
          top = anchorRect.top - _anchorGap - menuHeight;
        }
        top = top.clamp(
          _screenMargin,
          math.max(_screenMargin, screenH - _screenMargin - menuHeight),
        );

        return Stack(
          children: <Widget>[
            Positioned(
              left: left,
              top: top,
              width: width,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: menuHeight),
                child: _ChoiceMenuCard<T>(
                  options: options,
                  selected: selected,
                  title: title,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ChoiceMenuCard<T> extends StatelessWidget {
  const _ChoiceMenuCard({
    required this.options,
    required this.selected,
    required this.title,
  });

  final List<ChoiceMenuOption<T>> options;
  final T? selected;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final bool dark = cs.brightness == Brightness.dark;
    final Color cardColor = SurfaceLevel.card.colorOf(cs);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: AppRadius.all(AppCorner.xl),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.55),
          width: 0.6,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: cs.shadow.withValues(alpha: dark ? 0.46 : 0.16),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: AppRadius.all(AppCorner.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (title != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
                child: Text(
                  title!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.caption1
                      .of(context, emphasized: true)
                      .copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                children: <Widget>[
                  for (final ChoiceMenuOption<T> option in options)
                    _ChoiceMenuRow<T>(
                      option: option,
                      selected: option.value == selected,
                      cardColor: cardColor,
                      onTap: () => Navigator.of(context).pop(option.value),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChoiceMenuRow<T> extends StatelessWidget {
  const _ChoiceMenuRow({
    required this.option,
    required this.selected,
    required this.cardColor,
    required this.onTap,
  });

  final ChoiceMenuOption<T> option;
  final bool selected;
  final Color cardColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final Color rowColor = selected
        ? Color.alphaBlend(cs.primary.withValues(alpha: 0.14), cardColor)
        : cardColor;
    final TextStyle labelStyle = AppTextStyle.subheadline
        .of(context, emphasized: selected)
        .copyWith(color: selected ? cs.primary : cs.onSurface);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      child: MotionPressable(
        onTap: onTap,
        restRadius: AppCorner.md,
        pressedRadius: AppCorner.sm,
        color: rowColor,
        overlayColor: cs.onSurface,
        semanticLabel: option.label,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: <Widget>[
                if (option.preview != null) ...<Widget>[
                  Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      color: Color(option.preview!),
                      shape: BoxShape.circle,
                      border: Border.all(color: cs.outlineVariant),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(
                    option.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: labelStyle,
                  ),
                ),
                const SizedBox(width: 8),
                if (selected)
                  GlyphIcon(AppGlyphs.check, size: 18, color: cs.primary)
                else
                  const SizedBox(width: 18, height: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 触发 [showChoiceMenu] 的设置行控件（FlClash 设置项 + 右侧值按钮形态）。
///
/// 一行：左图标 → 标题（+ 可选说明）→ 右侧当前值（带颜色点）→ picker 图标。
/// 整行点击打开菜单；按下有即时底层色反馈。
class ChoiceMenuTile<T> extends StatefulWidget {
  const ChoiceMenuTile({
    super.key,
    required this.label,
    required this.valueLabel,
    required this.onTap,
    this.caption,
    this.leadingIcon = AppGlyphs.palette,
    this.previewColor,
  });

  final String label;
  final String valueLabel;
  final VoidCallback onTap;
  final String? caption;
  final Glyph leadingIcon;
  final int? previewColor;

  @override
  State<ChoiceMenuTile<T>> createState() => _ChoiceMenuTileState<T>();
}

class _ChoiceMenuTileState<T> extends State<ChoiceMenuTile<T>> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final bool reduceMotion = ExpressiveSpringProfile.reduceMotionOf(context);
    return Semantics(
      button: true,
      label: widget.label,
      value: widget.valueLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: () {
          setState(() => _down = false);
          widget.onTap();
        },
        child: AnimatedContainer(
          duration: reduceMotion
              ? Duration.zero
              : ExpressiveTokens.durationInstant,
          decoration: BoxDecoration(
            color: cs.onSurface.withValues(
              alpha: _down ? ExpressiveTokens.statePress : 0,
            ),
            borderRadius: AppRadius.all(AppCorner.md),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(
                children: <Widget>[
                  GlyphIcon(
                    widget.leadingIcon,
                    size: 20,
                    color: cs.onSurfaceVariant,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          widget.label,
                          style: AppTextStyle.callout.of(context),
                        ),
                        if (widget.caption != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              widget.caption!,
                              style: AppTextStyle.caption1
                                  .of(context)
                                  .copyWith(color: cs.onSurfaceVariant),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (widget.previewColor != null) ...<Widget>[
                    Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: Color(widget.previewColor!),
                        shape: BoxShape.circle,
                        border: Border.all(color: cs.outlineVariant),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 160),
                    child: Text(
                      widget.valueLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: AppTextStyle.subheadline
                          .of(context)
                          .copyWith(color: cs.onSurfaceVariant),
                    ),
                  ),
                  const SizedBox(width: 2),
                  GlyphIcon(
                    AppGlyphs.picker,
                    size: 18,
                    color: cs.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
