import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:m3_catvod/ui/expressive/expressive_haptics.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring_profile.dart';

import 'ref_hud_tokens.dart';

/// P5-4-R3 §7：M3 Expressive **粗线性**播放进度指示器（可拖动，不是加载条）。
///
/// 与旧实现的差别：
/// - 轨道 6dp（拖动时 8dp），完全胶囊端点，不再是 3dp 细线；
/// - 已播放段用全局动态强调色（[PlayerPalette]），缓冲段独立中间色，
///   未播放段低对比轨道色，三段连续；
/// - 拖动手柄为圆形，只在拖动/按下时出现，松手回落；
/// - 波形只在拖动中出现（幅度 2dp、波长 26），静止帧恒为 0——不作为加载动画。
///
/// P5-4-R6（B 阶段）：
/// - **彻底取消已播放段渐变**：已播放 = 单一 `scheme.primary` 纯色；
///   缓冲 = 单一中间色；未播放 = 单一低对比纯色；
/// - 新增 Stops 渲染接口（`stops`，真实章节/时间点数据；当前片源没有真实
///   章节数据，播放器不传 → 空列表，不编造刻度）。
class RefProgressBar extends StatefulWidget {
  const RefProgressBar({
    super.key,
    required this.position,
    required this.duration,
    required this.onSeek,
    this.onDraggingChanged,
    this.onPreviewChanged,
    this.enabled = true,
    this.preview,
    this.buffered = Duration.zero,
    this.stops = const <Duration>[],
  });

  final Duration position;
  final Duration duration;
  final Duration buffered;

  /// 真实章节/关键时间点（映射到进度条位置的 Stops）。空 = 无真实数据。
  final List<Duration> stops;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<bool>? onDraggingChanged;
  final ValueChanged<Duration?>? onPreviewChanged;
  final bool enabled;
  final Duration? preview;

  @override
  State<RefProgressBar> createState() => _RefProgressBarState();
}

class _RefProgressBarState extends State<RefProgressBar>
    with SingleTickerProviderStateMixin {
  static const int _ticks = 20;

  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
  );

  bool _dragging = false;
  Duration? _localPreview;
  int? _lastTick;

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  Duration get _shown => widget.preview ?? _localPreview ?? widget.position;

  double _fractionOf(Duration d) {
    final int total = widget.duration.inMilliseconds;
    if (total <= 0) return 0;
    return (d.inMilliseconds / total).clamp(0.0, 1.0);
  }

  Duration _durationAt(double dx, double width) {
    final int total = widget.duration.inMilliseconds;
    if (width <= 0 || total <= 0) return Duration.zero;
    final double f = (dx / width).clamp(0.0, 1.0);
    return Duration(milliseconds: (total * f).round());
  }

  // 触觉唯一出口：一律经 ExpressiveHaptics.play（不直接调用便捷包装，
  // 否则节流与开关判断会被绕过）。
  void _emit(ExpressiveHapticLevel level) =>
      unawaited(ExpressiveHaptics.play(level));

  void _hapticFor(double f) {
    if (!widget.enabled) return;
    final int tick = (f * _ticks).round();
    if (tick != _lastTick) {
      _emit(
        tick == 0 || tick == _ticks
            ? ExpressiveHapticLevel.snap
            : ExpressiveHapticLevel.selection,
      );
    }
    _lastTick = tick;
  }

  void _start(double dx, double width, {required bool fromHandle}) {
    if (!widget.enabled) return;
    setState(() {
      _dragging = true;
      _localPreview = _durationAt(dx, width);
    });
    widget.onPreviewChanged?.call(_localPreview);
    widget.onDraggingChanged?.call(true);
    // Reduced Motion：拖动波形不做持续波动（禁止无限循环），保留静态波形与手柄放大。
    if (!ExpressiveSpringProfile.reduceMotionOf(context)) {
      _wave.repeat();
    }
    _hapticFor(_fractionOf(_localPreview ?? widget.position));
  }

  void _update(double dx, double width) {
    if (!_dragging) return;
    final Duration next = _durationAt(dx, width);
    setState(() => _localPreview = next);
    widget.onPreviewChanged?.call(next);
    _hapticFor(_fractionOf(next));
  }

  void _end() {
    if (!_dragging) return;
    final Duration target = _localPreview ?? widget.position;
    setState(() {
      _dragging = false;
      _localPreview = null;
    });
    _wave.stop();
    _wave.value = 0;
    _lastTick = null;
    widget.onDraggingChanged?.call(false);
    widget.onPreviewChanged?.call(null);
    if (widget.enabled) {
      // 触觉只在刻度/端点变化时发：起点与松手都不追加，避免一次拖动发出多余反馈。
      widget.onSeek(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final double shown = _fractionOf(_shown);
    final double buffered = _fractionOf(widget.buffered);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final List<double> stopFractions = <double>[
      for (final Duration s in widget.stops)
        if (s > Duration.zero && s < widget.duration) _fractionOf(s),
    ];
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints c) {
        final double width = c.maxWidth;
        return SizedBox(
          height: PlayerHudTokens.progressHitHeight,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (TapDownDetails d) {
              if (!widget.enabled) return;
              final Duration t = _durationAt(d.localPosition.dx, width);
              final double f = width <= 0
                  ? 0
                  : (d.localPosition.dx / width).clamp(0.0, 1.0);
              // 点按端点按 snap 收束（首尾一个刻度内），区间内按 selection。
              _emit(
                f <= 1 / _ticks || f >= 1 - 1 / _ticks
                    ? ExpressiveHapticLevel.snap
                    : ExpressiveHapticLevel.selection,
              );
              widget.onSeek(t);
            },
            onHorizontalDragStart: (DragStartDetails d) =>
                _start(d.localPosition.dx, width, fromHandle: true),
            onHorizontalDragUpdate: (DragUpdateDetails d) =>
                _update(d.localPosition.dx, width),
            onHorizontalDragEnd: (_) => _end(),
            onHorizontalDragCancel: _end,
            child: Center(
              child: RepaintBoundary(
                // P9 不变式：抓取态（轨道变粗、手柄出现）必须由 Adapter 的弹簧
                // 驱动，不在本地写死曲线；波形相位与弹簧值互不影响。
                child: ExpressiveSpringValue(
                  value: _dragging ? 1 : 0,
                  builder: (BuildContext context, double grab) {
                    return AnimatedBuilder(
                      animation: _wave,
                      builder: (BuildContext context, Widget? _) {
                        return SizedBox(
                          height: PlayerHudTokens.progressCanvas,
                          width: width,
                          child: CustomPaint(
                            painter: PlayerProgressPainter(
                              fraction: shown,
                              bufferedFraction: buffered,
                              accent: PlayerHudTokens.played(scheme),
                              accentOn: PlayerHudTokens.onAccent(scheme),
                              trackColor: PlayerHudTokens.track(scheme),
                              bufferedColor: PlayerHudTokens.buffered(scheme),
                              stops: stopFractions,
                              stopColor: PlayerHudTokens.stopMark(scheme),
                              grab: grab,
                              wavePhase: _wave.value,
                              enabled: widget.enabled,
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 供测试读取真实输入（比例、缓冲、抓取状态、波形相位、Stops）。
class PlayerProgressPainter extends CustomPainter {
  PlayerProgressPainter({
    required this.fraction,
    required this.bufferedFraction,
    required this.accent,
    required this.accentOn,
    required this.trackColor,
    required this.bufferedColor,
    this.stops = const <double>[],
    required this.stopColor,
    required this.grab,
    this.wavePhase = 0,
    this.enabled = true,
  });

  final double fraction;
  final double bufferedFraction;

  /// 全局动态强调色（`ColorScheme.primary`）——已播放段的**单一纯色**。
  final Color accent;
  final Color accentOn;
  final Color trackColor;
  final Color bufferedColor;

  /// Stops（0..1 的位置）。来自真实章节/时间点数据；空 = 无真实数据不画。
  final List<double> stops;
  final Color stopColor;
  final double grab;
  final double wavePhase;
  final bool enabled;

  double get trackHeight =>
      PlayerHudTokens.progressIdleHeight +
      (PlayerHudTokens.progressActiveHeight -
              PlayerHudTokens.progressIdleHeight) *
          grab;

  @override
  void paint(Canvas canvas, Size size) {
    final double h = trackHeight;
    final double cy = size.height / 2;
    final double r = h / 2;
    final double full = size.width;

    // 未播放轨道（低对比纯色）
    final Paint track = Paint()
      ..color = trackColor
      ..isAntiAlias = true;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, cy - r, full, h),
        Radius.circular(r),
      ),
      track,
    );

    // 缓冲段（独立中间色，绝不冒充已播放）
    final double bw = (bufferedFraction.clamp(0.0, 1.0)) * full;
    if (bw > r * 2) {
      final Paint buffered = Paint()
        ..color = bufferedColor
        ..isAntiAlias = true;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, cy - r, bw, h),
          Radius.circular(r),
        ),
        buffered,
      );
    }

    // 已播放段（全局动态强调色，单一纯色——R6 删除渐变）
    final double fw = (fraction.clamp(0.0, 1.0)) * full;
    if (fw > 0.5) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, cy - r, fw, h),
          Radius.circular(r),
        ),
        Paint()
          ..color = accent
          ..isAntiAlias = true,
      );

      // 拖动中的波形反馈：只画在已播放段上，静止时 grab=0 → 不画。
      if (grab > 0.02) {
        _paintWave(canvas, fw, cy, r);
      }
    }

    // Stops：低干扰统一刻度，画在轨道上、手柄之下，不影响点击/拖动。
    for (final double s in stops) {
      final double x = s.clamp(0.0, 1.0) * full;
      if (x <= PlayerHudTokens.progressStopInset ||
          x >= full - PlayerHudTokens.progressStopInset) {
        continue;
      }
      final double stopH = PlayerHudTokens.progressStopHeight.clamp(0.0, h);
      final double stopW = PlayerHudTokens.progressStopWidth;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x - stopW / 2, cy - stopH / 2, stopW, stopH),
          const Radius.circular(1),
        ),
        Paint()
          ..color = stopColor
          ..isAntiAlias = true,
      );
    }

    // 拖动手柄（最后画 → 不遮挡手柄）
    if (grab > 0.02) {
      final double tr =
          (PlayerHudTokens.progressThumb +
                  (PlayerHudTokens.progressThumbActive -
                          PlayerHudTokens.progressThumb) *
                      grab) /
          2;
      final Offset center = Offset(fw.clamp(tr, full - tr), cy);
      canvas.drawCircle(
        center,
        tr + 3,
        Paint()..color = accent.withValues(alpha: 0.28),
      );
      canvas.drawCircle(
        center,
        tr,
        Paint()
          ..color = accent
          ..isAntiAlias = true,
      );
    }
  }

  void _paintWave(Canvas canvas, double width, double cy, double r) {
    const double lambda = 26;
    const double amp = 2.0;
    final Path path = Path();
    bool first = true;
    for (double x = 0; x <= width; x += 1) {
      final double y =
          cy + math.sin((x / lambda) * 2 * math.pi + wavePhase * 2 * math.pi) * amp * grab;
      if (first) {
        path.moveTo(x, y);
        first = false;
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = accentOn.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(PlayerProgressPainter old) =>
      old.fraction != fraction ||
      old.bufferedFraction != bufferedFraction ||
      old.accent != accent ||
      old.accentOn != accentOn ||
      old.trackColor != trackColor ||
      old.bufferedColor != bufferedColor ||
      old.stopColor != stopColor ||
      !_sameStops(old.stops, stops) ||
      old.grab != grab ||
      old.wavePhase != wavePhase ||
      old.enabled != enabled;

  static bool _sameStops(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
