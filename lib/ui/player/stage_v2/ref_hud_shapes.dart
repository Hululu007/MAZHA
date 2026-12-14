import 'package:material_ui/material_ui.dart';

import 'package:m3_catvod/ui/expressive/expressive_shape.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring_profile.dart';

/// MAZHA Player Shape Family（P5-4-R1 §三.1）。
///
/// 形状语汇全部取自 MAZHA 自己的形状层（[ExpressiveShapes]），
/// 不复制 BunPod 的品牌资源，也不新增第三方依赖：
///
/// * **家族根形状 = cookie4Sided**：一个四边饼干的近方轮廓 —— 既不是死板圆角
///   矩形，也不是花哨的多瓣花，40–52dp 下轮廓稳定、有辨识度。主/辅/工具三档
///   **共用这一枚**，只有尺寸与表面透明度不同，因此不会再「四不像」。
/// * **按压 = clover4Leaf**：按下时向四叶收拢一格，释放回饼干；这是唯一一处
///   形状挤压，全 HUD 一致（BunPod `shape_values.dart` 用 clover↔cookie 插值
///   表达「静息 ↔ 激活」，这里沿用同一对形状）。
/// * **状态 = cookie7Sided**：只给「确实有状态」的控件 —— 主键暂停、锁定选中。
///   状态形状不是装饰，必须由真实业务状态驱动。
/// * **比例胶囊 = pill**：承载文字，是家族里唯一的长条成员（已登记）。
///
/// 所有 morph 都走 [ExpressiveShapes.morphBorder]，Reduced Motion 下过中点吸附，
/// 不做逐帧插值（形状仍然正确，只是不动）。
abstract final class PlayerHudShapes {
  /// 家族根形状：全部常驻控件的静止轮廓。
  static final ExpressivePolygon rest = ExpressiveShapes.cookie4Sided;

  /// 按压形状：按下收拢一格。
  static final ExpressivePolygon pressed = ExpressiveShapes.clover4Leaf;

  /// 有状态控件的激活形状（主键暂停、锁定选中）。
  static final ExpressivePolygon active = ExpressiveShapes.cookie7Sided;

  /// 画面比例胶囊（唯一长条成员）。
  static final ExpressivePolygon pill = ExpressiveShapes.pill;

  /// 主键静止形状：播放中 = 家族根形状，暂停 = 激活形状。
  static ExpressivePolygon primaryRest(bool playing) => playing ? rest : active;

  /// 主键按压形状：始终回落到 [pressed]，与层级无关。
  static ExpressivePolygon primaryPressed() => pressed;

  /// 生成某枚形状在 [size] 下的裁剪路径（进度拇指等需要直接画路径的地方用）。
  static Path pathOf(ExpressivePolygon shape, Size size) =>
      ExpressiveShapes.scaledPath(shape, size);
}

/// 给任意控件套上「家族形状 + 按压缩拢」的框。
///
/// * 只 `Listener` 观察指针，不参与手势竞争 —— 点击仍由内部的
///   `ExpressiveIconButton` / `ExpressivePressSurface` 处理，命中区不变；
/// * 弹簧档位固定 [ExpressiveMotionTier.light]（按压反馈要「立刻就动」），
///   全 HUD 同参数，调用处不再各自调曲线。
class PlayerHudShapeFrame extends StatefulWidget {
  const PlayerHudShapeFrame({
    super.key,
    required this.rest,
    required this.pressed,
    this.stateTo,
    this.stateT = 0,
    required this.child,
  });

  /// 静止形状。
  final ExpressivePolygon rest;

  /// 按下形状。
  final ExpressivePolygon pressed;

  /// 由**业务状态**驱动的目标形状（主键暂停、锁定选中）；为空表示无状态形变。
  final ExpressivePolygon? stateTo;

  /// 状态形变进度 0..1，由调用方用弹簧驱动（形状本身不猜状态）。
  final double stateT;

  final Widget child;

  @override
  State<PlayerHudShapeFrame> createState() => _PlayerHudShapeFrameState();
}

class _PlayerHudShapeFrameState extends State<PlayerHudShapeFrame> {
  bool _pressed = false;

  void _handleDown(PointerDownEvent event) {
    if (!_pressed) {
      setState(() => _pressed = true);
    }
  }

  void _handleUp(PointerEvent event) {
    if (_pressed) {
      setState(() => _pressed = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ShapeBorder restBorder = ExpressiveShapes.borderOf(widget.rest);
    return Listener(
      onPointerDown: _handleDown,
      onPointerUp: _handleUp,
      onPointerCancel: _handleUp,
      child: ExpressiveSpringValue(
        value: _pressed ? 1 : 0,
        tier: ExpressiveMotionTier.light,
        builder: (BuildContext context, double pressT) {
          ShapeBorder border = restBorder;
          final ExpressivePolygon? stateTo = widget.stateTo;
          if (stateTo != null) {
            border = ExpressiveShapes.lerp(
              border,
              ExpressiveShapes.borderOf(stateTo),
              widget.stateT,
            );
          }
          final double p = pressT.clamp(0.0, 1.0);
          if (p > 0) {
            border = ExpressiveShapes.lerp(
              border,
              ExpressiveShapes.borderOf(widget.pressed),
              p,
            );
          }
          return ClipPath(clipper: ExpressiveShapes.clipperOf(border), child: widget.child);
        },
      ),
    );
  }
}
