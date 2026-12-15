import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:m3_catvod/ui/expressive/expressive_haptics.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring.dart';
import 'package:m3_catvod/ui/player/widgets/player_time_label.dart'
    show formatPlayerDuration;

import 'ref_hud_tokens.dart';

/// P5-4-R7：M3 Expressive **Ticked Progress Bar**（生产版进度条）。
///
/// 视觉（全部来自全局 `ColorScheme`，单一纯色、无渐变）：
/// - 20dp 粗型圆角轨道：已播段（primary）左端大圆角 / 靠手柄一侧小圆角，
///   未播段低对比轨道色，缓冲段独立中间色；
/// - 已播 / 未播段之间让出手柄间隙（静止 6dp、拖动 2dp）；
/// - 竖向圆角手柄（宽 4→5dp，上下各超出轨道 3→5dp）；
/// - Stops 圆点（已播段用 onPrimary@75%，未播段用低干扰刻度色；过密或贴边跳过）；
/// - 拖动时在轨道上方显示时间气泡（`formatPlayerDuration`，inverse 表面）；
/// - 拖动期间只回调 `onPreviewChanged`（不 Seek）；松手只回调一次 `onSeek`；
///   点击（`onTapUp`）也只回调一次 `onSeek`，不与拖动重复。
///
/// 触觉：唯一出口 `ExpressiveHaptics.play(level)`——端点 snap、区间 selection、
/// 同刻度不重发；禁用态无触觉、无 Seek。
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

class _RefProgressBarState extends State<RefProgressBar> {
  static const int _ticks = 20;

  bool _dragging = false;
  Duration? _localPreview;
  int? _lastTick;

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

  void _start(double dx, double width) {
    if (!widget.enabled) return;
    final Duration target = _durationAt(dx, width);
    setState(() {
      _dragging = true;
      _localPreview = target;
    });
    widget.onPreviewChanged?.call(target);
    widget.onDraggingChanged?.call(true);
    _hapticFor(_fractionOf(target));
  }

  void _update(double dx, double width) {
    if (!_dragging) return;
    final Duration next = _durationAt(dx, width);
    setState(() => _localPreview = next);
    widget.onPreviewChanged?.call(next);
    _hapticFor(_fractionOf(next));
  }

  void _end({required bool commit}) {
    if (!_dragging) return;
    final Duration target = _localPreview ?? widget.position;
    setState(() {
      _dragging = false;
      _localPreview = null;
    });
    _lastTick = null;
    widget.onDraggingChanged?.call(false);
    widget.onPreviewChanged?.call(null);
    if (commit && widget.enabled && widget.duration > Duration.zero) {
      // 触觉只在刻度/端点变化时发：起点与松手都不追加，避免一次拖动发出多余反馈。
      widget.onSeek(target);
    }
  }

  void _tapAt(double dx, double width) {
    if (!widget.enabled || _dragging) return;
    if (widget.duration <= Duration.zero) return;
    final Duration target = _durationAt(dx, width);
    final double f = _fractionOf(target);
    // 点按端点按 snap 收束（首尾一个刻度内），区间内按 selection。
    _emit(
      f <= 1 / _ticks || f >= 1 - 1 / _ticks
          ? ExpressiveHapticLevel.snap
          : ExpressiveHapticLevel.selection,
    );
    widget.onSeek(target);
  }

  @override
  void didUpdateWidget(covariant RefProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 拖动中媒体被禁用/时长失效：放下本次手势，不提交 Seek。
    if (_dragging && (!widget.enabled || widget.duration <= Duration.zero)) {
      _end(commit: false);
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
    ]..sort();
    final String bubbleLabel = formatPlayerDuration(_shown);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints c) {
        final double width = c.maxWidth;
        return SizedBox(
          height: PlayerHudTokens.progressHitHeight,
          child: Semantics(
            label: '播放进度',
            value: bubbleLabel,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (TapUpDetails d) => _tapAt(d.localPosition.dx, width),
              onHorizontalDragStart: (DragStartDetails d) =>
                  _start(d.localPosition.dx, width),
              onHorizontalDragUpdate: (DragUpdateDetails d) =>
                  _update(d.localPosition.dx, width),
              onHorizontalDragEnd: (_) => _end(commit: true),
              onHorizontalDragCancel: () => _end(commit: false),
              child: Center(
                child: RepaintBoundary(
                  // 抓取态（手柄加宽、时间气泡）由 Adapter 的弹簧驱动，不在本地写死曲线。
                  child: ExpressiveSpringValue(
                    value: _dragging ? 1 : 0,
                    builder: (BuildContext context, double grab) {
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
                            stopPlayedColor: PlayerHudTokens.stopMarkPlayed(
                              scheme,
                            ),
                            grab: grab,
                            enabled: widget.enabled,
                            bubbleVisible: _dragging,
                            bubbleLabel: bubbleLabel,
                            bubbleFill: PlayerHudTokens.bubbleFill(scheme),
                            bubbleForeground: PlayerHudTokens.bubbleForeground(
                              scheme,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 供测试读取真实输入（比例、缓冲、抓取状态、Stops、气泡与启停）。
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
    required this.stopPlayedColor,
    required this.grab,
    this.enabled = true,
    this.bubbleVisible = false,
    this.bubbleLabel = '',
    required this.bubbleFill,
    required this.bubbleForeground,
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
  final Color stopPlayedColor;
  final double grab;
  final bool enabled;

  /// 拖动时间气泡。
  final bool bubbleVisible;
  final String bubbleLabel;
  final Color bubbleFill;
  final Color bubbleForeground;

  /// R7：粗型圆角轨道高度（固定 20，不随抓取变化）。
  double get trackHeight => PlayerHudTokens.progressTrackHeight;

  /// 抓取度（0..1，安全钳制）。
  double get _g => grab.clamp(0.0, 1.0);

  double get handleWidth =>
      PlayerHudTokens.progressHandleWidth +
      (PlayerHudTokens.progressHandleWidthGrabbed -
              PlayerHudTokens.progressHandleWidth) *
          _g;

  double get handleOverhang =>
      PlayerHudTokens.progressHandleOverhang +
      (PlayerHudTokens.progressHandleOverhangGrabbed -
              PlayerHudTokens.progressHandleOverhang) *
          _g;

  double get handleGap =>
      PlayerHudTokens.progressGap +
      (PlayerHudTokens.progressGapGrabbed - PlayerHudTokens.progressGap) * _g;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    if (w <= 0) return;
    final double h = trackHeight;
    final double top = size.height - h;
    final double cy = top + h / 2;
    final double r = h / 2;
    final double f = fraction.clamp(0.0, 1.0);
    final double hw = handleWidth;
    final double gap = handleGap;
    final double hx = (f * w).clamp(hw / 2, w - hw / 2);
    final double playedRight = hx - hw / 2 - gap;
    final double unplayedLeft = hx + hw / 2 + gap;
    final double smallR = PlayerHudTokens.progressInnerRadius;

    bool drawnPlayed = false;

    // 已播放段（左端大圆角、靠手柄一侧小圆角）
    if (playedRight > 0.5) {
      final double sr = math.min(smallR, playedRight / 2);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(0, top, playedRight, top + h),
          topLeft: Radius.circular(r),
          bottomLeft: Radius.circular(r),
          topRight: Radius.circular(sr),
          bottomRight: Radius.circular(sr),
        ),
        Paint()
          ..color = enabled ? accent : accent.withValues(alpha: 0.38)
          ..isAntiAlias = true,
      );
      drawnPlayed = true;
    }

    // 未播放段（左端小圆角、右端大圆角）
    if (w - unplayedLeft > 0.5) {
      final double sr = math.min(smallR, (w - unplayedLeft) / 2);
      final RRect unplayed = RRect.fromRectAndCorners(
        Rect.fromLTRB(unplayedLeft, top, w, top + h),
        topLeft: Radius.circular(sr),
        bottomLeft: Radius.circular(sr),
        topRight: Radius.circular(r),
        bottomRight: Radius.circular(r),
      );
      canvas.drawRRect(
        unplayed,
        Paint()
          ..color = trackColor
          ..isAntiAlias = true,
      );

      // 缓冲段：只在未播段里着色（裁剪到未播圆角，不越界、不冒充已播）。
      final double bw = bufferedFraction.clamp(0.0, 1.0) * w;
      if (bw > unplayedLeft + 0.5) {
        final Rect bufferedRect = Rect.fromLTRB(
          unplayedLeft,
          top,
          math.min(bw, w),
          top + h,
        );
        canvas.save();
        canvas.clipRRect(unplayed);
        canvas.drawRect(
          bufferedRect,
          Paint()
            ..color = bufferedColor
            ..isAntiAlias = true,
        );
        canvas.restore();
      }
    }

    // Stops：已播段使用对比色、未播段使用低干扰色；过密 / 贴边跳过。
    final double edge = h * PlayerHudTokens.progressStopEdgeRatio;
    final double stopR = PlayerHudTokens.progressStopRadius;
    final double stopMinSpacing = stopR * 2 + 2;
    double lastDrawn = double.negativeInfinity;
    for (final double s in stops) {
      final double sx = s.clamp(0.0, 1.0) * w;
      bool visible = false;
      bool onPlayed = false;
      if (drawnPlayed &&
          sx > edge &&
          sx < playedRight - (smallR + PlayerHudTokens.progressStopInset)) {
        visible = true;
        onPlayed = true;
      } else if (sx > unplayedLeft + (smallR + PlayerHudTokens.progressStopInset) &&
          sx < w - edge) {
        visible = true;
      }
      if (!visible) continue;
      if (sx - lastDrawn < stopMinSpacing) continue;
      lastDrawn = sx;
      canvas.drawCircle(
        Offset(sx, cy),
        stopR,
        Paint()
          ..color = onPlayed ? stopPlayedColor : stopColor
          ..isAntiAlias = true,
      );
    }

    // 竖向圆角手柄（上下超出轨道，拖动时加宽加高）。
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(hx, cy),
          width: hw,
          height: h + handleOverhang * 2,
        ),
        Radius.circular(hw / 2),
      ),
      Paint()
        ..color = enabled ? accent : accent.withValues(alpha: 0.38)
        ..isAntiAlias = true,
    );

    // 拖动时间气泡（轨道上方，夹在可用宽度内）。
    if (bubbleVisible && bubbleLabel.isNotEmpty) {
      final TextPainter tp = TextPainter(
        text: TextSpan(
          text: bubbleLabel,
          style: TextStyle(
            color: bubbleForeground,
            fontSize: PlayerHudTokens.progressBubbleFontSize,
            fontWeight: FontWeight.w600,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final double padH = PlayerHudTokens.progressBubblePadH;
      final double bw = tp.width + padH * 2;
      final double bh = PlayerHudTokens.progressBubbleHeight;
      final double maxLeft = math.max(0.0, w - bw);
      final double left = (hx - bw / 2).clamp(0.0, maxLeft);
      final double bTop = math.max(
        0.0,
        top - PlayerHudTokens.progressBubbleGap - bh,
      );
      final RRect bubble = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, bTop, bw, bh),
        const Radius.circular(PlayerHudTokens.progressBubbleRadius),
      );
      canvas.drawRRect(
        bubble,
        Paint()
          ..color = bubbleFill
          ..isAntiAlias = true,
      );
      tp.paint(
        canvas,
        Offset(left + padH, bTop + (bh - tp.height) / 2),
      );
    }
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
      old.stopPlayedColor != stopPlayedColor ||
      old.bubbleVisible != bubbleVisible ||
      old.bubbleLabel != bubbleLabel ||
      old.bubbleFill != bubbleFill ||
      old.bubbleForeground != bubbleForeground ||
      !_sameStops(old.stops, stops) ||
      old.grab != grab ||
      old.enabled != enabled;

  static bool _sameStops(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
