import 'package:material_ui/material_ui.dart' show Offset, Path;

/// MAZHA 品牌标识的唯一几何定义（R1.3）：欢迎屏动效与 Android 启动图标同源。
///
/// 画布以 [unit]（绘制区域最短边）为单位，原点为绘制中心：
/// - M 形主笔画：五点折线，线宽 `0.055 × unit`，圆头圆角；
/// - 四尖星芒：中心 `(0.27, -0.30) × unit`，半径 `0.085 × unit`，二次贝塞尔控制点
///   取 `0.18 × radius`。
///
/// Android 侧 `res/drawable/ic_launcher_brand.xml` 使用同一组归一化系数
/// （unit = 68dp，画布 108dp，中心 54,54），修改几何时两处必须同步。
abstract final class MazhaBrandMark {
  static const List<Offset> strokePoints = <Offset>[
    Offset(-0.30, 0.24),
    Offset(-0.18, -0.24),
    Offset(0.0, 0.05),
    Offset(0.18, -0.24),
    Offset(0.30, 0.24),
  ];

  static const double strokeWidth = 0.055;
  static const Offset sparkleOffset = Offset(0.27, -0.30);
  static const double sparkleSize = 0.085;
  static const double sparkleControl = 0.18;

  /// 生成的 M 形描线 Path（未描边，由调用方设置 stroke Paint）。
  static Path strokePath({required Offset center, required double unit}) {
    final Path path = Path();
    for (int i = 0; i < strokePoints.length; i++) {
      final Offset p = strokePoints[i];
      final double x = center.dx + p.dx * unit;
      final double y = center.dy + p.dy * unit;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    return path;
  }

  /// 生成的填充用四尖星 Path。[sizeScale] 供入场动画做尺寸缩放。
  static Path sparklePath({
    required Offset center,
    required double unit,
    double sizeScale = 1.0,
  }) {
    final Offset starCenter = Offset(
      center.dx + sparkleOffset.dx * unit,
      center.dy + sparkleOffset.dy * unit,
    );
    final double starSize = unit * sparkleSize * sizeScale;
    final double c = starSize * sparkleControl;
    return Path()
      ..moveTo(starCenter.dx, starCenter.dy - starSize)
      ..quadraticBezierTo(
        starCenter.dx + c,
        starCenter.dy - c,
        starCenter.dx + starSize,
        starCenter.dy,
      )
      ..quadraticBezierTo(
        starCenter.dx + c,
        starCenter.dy + c,
        starCenter.dx,
        starCenter.dy + starSize,
      )
      ..quadraticBezierTo(
        starCenter.dx - c,
        starCenter.dy + c,
        starCenter.dx - starSize,
        starCenter.dy,
      )
      ..quadraticBezierTo(
        starCenter.dx - c,
        starCenter.dy - c,
        starCenter.dx,
        starCenter.dy - starSize,
      )
      ..close();
  }
}
