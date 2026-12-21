import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring_profile.dart';
import 'package:m3_catvod/ui/surface.dart';

/// 整页「液态流动」背景（R1.1「我的」页 / 首次启动向导页共用）。
///
/// 参考 ImageToolbox「帮助与提示」的柔和多色流体：页面底色上叠一层
/// 主题色派生的斜向柔光底，再叠 5 团（降级时 3 团）缓慢漂移、相互交叠的
/// 径向光斑，边缘 alpha 连续衰减到 0，边界自然过渡。全部颜色来自
/// `ColorScheme`（primary / tertiary / secondary），因此动态取色、Emoji 主色、
/// Image Monet、普通配色方案与深浅色自动联动。
///
/// AMOLED：页面基色为纯黑时只画纯黑，不叠任何光斑，保持纯黑策略。
///
/// 性能与可达性：
/// * 系统/应用开启「减少动态效果」时停在当前帧，不驱动动画；
/// * 所在子树 `TickerMode` 关闭（tab 不可见 / Offstage）时停表；
/// * 应用进入后台时停表；
/// * 帧时序连续偏高（raster 平均耗时超过 [degradeThresholdMs]）时自动降级：
///   光斑层数 5 → 3，跳过高光底，减少绘制开销；
/// * 只用 `AnimationController`，不引入常驻 `Timer`，页面卸载即随 dispose 释放。
class LiquidBackdrop extends StatefulWidget {
  const LiquidBackdrop({super.key, this.colors, this.intensity = 1.0});

  /// 覆盖光斑颜色；默认 [ColorScheme.primary]、[ColorScheme.tertiary]、
  /// [ColorScheme.secondary]。
  final List<Color>? colors;

  /// 光斑强度系数（1.0 为标准）。
  final double intensity;

  /// 帧时序降级阈值：动画期间 raster 平均耗时高于该值即降级。
  static const double degradeThresholdMs = 20;

  @override
  State<LiquidBackdrop> createState() => _LiquidBackdropState();
}

class _LiquidBackdropState extends State<LiquidBackdrop>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _flow = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 30),
  );

  bool _reduceMotion = true;
  bool _tickerEnabled = true;
  bool _resumed = true;

  /// 性能降级开关：只降一次，不来回抖动。
  bool _degraded = false;
  int _timingFrames = 0;
  int _timingTotalMicros = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SchedulerBinding.instance.addTimingsCallback(_onFrameTimings);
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

  /// 只有动画在跑且页面可见时才采样，避免把别处的掉帧算到本组件头上。
  void _onFrameTimings(List<FrameTiming> timings) {
    if (_degraded || !_flow.isAnimating || !mounted) return;
    for (final FrameTiming timing in timings) {
      _timingFrames += 1;
      _timingTotalMicros += timing.rasterDuration.inMicroseconds;
    }
    if (_timingFrames < 60) return;
    final double avgMs =
        _timingTotalMicros /
        _timingFrames /
        Duration.microsecondsPerMillisecond;
    _timingFrames = 0;
    _timingTotalMicros = 0;
    if (avgMs > LiquidBackdrop.degradeThresholdMs) {
      setState(() => _degraded = true);
    }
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
    SchedulerBinding.instance.removeTimingsCallback(_onFrameTimings);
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
    final bool dark = scheme.brightness == Brightness.dark;
    final bool amoled = dark && base.toARGB32() == 0xFF000000;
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
                  dark: dark,
                  amoled: amoled,
                  degraded: _degraded,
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
    required this.amoled,
    required this.degraded,
    required this.intensity,
  });

  final double t;
  final List<Color> colors;
  final Color base;
  final bool dark;
  final bool amoled;
  final bool degraded;
  final double intensity;

  /// 5 个光斑的基准锚点（相对画布宽高）。
  static const List<Offset> _anchors = <Offset>[
    Offset(0.12, 0.08),
    Offset(0.88, 0.16),
    Offset(0.50, 0.46),
    Offset(0.08, 0.86),
    Offset(0.92, 0.78),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = base);

    final double w = size.width;
    final double h = size.height;
    if (w <= 0 || h <= 0 || amoled) {
      // AMOLED：保持纯黑，不叠任何光斑与高光。
      return;
    }
    final int colorCount = colors.length;
    if (colorCount == 0) return;

    final double baseAlpha = (dark ? 0.32 : 0.24) * intensity;

    // 柔光底：主题三色低比例混入底色，形成斜向渐变层次（降级时跳过）。
    if (!degraded) {
      final List<Color> sheen = <Color>[
        base,
        Color.lerp(base, colors[0], dark ? 0.06 : 0.05)!,
        Color.lerp(base, colors[colorCount > 1 ? 1 : 0], dark ? 0.05 : 0.04)!,
      ];
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: sheen,
          ).createShader(rect),
      );
    }

    // 多层柔和光斑：相邻光斑大面积交叠，未激活边界 alpha 连续衰减为 0。
    final int count = degraded ? 3 : _anchors.length;
    final double maxRadius = math.max(math.min(w, h) * 0.72, 240);
    for (int i = 0; i < count; i++) {
      final Offset anchor = degraded
          ? _anchors[i == 0 ? 0 : (i == 1 ? 1 : 2)]
          : _anchors[i];
      final double phase =
          t * 2 * math.pi + (i + 1) * (2 * math.pi / (count + 1));
      final double driftX =
          0.14 * math.cos(phase * 0.9 + i * 0.9) + 0.05 * math.sin(phase * 0.4);
      final double driftY =
          0.12 * math.sin(phase * 0.8 + i * 1.4) + 0.04 * math.cos(phase * 0.5);
      final double cx = w * (anchor.dx + driftX);
      final double cy = h * (anchor.dy + driftY);
      final double pulse = 0.88 + 0.12 * math.sin(phase * 1.2 + i * 0.7);
      final double r = maxRadius * pulse;
      final Color color = colors[i % colorCount];
      final double alpha =
          baseAlpha * (0.86 + 0.14 * math.cos(phase * 0.6 + i));
      final Paint paint = Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            color.withValues(alpha: alpha),
            color.withValues(alpha: alpha * 0.62),
            color.withValues(alpha: alpha * 0.24),
            color.withValues(alpha: 0),
          ],
          stops: const <double>[0.0, 0.42, 0.72, 1.0],
        ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: r));
      canvas.drawCircle(Offset(cx, cy), r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _LiquidBackdropPainter oldDelegate) {
    return oldDelegate.t != t ||
        oldDelegate.base != base ||
        oldDelegate.dark != dark ||
        oldDelegate.amoled != amoled ||
        oldDelegate.degraded != degraded ||
        oldDelegate.intensity != intensity ||
        oldDelegate.colors != colors;
  }
}
