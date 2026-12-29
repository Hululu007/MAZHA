import 'package:m3_catvod/ui/liquid_glass.dart';
import 'package:m3_catvod/ui/shape.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:material_ui/material_ui.dart';

/// 生产播放器 HUD 使用的单一玻璃材质。
///
/// 由 P14-H 验证过的 tinted 表面提升而来：开启全局液态玻璃时，玻璃只在
/// [LiquidGlass] 内增加 82% 的 `surfaceContainerHigh` 表面色，继续复用既有
/// 模糊、折射、描边与按压手势；关闭全局玻璃或 [forceFallback] 时退回完全不
/// 透明的 [SurfaceLevel.block]，不保留半透明模糊。
///
/// 只供播放器 HUD 的面板/胶囊使用；普通列表、卡片与页面按钮不因本组件被
/// 无差别玻璃化。
class MaterialGlass extends StatelessWidget {
  const MaterialGlass({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.radius = AppCorner.xl,
    this.borderRadius,
    this.pressed = false,
    this.forceFallback = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final BorderRadius? borderRadius;
  final bool pressed;
  final bool forceFallback;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final BorderRadius shape = borderRadius ?? AppRadius.all(radius);
    final Widget content = Padding(padding: padding, child: child);

    if (!LiquidGlassScope.of(context) || forceFallback) {
      return Material(
        color: SurfaceLevel.block.colorOf(scheme),
        borderRadius: shape,
        clipBehavior: Clip.antiAlias,
        child: content,
      );
    }

    return LiquidGlass(
      style: LiquidGlassStyle.tinted(scheme, scheme.surfaceContainerHigh),
      borderRadius: shape,
      pressed: pressed,
      child: content,
    );
  }
}
