import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:m3_catvod/ui/expressive/expressive_haptics.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring_profile.dart';
import 'package:m3_catvod/ui/material_glass.dart';
import 'package:material_ui/material_ui.dart';

/// Material Glass 的按压与形变参数，供玻璃组件与播放器 HUD 共用。
///
/// 数值来自 `_refs/MaterialGlass` 的 `PressShape.kt` 与
/// `docs/appearance.md`：按压时放大到 1.12×，并按控件高度把圆角收紧成同一套
/// 圆角矩形；travel 合并使用 `4t(1−t)` 钟形曲线。这里只描述几何和动效，
/// 不改变任何业务状态。
abstract final class MaterialGlassMotion {
  static const double pressScaleValue = 1.12;
  static const double pressReleaseThreshold = 0.75;
  static const double travelMergeRadius = 60;

  static const List<double> _cornerStops = <double>[32, 40, 56, 64, 96, 136];
  static const List<double> _cornerValues = <double>[8, 12, 16, 16, 20, 24];

  /// 按高度取按压后的统一圆角；小于等于 32 取 8、超过 136 取 24。
  static double pressCorner(double height) {
    if (!height.isFinite || height <= _cornerStops.first) {
      return _cornerValues.first;
    }
    for (int i = 1; i < _cornerStops.length; i++) {
      if (height <= _cornerStops[i]) {
        final double t =
            (height - _cornerStops[i - 1]) /
            (_cornerStops[i] - _cornerStops[i - 1]);
        return lerpDouble(_cornerValues[i - 1], _cornerValues[i], t)!;
      }
    }
    return _cornerValues.last;
  }

  /// 1 = 完全按下；对负值（回弹欠冲）按未按下处理，正值允许弹簧过冲。
  static double pressScale(double press) =>
      1 + (press <= 0 ? 0 : press) * (pressScaleValue - 1);

  /// 按压时邻居需要让出的长度。
  static double growth(double length) => length * (pressScaleValue - 1);

  /// 仅在 travel 期间出现的合并钟形。
  static double travelBell(double t) {
    final double c = t.clamp(0.0, 1.0).toDouble();
    return 4 * c * (1 - c);
  }

  static SpringDescription pressPhysics({required bool reduce}) => reduce
      ? ExpressiveSpringProfile.reducedPhysics(ExpressiveMotionTier.light)
      : ExpressiveSpringProfile.physics(ExpressiveMotionTier.light);

  static SpringDescription releasePhysics({required bool reduce}) => reduce
      ? ExpressiveSpringProfile.reducedPhysics(ExpressiveMotionTier.light)
      : ExpressiveSpringProfile.physics(ExpressiveMotionTier.standard);
}

typedef MaterialGlassPressBuilder = Widget Function(
  BuildContext context,
  double press,
  bool focused,
);

/// 带 Material Glass 按压形变的交互底座。
///
/// 保留真实 pointer 行程：手指移出/取消不会触发 tap；动画用
/// `AnimationController.unbounded` + `SpringSimulation`，中断后会带着当前
/// 速度反向，而不是重新从 0 开始。外层尺寸与热区不随缩放变化。
class MaterialGlassPress extends StatefulWidget {
  const MaterialGlassPress({
    super.key,
    required this.builder,
    this.onTap,
    this.onPressedChanged,
    this.semanticLabel,
    this.haptic,
    this.button = true,
    this.selected = false,
    this.enabled = true,
    this.semantics = true,
  });

  final MaterialGlassPressBuilder builder;
  final VoidCallback? onTap;
  final ValueChanged<bool>? onPressedChanged;
  final String? semanticLabel;
  final ExpressiveHapticLevel? haptic;
  final bool button;
  final bool selected;
  final bool enabled;
  final bool semantics;

  @override
  State<MaterialGlassPress> createState() => _MaterialGlassPressState();
}

class _MaterialGlassPressState extends State<MaterialGlassPress>
    with SingleTickerProviderStateMixin {
  late final AnimationController _press;
  bool _focused = false;
  bool _down = false;
  bool _releasePending = false;

  SpringDescription _physics({required bool pressed}) {
    final bool reduce = ExpressiveSpringProfile.reduceMotionOf(context);
    return pressed
        ? MaterialGlassMotion.pressPhysics(reduce: reduce)
        : MaterialGlassMotion.releasePhysics(reduce: reduce);
  }

  void _animateTo(double target, {required bool pressed}) {
    if (ExpressiveSpringProfile.reduceMotionOf(context)) {
      _press.stop();
      _press.value = target;
      return;
    }
    final SpringDescription physics = _physics(pressed: pressed);
    _press.animateWith(
      SpringSimulation(physics, _press.value, target, _press.velocity),
    );
  }

  void _downChanged(bool down) {
    if (_down == down) return;
    _down = down;
    widget.onPressedChanged?.call(down);
  }

  void _handlePressTick() {
    if (!_releasePending) return;
    if (_press.value > MaterialGlassMotion.pressReleaseThreshold) {
      _releasePending = false;
      _animateTo(0, pressed: false);
    }
  }

  void _pointerDown() {
    if (!widget.enabled) return;
    _releasePending = false;
    _downChanged(true);
    _animateTo(1, pressed: true);
  }

  void _pointerRelease() {
    if (!_down) return;
    _downChanged(false);
    // A quick tap still plays almost the whole press before springing back,
    // matching Material Glass' PressReleaseThreshold semantics.
    if (ExpressiveSpringProfile.reduceMotionOf(context) ||
        _press.value > MaterialGlassMotion.pressReleaseThreshold) {
      _releasePending = false;
      _animateTo(0, pressed: false);
      return;
    }
    _releasePending = true;
  }

  void _activate() {
    if (!widget.enabled) return;
    final ExpressiveHapticLevel? haptic = widget.haptic;
    if (haptic != null) {
      unawaited(ExpressiveHaptics.play(haptic));
    }
    widget.onTap?.call();
  }

  @override
  void initState() {
    super.initState();
    _press = AnimationController.unbounded(vsync: this)
      ..addListener(_handlePressTick);
  }

  @override
  void didUpdateWidget(covariant MaterialGlassPress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _down) {
      _downChanged(false);
      _releasePending = false;
      _animateTo(0, pressed: false);
    }
  }

  @override
  void dispose() {
    _press.removeListener(_handlePressTick);
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool enabled = widget.enabled && widget.onTap != null;
    final Widget gesture = FocusableActionDetector(
      enabled: enabled,
      onShowFocusHighlight: (bool focused) {
        if (_focused != focused) setState(() => _focused = focused);
      },
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (ActivateIntent intent) {
            _activate();
            return null;
          },
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _pointerDown() : null,
        onTapUp: enabled ? (_) => _pointerRelease() : null,
        onTapCancel: enabled ? _pointerRelease : null,
        onTap: enabled ? _activate : null,
        child: AnimatedBuilder(
          animation: _press,
          builder: (BuildContext context, Widget? _) =>
              widget.builder(context, _press.value, _focused),
        ),
      ),
    );

    if (!widget.semantics) return gesture;
    return Semantics(
      container: true,
      button: widget.button,
      enabled: widget.enabled,
      selected: widget.selected,
      label: widget.semanticLabel,
      onTap: enabled ? _activate : null,
      excludeSemantics:
          widget.semanticLabel != null && widget.semanticLabel!.isNotEmpty,
      child: gesture,
    );
  }
}

/// 单个带玻璃表面的按压按钮，供 IconButton / FAB 等小型固定控件使用。
///
/// [height] 是视觉高度，外层始终至少 48dp 热区；[width] 也使用视觉尺寸，
/// 这样缩放不会改变布局或命中框。
class MaterialGlassPressSurface extends StatelessWidget {
  const MaterialGlassPressSurface({
    super.key,
    required this.child,
    required this.height,
    this.width,
    this.borderRadius,
    this.padding = EdgeInsets.zero,
    this.onTap,
    this.semanticLabel,
    this.haptic,
    this.selected = false,
    this.selectedAlpha = 0.16,
    this.enabled = true,
    this.forceFallback = false,
  });

  final Widget child;
  final double height;
  final double? width;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final ExpressiveHapticLevel? haptic;
  final bool selected;
  final double selectedAlpha;
  final bool enabled;
  final bool forceFallback;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final BorderRadius baseRadius =
        borderRadius ?? BorderRadius.circular(height / 2);
    final BorderRadius pressedRadius = BorderRadius.circular(
      MaterialGlassMotion.pressCorner(height),
    );
    final double hitHeight = height < 48 ? 48 : height;
    final double hitWidth = (width ?? height) < 48 ? 48 : (width ?? height);
    final bool interactive = enabled && onTap != null;

    return Semantics(
      container: true,
      button: true,
      enabled: interactive,
      selected: selected,
      label: semanticLabel,
      onTap: interactive ? onTap : null,
      excludeSemantics: semanticLabel != null && semanticLabel!.isNotEmpty,
      child: SizedBox(
        width: hitWidth,
        height: hitHeight,
        child: Center(
          child: MaterialGlassPress(
            enabled: enabled,
            onTap: onTap,
            haptic: haptic ?? ExpressiveHapticLevel.selection,
            semantics: false,
            builder: (BuildContext context, double press, bool focused) {
              final double t = press.clamp(0.0, 1.0).toDouble();
              final BorderRadius shape = BorderRadius.lerp(
                baseRadius,
                pressedRadius,
                t,
              )!;
              final Widget content = SizedBox(
                width: width ?? height,
                height: height,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: selected
                        ? scheme.primary.withValues(alpha: selectedAlpha)
                        : const Color(0x00000000),
                    borderRadius: shape,
                  ),
                  child: Padding(
                    padding: padding,
                    child: Center(child: child),
                  ),
                ),
              );
              Widget visual = Transform.scale(
                scale: MaterialGlassMotion.pressScale(press),
                child: MaterialGlass(
                  borderRadius: shape,
                  pressed: press > 0.01,
                  forceFallback: forceFallback,
                  child: content,
                ),
              );
              if (focused) {
                visual = Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    visual,
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: shape,
                            border: Border.all(color: scheme.primary, width: 2),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              }
              return visual;
            },
          ),
        ),
      ),
    );
  }
}
