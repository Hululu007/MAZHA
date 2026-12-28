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

/// 标记「当前值 + picker」这一小块区域：吸附式菜单从它的末端（值控件）
/// 展开/缩回，而不是从整行或屏幕中心弹出。
///
/// 见 FlClash `lib/ui/list_item.dart` 的 `_OptionsValueButton` 作为
/// `PopupAnchor.targetBuilder`（值文本 + picker 图标），菜单附着在它之上。
class ChoiceMenuValueAnchor extends StatelessWidget {
  const ChoiceMenuValueAnchor({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// 在 [anchorContext] 子树里找第一个 [ChoiceMenuValueAnchor] 的渲染盒。
/// 找不到时返回 null（回退为整个 anchorContext 的盒子）。
RenderBox? _valueAnchorBox(BuildContext anchorContext) {
  RenderBox? found;
  void visit(Element element) {
    if (found != null) return;
    if (element.widget is ChoiceMenuValueAnchor) {
      final RenderObject? ro = element.renderObject;
      if (ro is RenderBox && ro.hasSize) found = ro;
      return;
    }
    element.visitChildren(visit);
  }

  anchorContext.visitChildElements(visit);
  return found;
}

/// 重新读取锚点当前在 overlay 坐标系里的位置。
///
/// 菜单路由在窗口旋转 / 分屏尺寸变化时不会被重建；若继续使用打开瞬间的
/// 固定矩形，菜单会停留在旧位置。锚点在变化后不可用时回退初始矩形。
Rect _currentAnchorRect({
  required RenderBox anchorBox,
  required RenderBox overlayBox,
  required Rect fallback,
}) {
  if (!anchorBox.attached || !overlayBox.attached || !anchorBox.hasSize) {
    return fallback;
  }
  final Offset topLeft = overlayBox.globalToLocal(
    anchorBox.localToGlobal(Offset.zero),
  );
  final Offset bottomRight = overlayBox.globalToLocal(
    anchorBox.localToGlobal(anchorBox.size.bottomRight(Offset.zero)),
  );
  final Rect current = Rect.fromPoints(topLeft, bottomRight);
  if (!current.isFinite || current.isEmpty) {
    return fallback;
  }
  return current;
}

/// 吸附式单选菜单（R1.3 移植 FlClash / prism_ui 的 platter → card morph）。
///
/// 交互（对照 `plugins/prism_ui/lib/popup.dart` 的 `AnchoredPopupRoute` +
/// `_RenderPopupMorph._openingOf`）：
/// * 菜单的"浮块"起始于触发值控件（锚点），用弹簧从锚点展开为菜单卡：
///   scale = lerp(0.41 * 锚点短边 / 卡宽, 1, 弹簧进度)、高度
///   lerp(卡宽, 卡高, 进度)、圆角从大圆角回落到 [AppCorner.xl]；
/// * 内容在浮块内随 scale 缩放并裁剪，视觉上像值控件"长成"了菜单；
/// * 关闭时按三次加速曲线缩回锚点，**先完全收回再返回结果**（调用方
///   等 `showChoiceMenu` 返回时才执行语言/主题切换，避免残影与跳闪）；
/// * 点击外部（PopuRoute barrier）、返回键、手势返回都走 route pop；
/// * Reduce Motion 下零时长、直接落到最终菜单。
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
      _valueAnchorBox(anchorContext) ??
      (anchorContext.mounted
          ? anchorContext.findRenderObject() as RenderBox?
          : null);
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
  final ColorScheme cs = Theme.of(context).colorScheme;
  final _ChoiceMenuRoute<T> route = _ChoiceMenuRoute<T>(
    anchorRect: anchorRect,
    anchorBox: anchorBox,
    overlayBox: overlayBox,
    options: options,
    selected: selected,
    title: title,
    reduceMotion: reduceMotion,
    barrierColor: cs.scrim.withValues(alpha: 0.07),
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  );
  final Future<T?> popped = navigator.push<T>(route);
  final T? result = await popped;
  // 等收回动画播完，调用方随后切换语言/主题，新界面不会叠着菜单残影。
  await route.completed;
  return result;
}

// ---------------------------------------------------------------- 弹簧数值

const double _openSeconds = 0.45;
const double _openOmega0 = 20.0; // sqrt(400)：FlClash spring stiffness=400
const double _openZeta = 0.754; // FlClash spring ratio
const double _cornersOmega0 = 18.0; // sqrt(324)
const double _cornersZeta = 0.75;
const double _cornersDelaySeconds = 0.07;
const double _cornersReachPerWidth = 0.48;
const double _platterInControl = 0.41;

/// 欠阻尼弹簧解析解：`t=0 → from`，`t→∞ → to`（无状态、无额外对象）。
double _dampedSpring(
  double seconds, {
  required double omega0,
  required double zeta,
  required double from,
  required double to,
}) {
  if (seconds <= 0) return from;
  final double wd = omega0 * math.sqrt(1 - zeta * zeta);
  final double env = math.exp(-zeta * omega0 * seconds);
  final double x =
      1 - env * (math.cos(wd * seconds) + (zeta * omega0 / wd) * math.sin(wd * seconds));
  return from + (to - from) * x;
}

/// 展开进度（0→1，带轻微过冲回弹）。
double _openProgress(double raw) {
  if (raw <= 0) return 0;
  if (raw >= 0.999) return 1;
  return _dampedSpring(
    raw * _openSeconds,
    omega0: _openOmega0,
    zeta: _openZeta,
    from: 0,
    to: 1,
  );
}

/// 关闭进度：先保持展开、再加速缩回（三次加速）。
double _closeProgress(double raw) {
  if (raw <= 0) return 0;
  if (raw >= 1) return 1;
  return 1 - math.pow(1 - raw, 3).toDouble();
}

// ---------------------------------------------------------------- 路由

class _ChoiceMenuRoute<T> extends PopupRoute<T> {
  _ChoiceMenuRoute({
    required this.anchorRect,
    required this.anchorBox,
    required this.overlayBox,
    required this.options,
    required this.selected,
    required this.title,
    required this.reduceMotion,
    required Color barrierColor,
    required String barrierLabel,
  }) : _barrierTint = barrierColor,
       _barrierText = barrierLabel;

  final Rect anchorRect;
  final RenderBox anchorBox;
  final RenderBox overlayBox;
  final List<ChoiceMenuOption<T>> options;
  final T? selected;
  final String? title;
  final bool reduceMotion;
  final Color _barrierTint;
  final String _barrierText;

  static const Duration openDuration = Duration(milliseconds: 450);
  static const Duration closeDuration = Duration(milliseconds: 320);

  @override
  Duration get transitionDuration => reduceMotion ? Duration.zero : openDuration;

  @override
  Duration get reverseTransitionDuration =>
      reduceMotion ? Duration.zero : closeDuration;

  @override
  bool get barrierDismissible => true;

  @override
  Color? get barrierColor => _barrierTint;

  @override
  String? get barrierLabel => _barrierText;

  @override
  bool get maintainState => true;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return _ChoiceMenuOverlay<T>(
      anchorRect: anchorRect,
      anchorBox: anchorBox,
      overlayBox: overlayBox,
      options: options,
      selected: selected,
      title: title,
      animation: animation,
      reduceMotion: reduceMotion,
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}

// ---------------------------------------------------------------- 几何

class _ChoiceMenuLayout {
  const _ChoiceMenuLayout({
    required this.width,
    required this.height,
    required this.cardRect,
  });

  final double width;
  final double height;
  final Rect cardRect;

  static const double _screenMargin = 16.0;
  static const double _gap = 6.0;
  static const double _itemHeight = 48.0;
  static const double _titleHeight = 34.0;
  static const double _cardVerticalPadding = 8.0;
  static const double _minWidth = 200.0;
  static const double _maxWidth = 280.0;

  static _ChoiceMenuLayout compute({
    required Size screen,
    required Rect anchor,
    required int itemCount,
    required bool hasTitle,
  }) {
    final double availableWidth = math.max(120.0, screen.width - _screenMargin * 2);
    final double width = math.min(
      availableWidth,
      math.max(anchor.width, _minWidth).clamp(math.min(_minWidth, availableWidth), _maxWidth),
    );
    final double estimated =
        itemCount * _itemHeight +
        (hasTitle ? _titleHeight : 0.0) +
        _cardVerticalPadding;
    final double maxHeight = math.max(
      120.0,
      (screen.height - _screenMargin * 2) * 0.62,
    );
    final double height = math.min(estimated, maxHeight);

    final double belowTop = anchor.bottom + _gap;
    final double aboveTop = anchor.top - _gap - height;
    final double minTop = _screenMargin;
    final double maxTop = math.max(
      minTop,
      screen.height - _screenMargin - height,
    );
    double top;
    if (belowTop <= maxTop) {
      top = belowTop;
    } else if (aboveTop >= minTop) {
      top = aboveTop;
    } else {
      top = belowTop;
    }
    top = top.clamp(minTop, maxTop);

    final double maxLeft = math.max(
      _screenMargin,
      screen.width - _screenMargin - width,
    );
    double left = anchor.right - width;
    left = left.clamp(_screenMargin, maxLeft);

    return _ChoiceMenuLayout(
      width: width,
      height: height,
      cardRect: Rect.fromLTWH(left, top, width, height),
    );
  }
}

class _MorphFrame {
  const _MorphFrame({
    required this.platterRect,
    required this.radius,
    required this.scale,
    required this.opacity,
  });

  final Rect platterRect;
  final double radius;
  final double scale;
  final double opacity;

  static _MorphFrame at({
    required double p,
    required double raw,
    required bool closing,
    required Rect anchor,
    required Rect card,
  }) {
    final double t = p;
    final double startScale = math.max(
      0.04,
      _platterInControl * anchor.shortestSide / math.max(1.0, card.width),
    );
    final double scale = startScale + (1.0 - startScale) * t;
    final double unscaledHeight = card.width + (card.height - card.width) * t;
    final double platterWidth = card.width * scale;
    final double platterHeight = unscaledHeight * scale;
    final Offset center = Offset(
      anchor.center.dx + (card.center.dx - anchor.center.dx) * t,
      anchor.center.dy + (card.center.dy - anchor.center.dy) * t,
    );
    final Rect platterRect = Rect.fromCenter(
      center: center,
      width: platterWidth,
      height: platterHeight,
    );
    double corners = 0.0;
    if (!closing) {
      final double sec = raw * _openSeconds - _cornersDelaySeconds;
      corners = sec <= 0
          ? 1.0
          : _dampedSpring(
              sec,
              omega0: _cornersOmega0,
              zeta: _cornersZeta,
              from: 1,
              to: 0,
            );
    }
    final double radius =
        math.max(
          0.0,
          math.min(
                unscaledHeight / 2,
                AppCorner.xl + card.width * _cornersReachPerWidth * corners,
              ) *
              scale,
        );
    final double opacity = ((t - 0.06) / 0.50).clamp(0.0, 1.0);
    return _MorphFrame(
      platterRect: platterRect,
      radius: radius,
      scale: scale,
      opacity: opacity,
    );
  }

  /// 把卡内局部坐标映射到「platter 中心 + (p - 卡中心) * scale」。
  Matrix4 contentMatrix(Rect card) {
    return Matrix4.translationValues(
      platterRect.center.dx,
      platterRect.center.dy,
      0,
    )
      ..scaleByDouble(scale, scale, scale, 1)
      ..translateByDouble(-card.width / 2, -card.height / 2, 0, 1);
  }
}

class _PlatterClipper extends CustomClipper<Path> {
  const _PlatterClipper(this.rect, this.radius);

  final Rect rect;
  final double radius;

  @override
  Path getClip(Size size) {
    return Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
  }

  @override
  bool shouldReclip(covariant _PlatterClipper oldClipper) {
    return oldClipper.rect != rect || oldClipper.radius != radius;
  }
}

// ---------------------------------------------------------------- 覆盖层

class _ChoiceMenuOverlay<T> extends StatelessWidget {
  const _ChoiceMenuOverlay({
    required this.anchorRect,
    required this.anchorBox,
    required this.overlayBox,
    required this.options,
    required this.selected,
    required this.title,
    required this.animation,
    required this.reduceMotion,
  });

  final Rect anchorRect;
  final RenderBox anchorBox;
  final RenderBox overlayBox;
  final List<ChoiceMenuOption<T>> options;
  final T? selected;
  final String? title;
  final Animation<double> animation;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final bool dark = cs.brightness == Brightness.dark;
    final Color cardColor = SurfaceLevel.card.colorOf(cs);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size screen = constraints.biggest;
        final Rect currentAnchor = _currentAnchorRect(
          anchorBox: anchorBox,
          overlayBox: overlayBox,
          fallback: anchorRect,
        );
        final _ChoiceMenuLayout layout = _ChoiceMenuLayout.compute(
          screen: screen,
          anchor: currentAnchor,
          itemCount: options.length,
          hasTitle: title != null,
        );
        final Rect card = layout.cardRect;
        return AnimatedBuilder(
          animation: animation,
          builder: (BuildContext context, Widget? _) {
            final double raw = reduceMotion
                ? 1.0
                : animation.value.clamp(0.0, 1.0);
            final bool closing =
                !reduceMotion && animation.status == AnimationStatus.reverse;
            final double p = closing ? _closeProgress(raw) : _openProgress(raw);
            final _MorphFrame frame = _MorphFrame.at(
              p: p,
              raw: raw,
              closing: closing,
              anchor: currentAnchor,
              card: card,
            );
            final bool interactive =
                reduceMotion || (!closing && raw >= 0.9);
            return Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Positioned.fromRect(
                  rect: frame.platterRect,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: cardColor,
                        borderRadius: BorderRadius.circular(frame.radius),
                        border: Border.all(
                          color: cs.outlineVariant.withValues(alpha: 0.55),
                          width: 0.6,
                        ),
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: cs.shadow.withValues(
                              alpha: dark ? 0.46 : 0.16,
                            ),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: ClipPath(
                    clipper: _PlatterClipper(
                      frame.platterRect,
                      frame.radius,
                    ),
                    child: OverflowBox(
                      alignment: Alignment.topLeft,
                      minWidth: card.width,
                      maxWidth: card.width,
                      minHeight: card.height,
                      maxHeight: card.height,
                      child: Transform(
                        transform: frame.contentMatrix(card),
                        alignment: Alignment.topLeft,
                        child: Opacity(
                          opacity: frame.opacity,
                          child: IgnorePointer(
                            ignoring: !interactive,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {},
                              child: _ChoiceMenuCardBody<T>(
                                key: const ValueKey<String>('choice-menu-card'),
                                cardColor: cardColor,
                                options: options,
                                selected: selected,
                                title: title,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _ChoiceMenuCardBody<T> extends StatelessWidget {
  const _ChoiceMenuCardBody({
    super.key,
    required this.cardColor,
    required this.options,
    required this.selected,
    required this.title,
  });

  final Color cardColor;
  final List<ChoiceMenuOption<T>> options;
  final T? selected;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Column(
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
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 4),
            children: <Widget>[
              for (final ChoiceMenuOption<T> option in options)
                _ChoiceMenuRow<T>(
                  option: option,
                  selected: option.value == selected,
                  cardColor: cardColor,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ChoiceMenuRow<T> extends StatelessWidget {
  const _ChoiceMenuRow({
    required this.option,
    required this.selected,
    required this.cardColor,
  });

  final ChoiceMenuOption<T> option;
  final bool selected;
  final Color cardColor;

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
        onTap: () => Navigator.of(context).pop(option.value),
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
/// 右侧「值 + picker」包在 [ChoiceMenuValueAnchor] 里，菜单从这个值控件的
/// 末端吸附展开。整行点击打开菜单；按下有即时底层色反馈。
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
                  ChoiceMenuValueAnchor(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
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
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
