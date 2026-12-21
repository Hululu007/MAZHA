import 'package:material_ui/material_ui.dart';

/// 「我的」页订阅源概览卡使用的点阵进度指示器。
///
/// 一行等距细密圆点：`fraction` 之前的点为激活色（清晰），之后为降权色；
/// 进度末端是一根竖直胶囊形终点标记。全卡点距 / 点半径 / 标记尺寸 / 亮度
/// 统一，颜色由调用方从 `ColorScheme` 派生（动态色、Emoji 主色、Image Monet、
/// 配色方案、深浅色、AMOLED 全部自动适配）。
class DotMatrixProgress extends StatelessWidget {
  const DotMatrixProgress({
    super.key,
    required this.fraction,
    required this.activeColor,
    required this.inactiveColor,
    required this.markerColor,
    this.height = 10,
    this.semanticLabel,
  });

  /// 进度比例，0..1；非法值按 0 处理，超出范围钳到 [0,1]。
  final double fraction;
  final Color activeColor;
  final Color inactiveColor;
  final Color markerColor;
  final double height;

  /// 给读屏的进度说明；为空则整条指示器对语义树隐藏（数值由旁边文本读出）。
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final Widget bar = SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: DotMatrixPainter(
          fraction: fraction,
          activeColor: activeColor,
          inactiveColor: inactiveColor,
          markerColor: markerColor,
        ),
      ),
    );
    if (semanticLabel != null) {
      return Semantics(label: semanticLabel, child: bar);
    }
    return ExcludeSemantics(child: bar);
  }
}

/// 点阵绘制器（也供测试核对激活点数与终点位置）。
class DotMatrixPainter extends CustomPainter {
  const DotMatrixPainter({
    required this.fraction,
    required this.activeColor,
    required this.inactiveColor,
    required this.markerColor,
  });

  final double fraction;
  final Color activeColor;
  final Color inactiveColor;
  final Color markerColor;

  /// 点距（dp）。
  static const double pitch = 6.0;

  /// 单个点半径（dp）。
  static const double dotRadius = 1.4;

  /// 终点标记胶囊宽度（dp）。
  static const double markerWidth = 4.0;

  /// 给定可用宽度下能放下的点数（上限 200，避免异常超宽画布拖慢绘制）。
  static int countFor(double width) {
    if (!width.isFinite || width <= 0) return 0;
    return (width / pitch).floor().clamp(0, 200);
  }

  /// 终点标记所在下标：fraction=0 在最左，fraction=1 在最右。
  static int markerIndexFor(int count, double fraction) {
    if (count <= 1) return 0;
    final double f = fraction.isFinite ? fraction.clamp(0.0, 1.0) : 0.0;
    return (f * (count - 1)).round();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final int count = countFor(size.width);
    if (count <= 0 || size.height <= 0) return;
    final double usable = pitch * (count - 1) + dotRadius * 2;
    final double startX = (size.width - usable) / 2 + dotRadius;
    final double centerY = size.height / 2;
    final int marker = markerIndexFor(count, fraction);
    final Paint dot = Paint()..style = PaintingStyle.fill;
    final Paint markerPaint = Paint()
      ..color = markerColor
      ..style = PaintingStyle.fill;
    for (int i = 0; i < count; i++) {
      final double x = startX + i * pitch;
      if (i == marker) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(x, centerY),
              width: markerWidth,
              height: size.height,
            ),
            const Radius.circular(markerWidth / 2),
          ),
          markerPaint,
        );
        continue;
      }
      dot.color = i < marker ? activeColor : inactiveColor;
      canvas.drawCircle(Offset(x, centerY), dotRadius, dot);
    }
  }

  @override
  bool shouldRepaint(covariant DotMatrixPainter oldDelegate) {
    return oldDelegate.fraction != fraction ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.inactiveColor != inactiveColor ||
        oldDelegate.markerColor != markerColor;
  }
}
