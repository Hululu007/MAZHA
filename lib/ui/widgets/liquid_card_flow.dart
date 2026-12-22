import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring_profile.dart';

/// 状态卡内的液态流动背景（R1.2）。
///
/// 只负责「卡内」的视觉层：多层低对比主题色缓慢漂移、呼吸、融合，叠一条极淡
/// 的玻璃斜向流光。颜色全部来自调用方传入的主题色（primary / tertiary /
/// secondary），本组件不持有任何独立配色，因此动态色、Emoji 主色、普通配色方案、
/// 浅色 / 深色 / AMOLED 都随主题即时变化。
///
/// 约束：
/// * AMOLED：基色为纯黑时各层强度减半（仍保留微弱流动），避免破坏纯黑视觉；
/// * Reduce Motion：停表并画静态构图（[ExpressiveSpringProfile.reduceMotionOf]）；
/// * 生命周期 / TickerMode：离开前台或不可见时停表，回来再恢复；
/// * 性能降级：连续 60 帧平均光栅耗时超过 [degradeThresholdMs] 时降到 2 层静态；
/// * 不创建 Timer，不使用图片或着色器资源，不拦截指针（[IgnorePointer]）。
class LiquidCardFlow extends StatefulWidget {
  const LiquidCardFlow({
    super.key,
    required this.colors,
    required this.base,
    this.sheen,
    this.dark = true,
    this.amoled = false,
    this.intensity = 1.0,
  });

  /// 主题派生色（至少 1 个；一般传 [primary, tertiary, secondary]）。
  final List<Color> colors;

  /// 卡片基色（由宿主用主题色混合得到）。
  final Color base;

  /// 玻璃流光色（宿主随主题取 onSurface / onInverseSurface）。
  final Color? sheen;

  final bool dark;

  /// 纯黑档位：基色是否就是纯黑。
  final bool amoled;

  final double intensity;

  /// 连续采样帧数。
  static const int sampleFrames = 60;

  /// 平均光栅耗时阈值（毫秒），超过则降级为静态少量图层。
  static const double degradeThresholdMs = 20.0;

  @override
  State<LiquidCardFlow> createState() => _LiquidCardFlowState();
}

class _LiquidCardFlowState extends State<LiquidCardFlow>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _flow;
  bool _reduceMotion = false;
  bool _tickerEnabled = true;
  bool _resumed = true;
  bool _degraded = false;
  int _sampleCount = 0;
  int _sampleMicros = 0;

  @override
  void initState() {
    super.initState();
    _flow = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    );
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
    _resumed = state == AppLifecycleState.resumed;
    _sync();
  }

  void _sync() {
    final bool animate =
        !_reduceMotion && _tickerEnabled && _resumed && !_degraded;
    if (animate) {
      if (!_flow.isAnimating) _flow.repeat();
      _sampleCount = 0;
      _sampleMicros = 0;
    } else if (_flow.isAnimating) {
      _flow.stop();
    }
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    if (!mounted || !_flow.isAnimating || timings.isEmpty) return;
    for (final FrameTiming timing in timings) {
      _sampleMicros += timing.rasterDuration.inMicroseconds;
      _sampleCount += 1;
    }
    if (_sampleCount < LiquidCardFlow.sampleFrames) return;
    final double averageMs =
        _sampleMicros / _sampleCount / Duration.microsecondsPerMillisecond;
    _sampleCount = 0;
    _sampleMicros = 0;
    if (averageMs > LiquidCardFlow.degradeThresholdMs && !_degraded) {
      setState(() => _degraded = true);
      _sync();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SchedulerBinding.instance.removeTimingsCallback(_onFrameTimings);
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: AnimatedBuilder(
            animation: _flow,
            builder: (BuildContext context, Widget? child) {
              return CustomPaint(
                painter: _LiquidCardFlowPainter(
                  t: _flow.value,
                  colors: widget.colors,
                  base: widget.base,
                  sheen: widget.sheen,
                  dark: widget.dark,
                  amoled: widget.amoled,
                  degraded: _degraded || _reduceMotion,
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

class _LiquidCardFlowPainter extends CustomPainter {
  const _LiquidCardFlowPainter({
    required this.t,
    required this.colors,
    required this.base,
    required this.sheen,
    required this.dark,
    required this.amoled,
    required this.degraded,
    required this.intensity,
  });

  final double t;
  final List<Color> colors;
  final Color base;
  final Color? sheen;
  final bool dark;
  final bool amoled;
  final bool degraded;
  final double intensity;

  // 光斑锚点（相对卡片宽高的归一化坐标）；degrade 时只用前 2 个。
  static const List<Offset> _anchors = <Offset>[
    Offset(0.14, 0.18),
    Offset(0.86, 0.30),
    Offset(0.46, 0.88),
    Offset(0.96, 0.94),
    Offset(0.02, 0.78),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || colors.isEmpty) return;
    final Rect rect = Offset.zero & size;
    final Color primary = colors[0];
    final Color tertiary = colors[colors.length > 1 ? 1 : 0];
    final Color secondary = colors.length > 2 ? colors[2 % colors.length] : primary;
    // AMOLED 档：基色已是纯黑，光层强度收一半并少画几层，避免“泛彩”。
    final double strength = intensity * (amoled ? 0.5 : 1.0);
    final double lay = 1.0 - t * 2 * math.pi;

    // 1. 基色渐变：从主题色低比例混入到基色再到另一种主题色，很轻的层次。
    final Paint basePaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          Color.alphaBlend(primary.withValues(alpha: 0.16 * strength), base),
          base,
          Color.alphaBlend(tertiary.withValues(alpha: 0.12 * strength), base),
        ],
        stops: const <double>[0.0, 0.52, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, basePaint);

    // 2. 多个大面积低对比径向光层：缓慢沿各自相位漂移并呼吸，边缘渐隐到 0。
    final List<Color> palette = <Color>[primary, tertiary, secondary];
    final int count = degraded ? 2 : _anchors.length;
    final double minSide = math.min(size.width, size.height);
    final double baseRadius = math.max(minSide * 0.86, size.width * 0.42);
    final double baseAlpha = (dark ? 0.30 : 0.22) * strength;
    for (int i = 0; i < count; i++) {
      final Offset anchor = _anchors[i % _anchors.length];
      final double phase = lay * (1.0 + i * 0.07) + i * 1.37;
      final double driftX = 0.16 * math.cos(phase * 0.9 + i * 0.8);
      final double driftY = 0.12 * math.sin(phase * 0.75 + i * 1.3);
      final double breath = 0.86 + 0.14 * math.sin(phase * 1.15 + i * 0.6);
      final Offset center = Offset(
        (anchor.dx + driftX) * size.width,
        (anchor.dy + driftY) * size.height,
      );
      final double radius = baseRadius * breath;
      final Color color = palette[i % palette.length];
      final double alpha = baseAlpha * (0.82 + 0.18 * math.cos(phase * 0.5 + i));
      final Paint blob = Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            color.withValues(alpha: alpha),
            color.withValues(alpha: alpha * 0.55),
            color.withValues(alpha: alpha * 0.18),
            color.withValues(alpha: 0),
          ],
          stops: const <double>[0.0, 0.36, 0.68, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, blob);
    }

    // 3. 玻璃斜向流光：极低透明度的一条宽斜带缓慢横扫，给出“液面”深度。
    if (!degraded) {
      final Color source = sheen ?? colors.first;
      final double sweep = math.sin(t * 2 * math.pi * 0.5);
      final double shiftX = sweep * 0.10;
      final Paint sheenPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment(-1.4 + shiftX, -1.0),
          end: Alignment(-0.2 + shiftX, 1.0),
          colors: <Color>[
            source.withValues(alpha: 0),
            source.withValues(alpha: dark ? 0.045 : 0.075),
            source.withValues(alpha: 0),
          ],
          stops: const <double>[0.30, 0.52, 0.74],
        ).createShader(rect);
      canvas.drawRect(rect, sheenPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _LiquidCardFlowPainter old) {
    return old.t != t ||
        old.base != base ||
        old.sheen != sheen ||
        old.dark != dark ||
        old.amoled != amoled ||
        old.degraded != degraded ||
        old.intensity != intensity ||
        !listEquals(old.colors, colors);
  }
}
