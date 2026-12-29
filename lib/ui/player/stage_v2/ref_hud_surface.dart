import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/ui/liquid_glass.dart';
import 'package:m3_catvod/ui/material_glass.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_hud_tokens.dart';

/// 播放器 HUD 的所有可见表面都走这里，**材质由全局设置决定**（任务书 §10）。
///
/// - 设置 → 外观 → 液态玻璃 = 无：`LiquidGlassScope.of` 为 false，本组件退回 M3 实色
///   容器（`surfaceContainerHigh` 回退），形状/尺寸/位置/热区一律不变；
/// - 标准 / 高质量：经生产 [MaterialGlass] 复用 `LiquidGlassStyle.tinted` 的单一
///   玻璃材质，具体档位由 `LiquidGlassScope.quality` 决定（宿主 `LiquidGlassHost`
///   消费），播放器**不新增**任何三档开关。
///
/// 因此播放器里不允许出现 `LiquidGlassMode` 之类的本地枚举，也不允许硬编码玻璃效果。
class PlayerHudSurface extends StatelessWidget {
  const PlayerHudSurface({
    super.key,
    required this.borderRadius,
    required this.child,
    this.pressed = false,
    this.pill = true,
  });

  final BorderRadius borderRadius;
  final Widget child;
  final bool pressed;

  /// 保留的形态语义标记（胶囊/面板）；生产玻璃材质统一由 [MaterialGlass]
  /// 提供，不再按此标志切换两套 tint，避免亮场对比度漂移。
  final bool pill;

  /// 全局液态玻璃是否开启（播放器各控件必须读同一个来源）。
  static bool glassOf(BuildContext context) => LiquidGlassScope.of(context);

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    // HUD 是自绘表层（不是 Scaffold 的直接子节点），InkWell 的水波纹需要一个
    // Material 宿主；放在这里保证「玻璃开/关」两条分支都有，且不影响形状裁剪。
    final Widget content = Material(
      type: MaterialType.transparency,
      child: child,
    );
    if (!glassOf(context)) {
      return DecoratedBox(
        decoration: ShapeDecoration(
          color: PlayerHudTokens.containerFill(scheme),
          shape: RoundedRectangleBorder(borderRadius: borderRadius),
        ),
        child: content,
      );
    }
    return MaterialGlass(
      borderRadius: borderRadius,
      pressed: pressed,
      child: content,
    );
  }
}
