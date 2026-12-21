import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring_profile.dart';
import 'package:m3_catvod/ui/surface.dart';

/// 整页「液态流动」背景（R1.1「我的」页 / 首次启动「开始使用」页共用）。
///
/// 只负责画：底色用页面表面色，再叠三团由主题主色 / 第三色 / 次色派生的
/// 柔和光斑，沿慢速轨迹漂移。全部颜色来自 `ColorScheme`，因此动态取色、
/// Emoji 主色、AMOLED 等皮肤自动生效。
///
/// 性能与可达性：
/// * 系统/应用开启「减少动态效果」时停在首帧，不驱动动画；
/// * 所在子树 `TickerMode` 关闭（tab 不可见 / Offstage）时停表；
/// * 应用进入后台时停表；
/// * 只用 `AnimationController`，不引入常驻 `Timer`，测试里不会留下
///   pending timer（页面卸载即随 dispose 释放）。
class LiquidBackdrop extends StatefulWidget {
  const LiquidBackdrop({super.key, this.colors, this.intensity = 1.0});

  /// 覆盖光斑颜色；默认 [ColorScheme.primary]、[ColorScheme.tertiary]、
  /// [ColorScheme.secondary]。
  final List<Color>? colors;

  /// 光斑强度系数（1.0 为标准）。首页顶部渐变区可略高，列表区可略低。
  final double intensity;

  @override
  State<LiquidBackdrop> createState() => _LiquidBackdropState();
}

class _LiquidBackdropState extends State<LiquidBackdrop>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _flow = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 26),
  );

  bool _reduceMotion = true;
  bool _tickerEnabled = true;
  bool _resumed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = ExpressiveSpringProfile.reduceMotionOf(context);
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bool resumed = state == AppLifecycleState.resumed;
    if (resumed == _resumed) {
      return;
    }
    _resumed = resumed;
    _sync();
  }

  void _sync() {
    final bool animate = !_reduceMotion && _tickerEnabled && _resumed;
    if (animate) {
      if (!_flow.isAnimating) {
        _flow.repeat();
      }
    } else if (_flow.isAnimating) {
      _flow.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final List<Color> colors =
        widget.colors ??
        <Color>[scheme.primary, scheme.tertiary, scheme.secondary];
    final Color base = SurfaceLevel.page.colorOf(scheme);
    return RepaintBoundary(
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: AnimatedBuilder(
            animation: _flow,
            builder: (BuildContext context, Widget? child) {
              return CustomPaint(
                painter: _LiquidBackdropPainter(
                  t: _flow.value,
                  colors: colors,
                  base: base,
                  dark: scheme.brightness == Brightness.dark,
                  intensity: widget.intensity,
                ),
                child: const SizedBox.expand(),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _LiquidBackdropPainter extends CustomPainter {
  _LiquidBackdropPainter({
    required this.t,
    required this.colors,
    required this.base,
    required this.dark,
    required this.intensity,
  });

  final double t;
  final List<Color> colors;
  final Color base;
  final bool dark;
  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = base);

    final double w = size.width;
    final double h = size.height;
    if (w <= 0 || h <= 0) {
      return;
    }
    final double radius = math.max(math.min(w, h) * 0.86, 280);
    final int count = colors.length;
    for (int i = 0; i < count; i++) {
      final double phase = t * 2 * math.pi + i * (2 * math.pi / count);
      final double driftX = 0.22 * math.cos(phase + i * 0.9);
      final double driftY = 0.16 * math.sin(phase * 0.8 + i * 1.4);
      final double cx;
      final double cy;
      if (i == 0) {
        cx = w * (0.18 + driftX * 0.5);
        cy = h * (0.10 + driftY * 0.4);
      } else if (i == 1) {
        cx = w * (0.82 + driftX * 0.5);
        cy = h * (0.20 + driftY * 0.5);
      } else {
        cx = w * (0.50 + driftX * 0.6);
        cy = h * (0.62 + driftY * 0.6);
      }
      final double pulse = 0.86 + 0.14 * math.sin(phase * 1.3 + i);
      final double r = radius * pulse;
      final Color color = colors[i];
      final double alpha = (dark ? 0.30 : 0.22) * intensity;
      final Paint paint = Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            color.withValues(alpha: alpha),
            color.withValues(alpha: alpha * 0.45),
            color.withValues(alpha: 0),
          ],
          stops: const <double>[0.0, 0.55, 1.0],
        ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: r));
      canvas.drawCircle(Offset(cx, cy), r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _LiquidBackdropPainter oldDelegate) {
    return oldDelegate.t != t ||
        oldDelegate.base != base ||
        oldDelegate.dark != dark ||
        oldDelegate.intensity != intensity ||
        oldDelegate.colors != colors;
  }
}
