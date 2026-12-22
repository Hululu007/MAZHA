import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/common/tilt_sensor.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring_profile.dart';

/// 状态卡内的液态流动背景（R1.3：双色基渐变 + 陀螺仪指向）。
///
/// 只负责「卡内」的视觉层：两种主题动态色（主色 + 协调第二色，由调用方传入，
/// 通常为 `[colorScheme.primary, colorScheme.secondary]`）构成双色基渐变，两层
/// 大尺度柔和液波沿流向漂移、融合，没有独立圆形光斑、没有循环跳帧。组件本身
/// 不持有任何固定配色，动态色 / Emoji 主色 / 配色方案 / 浅深 / AMOLED 随主题变化。
///
/// 约束：
/// * 无限循环：`AnimationController.repeat()`，不设结束时间；
/// * 陀螺仪/姿态：订阅 `tiltStream()`，低通滤波（每帧向目标插值）+ 死区
///   （[tiltDeadZone]）+ 最大偏移限制（[tiltLimits]），传感器失败或无数据时
///   退化为平滑的自主流动；
/// * Reduce Motion：停表并画静态构图（[ExpressiveSpringProfile.reduceMotionOf]）；
/// * 页面不可见：TickerMode 关闭、被新路由覆盖（ModalRoute.secondaryAnimation
///   > 0）或 App 进后台时停表，回来时从当前相位平滑恢复；
/// * 性能降级：连续 [sampleFrames] 帧平均光栅耗时超过 [degradeThresholdMs] 时
///   停表并改为静态构图（省电且不丢主题色）；
/// * AMOLED：保留纯黑基底，液层强度压到 [amoledStrength]，不铺满彩；
/// * 不创建 Timer，不使用图片资源，不拦截指针（[IgnorePointer]）。
class LiquidCardFlow extends StatefulWidget {
  const LiquidCardFlow({
    super.key,
    required this.colors,
    required this.base,
    this.sheen,
    this.dark = true,
    this.amoled = false,
    this.intensity = 1.0,
    this.tiltSource,
  });

  /// 两色主题基色：`[主色, 协调第二色]`（多传时只用前两个）。
  final List<Color> colors;

  /// 卡片基色（由宿主用主题色混合得到）。
  final Color base;

  /// 可选玻璃高光色（宿主随主题取 onSurface / onInverseSurface）。
  final Color? sheen;

  final bool dark;

  /// 纯黑档位：基色是否就是纯黑。
  final bool amoled;

  final double intensity;

  /// 可选倾斜流来源（测试/演示注入用）：缺省走原生 [tiltStream]。
  final Stream<({double dx, double dy})> Function()? tiltSource;

  /// 连续采样帧数。
  static const int sampleFrames = 60;

  /// 平均光栅耗时阈值（毫秒），超过则降级为静态少量图层。
  static const double degradeThresholdMs = 20.0;

  /// 倾斜死区：小于该幅度的姿态变化不驱动流向。
  static const double tiltDeadZone = 0.035;

  /// 倾斜最大偏移（归一化），防止极端姿态把流向推出卡片。
  static const double tiltMax = 1.0;

  /// AMOLED 下的液层强度倍率。
  static const double amoledStrength = 0.42;

  @override
  State<LiquidCardFlow> createState() => _LiquidCardFlowState();
}

class _LiquidCardFlowState extends State<LiquidCardFlow>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _flow;
  final ValueNotifier<Offset> _tilt = ValueNotifier<Offset>(Offset.zero);
  late final Listenable _repaint = Listenable.merge(<Listenable>[_flow, _tilt]);
  StreamSubscription<({double dx, double dy})>? _tiltSub;
  Offset _tiltTarget = Offset.zero;
  ModalRoute<Object?>? _route;
  bool _reduceMotion = false;
  bool _tickerEnabled = true;
  bool _resumed = true;
  bool _covered = false;
  bool _degraded = false;
  bool _tiltListening = false;
  int _sampleCount = 0;
  int _sampleMicros = 0;

  @override
  void initState() {
    super.initState();
    _flow = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 16),
    )..addListener(_smoothTilt);
    WidgetsBinding.instance.addObserver(this);
    SchedulerBinding.instance.addTimingsCallback(_onFrameTimings);
  }

  /// 每帧把倾斜值向目标低通插值（不直接使用传感器原始值，避免高频抖动）。
  void _smoothTilt() {
    final Offset current = _tilt.value;
    final Offset next = Offset(
      current.dx + (_tiltTarget.dx - current.dx) * 0.055,
      current.dy + (_tiltTarget.dy - current.dy) * 0.055,
    );
    if ((next - current).distanceSquared > 1e-7) {
      _tilt.value = next;
    }
  }

  void _onTilt(({double dx, double dy}) event) {
    double dx = event.dx;
    double dy = event.dy;
    if (dx.abs() < LiquidCardFlow.tiltDeadZone) dx = 0;
    if (dy.abs() < LiquidCardFlow.tiltDeadZone) dy = 0;
    dx = dx.clamp(-LiquidCardFlow.tiltMax, LiquidCardFlow.tiltMax);
    dy = dy.clamp(-LiquidCardFlow.tiltMax, LiquidCardFlow.tiltMax);
    _tiltTarget = Offset(dx, dy);
  }

  bool get _animate =>
      !_reduceMotion && _tickerEnabled && _resumed && !_covered && !_degraded;

  void _syncSensor() {
    if (_animate && !_tiltListening) {
      _tiltListening = true;
      try {
        _tiltSub = (widget.tiltSource ?? tiltStream)().listen(
          _onTilt,
          onError: (Object _) {},
          cancelOnError: false,
        );
      } catch (_) {
        _tiltListening = false;
      }
    } else if (!_animate && _tiltListening) {
      _tiltSub?.cancel();
      _tiltSub = null;
      _tiltListening = false;
    }
  }

  void _sync() {
    if (_animate) {
      if (!_flow.isAnimating) {
        _flow.repeat();
      }
      _sampleCount = 0;
      _sampleMicros = 0;
    } else if (_flow.isAnimating) {
      _flow.stop();
    }
    _syncSensor();
  }

  void _onCover() {
    final double value = _route?.secondaryAnimation?.value ?? 0;
    final bool covered = value > 0.02;
    if (covered != _covered) {
      _covered = covered;
      _sync();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = ExpressiveSpringProfile.reduceMotionOf(context);
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    final ModalRoute<Object?>? route = ModalRoute.of(context);
    if (!identical(route, _route)) {
      _route?.secondaryAnimation?.removeListener(_onCover);
      _route = route;
      _route?.secondaryAnimation?.addListener(_onCover);
    }
    _covered = (_route?.secondaryAnimation?.value ?? 0) > 0.02;
    _sync();
  }

  @override
  void didUpdateWidget(covariant LiquidCardFlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tiltSource != widget.tiltSource) {
      _tiltSub?.cancel();
      _tiltSub = null;
      _tiltListening = false;
      _sync();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _sync();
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
    _route?.secondaryAnimation?.removeListener(_onCover);
    _tiltSub?.cancel();
    _tilt.dispose();
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool still = _reduceMotion || _degraded;
    return RepaintBoundary(
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: AnimatedBuilder(
            animation: _repaint,
            builder: (BuildContext context, Widget? child) {
              return CustomPaint(
                painter: _LiquidCardFlowPainter(
                  t: still ? 0.0 : _flow.value,
                  tilt: _tilt.value,
                  colors: widget.colors,
                  base: widget.base,
                  sheen: widget.sheen,
                  dark: widget.dark,
                  amoled: widget.amoled,
                  still: still,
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
    required this.tilt,
    required this.colors,
    required this.base,
    required this.sheen,
    required this.dark,
    required this.amoled,
    required this.still,
    required this.intensity,
  });

  final double t;
  final Offset tilt;
  final List<Color> colors;
  final Color base;
  final Color? sheen;
  final bool dark;
  final bool amoled;
  final bool still;
  final double intensity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || colors.isEmpty) return;
    final Rect rect = Offset.zero & size;
    final Color first = colors[0];
    final Color second = colors.length > 1 ? colors[1] : colors[0];
    final Offset eff = still ? Offset.zero : tilt;
    final double strength = intensity * (amoled ? LiquidCardFlow.amoledStrength : 1.0);
    final double warp = t * 2 * math.pi;

    // 1. 双色基渐变：两种主题色在 theme base 上沿「流向角」铺开，
    //    流向角随左右倾斜与时间缓慢旋转，形成方向性。
    final double angle =
        eff.dx * 1.05 + (still ? 0.0 : math.sin(warp) * 0.20) + 0.62;
    final Offset dir =
        Offset(math.cos(angle), math.sin(angle)) * (size.shortestSide * 0.95);
    final Offset center = rect.center +
        Offset(eff.dx * size.width * 0.05, eff.dy * size.height * 0.05);
    final Paint bg = Paint()
      ..shader = ui.Gradient.linear(
        center - dir,
        center + dir,
        <Color>[
          Color.alphaBlend(first.withValues(alpha: 0.20 * strength), base),
          base,
          Color.alphaBlend(second.withValues(alpha: 0.18 * strength), base),
        ],
        <double>[0.0, 0.50, 1.0],
      );
    canvas.drawRect(rect, bg);

    // 2. 两层大尺度液波（上波用主色、下波用第二色）：柔和变形 + 连续漂移，
    //    波形横跨整张卡，边界被渐变柔化，不存在独立圆形光斑。
    final double alphaBase = (dark ? 0.30 : 0.21) * strength;
    _paintWave(
      canvas,
      size,
      color: first,
      layerIndex: 0,
      phase: warp + eff.dx * 2.6,
      baseY: still ? 0.33 : 0.33 + 0.05 * math.sin(warp + 0.9),
      amp: 0.20 * (1 + eff.dy * 0.22),
      slope: eff.dy * 0.42 - eff.dx * 0.12,
      alpha: alphaBase,
      fromTop: false,
    );
    _paintWave(
      canvas,
      size,
      color: second,
      layerIndex: 1,
      phase: warp * 1.0 + 2.3 + eff.dx * 2.0,
      baseY: still ? 0.72 : 0.72 + 0.05 * math.sin(warp + 2.4),
      amp: 0.17 * (1 + eff.dy * 0.18),
      slope: -eff.dy * 0.32 + eff.dx * 0.10,
      alpha: alphaBase * 0.86,
      fromTop: true,
    );

    // 3. 极淡玻璃高光：随流向缓慢摆动，给出液面深度（静态时也不画大色块）。
    final Color sheenColor = sheen ?? first;
    final double shift = still ? 0.0 : math.sin(warp + 0.6) * 0.12;
    final Paint sheenPaint = Paint()
      ..shader = ui.Gradient.linear(
        Offset(size.width * (-0.2 + shift), 0),
        Offset(size.width * (0.55 + shift), size.height),
        <Color>[
          sheenColor.withValues(alpha: 0),
          sheenColor.withValues(alpha: (dark ? 0.05 : 0.075) * intensity),
          sheenColor.withValues(alpha: 0),
        ],
        <double>[0.28, 0.5, 0.72],
      );
    canvas.drawRect(rect, sheenPaint);
  }

  void _paintWave(
    Canvas canvas,
    Size size, {
    required Color color,
    required int layerIndex,
    required double phase,
    required double baseY,
    required double amp,
    required double slope,
    required double alpha,
    required bool fromTop,
  }) {
    const int steps = 28;
    const double freq = 1.15;
    final Path path = Path();
    if (fromTop) {
      path.moveTo(0, 0);
      path.lineTo(0, (baseY + amp * math.sin(phase + layerIndex * 0.7)) * size.height);
      for (int i = 1; i <= steps; i++) {
        final double u = i / steps;
        final double y = baseY +
            amp * math.sin(2 * math.pi * freq * u + phase + layerIndex * 0.7) +
            slope * (u - 0.5);
        path.lineTo(u * size.width, y * size.height);
      }
      path.lineTo(size.width, 0);
      path.close();
    } else {
      path.moveTo(0, size.height);
      path.lineTo(0, (baseY + amp * math.sin(phase + layerIndex * 0.7)) * size.height);
      for (int i = 1; i <= steps; i++) {
        final double u = i / steps;
        final double y = baseY +
            amp * math.sin(2 * math.pi * freq * u + phase + layerIndex * 0.7) +
            slope * (u - 0.5);
        path.lineTo(u * size.width, y * size.height);
      }
      path.lineTo(size.width, size.height);
      path.close();
    }
    final Paint paint = Paint();
    if (fromTop) {
      paint.shader = ui.Gradient.linear(
        Offset.zero,
        Offset(0, (baseY + amp) * size.height),
        <Color>[
          color.withValues(alpha: alpha * 0.18),
          color.withValues(alpha: alpha * 0.55),
          color.withValues(alpha: alpha),
        ],
        <double>[0.0, 0.55, 1.0],
      );
    } else {
      paint.shader = ui.Gradient.linear(
        Offset(0, (baseY - amp) * size.height),
        Offset(0, size.height),
        <Color>[
          color.withValues(alpha: alpha),
          color.withValues(alpha: alpha * 0.55),
          color.withValues(alpha: alpha * 0.10),
        ],
        <double>[0.0, 0.55, 1.0],
      );
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _LiquidCardFlowPainter old) {
    return old.t != t ||
        old.tilt != tilt ||
        old.base != base ||
        old.sheen != sheen ||
        old.dark != dark ||
        old.amoled != amoled ||
        old.still != still ||
        old.intensity != intensity ||
        old.colors.length != colors.length ||
        (colors.isNotEmpty && old.colors[0] != colors[0]) ||
        (colors.length > 1 && old.colors[1] != colors[1]);
  }
}
