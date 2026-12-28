import 'package:m3_catvod/ui/liquid_glass.dart';
import 'package:m3_catvod/ui/shape.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:material_ui/material_ui.dart';

/// P14-H 原型评审档位。它不是新的应用设置，也不写入磁盘；由原型入口映射到
/// 既有 [LiquidGlassScope]，让正式播放器的采用边界保持清晰。
enum MaterialGlassTier {
  standard('标准'),
  ultra('高质量'),
  solid('实色回退');

  const MaterialGlassTier(this.label);

  final String label;
}

/// 播放器玻璃面板：单一材质来源，面板级使用，不在每个按钮上重复叠玻璃。
///
/// 玻璃开启时复用 [LiquidGlassStyle.tinted] 的 82% 深色表面色：既有模糊与
/// 描边材质仍由 [LiquidGlass] 提供，同时在亮场视频/截图上保持可读对比度。
/// 关闭全局玻璃或调用方要求回退时，改用不透明的 [SurfaceLevel.block] 和
/// 主题 onSurface，绝不保留半透明模糊。
class MaterialGlass extends StatelessWidget {
  const MaterialGlass({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.radius = AppCorner.xl,
    this.forceFallback = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool forceFallback;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final BorderRadius borderRadius = AppRadius.all(radius);
    final Widget content = Padding(padding: padding, child: child);

    if (!LiquidGlassScope.of(context) || forceFallback) {
      return Material(
        color: SurfaceLevel.block.colorOf(scheme),
        borderRadius: borderRadius,
        clipBehavior: Clip.antiAlias,
        child: content,
      );
    }

    return LiquidGlass(
      style: LiquidGlassStyle.tinted(scheme, scheme.surfaceContainerHigh),
      borderRadius: borderRadius,
      child: content,
    );
  }
}
