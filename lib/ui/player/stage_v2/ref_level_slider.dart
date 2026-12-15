import 'package:material_ui/material_ui.dart';

import 'package:m3_catvod/ui/expressive/expressive_spring_profile.dart';

import 'ref_hud_surface.dart';
import 'ref_hud_tokens.dart';

/// 手势反馈的类型：左侧滑调亮度 / 右侧滑调音量（P5-4-R4 §十）。
enum PlayerLevelKind { brightness, volume }

/// M3 Expressive **Vertical Gapped** 竖向分体滑块（亮度 / 音量手势反馈）。
///
/// P5-4-R7（C 阶段）按组件形态重做：
/// - 上下分体轨道：上段未激活（外端大圆角 / 内端小圆角），下段已激活（内端小圆角 / 外端大圆角），
///   两段之间留 gap（[PlayerHudTokens.levelTrackGap]）；
/// - 横向手柄条：宽 = 控件宽 × 0.40（拖动时 0.52）、高 4→5dp，越过边界时允许过冲位移；
/// - 底部 inset icon：图标嵌入 40dp 圆形 well（图标 20dp）；
/// - 顶部百分比气泡：**只在拖动时显示**；数值来自真实系统亮度 / 真实系统音量；
/// - 颜色一律来自全局 `ColorScheme`；材质走 [PlayerHudSurface]（全局玻璃设置）。
class PlayerLevelSlider extends StatelessWidget {
  const PlayerLevelSlider({
    super.key,
    required this.kind,
    required this.value,
    this.dragging = false,
    this.overscroll = 0,
  });

  final PlayerLevelKind kind;

  /// 0..1 的真实数值（亮度 = 设备屏幕亮度，音量 = 系统媒体音量）。
  final double value;

  /// 是否正在拖动（百分比气泡显隐、手柄加宽）。
  final bool dragging;

  /// 越界过冲位移（dp，正=超过上限、负=低于下限）；仅拖动时有意义。
  final double overscroll;

  static IconData iconFor(PlayerLevelKind kind, double level) {
    if (kind == PlayerLevelKind.brightness) {
      if (level <= 0.05) return Icons.brightness_low_rounded;
      if (level >= 0.95) return Icons.light_mode_rounded;
      return Icons.brightness_medium_rounded;
    }
    if (level <= 0.005) return Icons.volume_off_rounded;
    if (level < 0.5) return Icons.volume_down_rounded;
    return Icons.volume_up_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final double level = value.clamp(0.0, 1.0);
    final int percent = (level * 100).round();
    final bool reduce = ExpressiveSpringProfile.reduceMotionOf(context);
    final Duration motion = ExpressiveSpringProfile.durationFor(context);
    final double clampedOverscroll = overscroll.clamp(
      -PlayerHudTokens.levelOverscrollMax,
      PlayerHudTokens.levelOverscrollMax,
    );
    return Semantics(
      label: kind == PlayerLevelKind.brightness ? '屏幕亮度 $percent%' : '音量 $percent%',
      excludeSemantics: true,
      child: PlayerHudSurface(
        borderRadius: BorderRadius.circular(PlayerHudTokens.gapLg),
        pill: false,
        child: SizedBox(
          width: PlayerHudTokens.levelWidth,
          height: PlayerHudTokens.levelSliderHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Positioned.fill(
                child: CustomPaint(
                  painter: PlayerLevelSliderPainter(
                    value: level,
                    accent: PlayerHudTokens.accent(scheme),
                    trackColor: PlayerHudTokens.track(scheme),
                    dragging: dragging,
                    overscroll: clampedOverscroll,
                  ),
                ),
              ),
              // 顶部百分比气泡：只在拖动时显示（常驻树里，淡入淡出而非闪现）。
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Center(
                  child: IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: dragging ? 1.0 : 0.0,
                      duration: reduce ? Duration.zero : motion,
                      curve: Curves.easeOut,
                      child: AnimatedScale(
                        scale: dragging ? 1.0 : 0.9,
                        duration: reduce ? Duration.zero : motion,
                        curve: Curves.easeOut,
                        child: Container(
                          height: PlayerHudTokens.levelBubbleHeight,
                          padding: const EdgeInsets.symmetric(
                            horizontal: PlayerHudTokens.levelBubblePadH,
                          ),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: PlayerHudTokens.bubbleFill(scheme),
                            borderRadius: BorderRadius.circular(
                              PlayerHudTokens.levelBubbleRadius,
                            ),
                          ),
                          child: Text(
                            '$percent%',
                            style: TextStyle(
                              color: PlayerHudTokens.bubbleForeground(scheme),
                              fontSize: PlayerHudTokens.levelValueFontSize,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Inset icon：图标嵌入轨道内部（底部 well）。
              Positioned(
                bottom: PlayerHudTokens.levelInsetPad,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    width: PlayerHudTokens.levelInsetWell,
                    height: PlayerHudTokens.levelInsetWell,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: PlayerHudTokens.accent(
                        scheme,
                      ).withValues(alpha: 0.24),
                    ),
                    child: Icon(
                      iconFor(kind, level),
                      size: PlayerHudTokens.levelInsetIcon,
                      color: PlayerHudTokens.foreground(scheme),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 竖向分体滑块绘制（自下而上填充；上下分体轨道 + 横向手柄条）。
class PlayerLevelSliderPainter extends CustomPainter {
  PlayerLevelSliderPainter({
    required this.value,
    required this.accent,
    required this.trackColor,
    this.dragging = false,
    this.overscroll = 0,
  });

  final double value;
  final Color accent;
  final Color trackColor;
  final bool dragging;
  final double overscroll;

  @override
  void paint(Canvas canvas, Size size) {
    const double trackW = PlayerHudTokens.levelTrackWidth;
    final double cx = size.width / 2;
    final double top = PlayerHudTokens.levelTrackTop;
    final double bottom =
        size.height -
        PlayerHudTokens.levelInsetPad -
        PlayerHudTokens.levelInsetWell -
        PlayerHudTokens.levelTrackBottomGap;
    final double usable = (bottom - top).clamp(0.0, double.infinity);
    final double knobY =
        bottom - usable * value.clamp(0.0, 1.0) - overscroll;
    final double halfGap = PlayerHudTokens.levelTrackGap / 2;
    final double bigR = trackW / 2;
    const double smallR = PlayerHudTokens.levelInnerRadius;
    final double left = cx - trackW / 2;

    // 上段未激活（外端 top 大圆角、内端小圆角）
    final double inactiveBottom = (knobY - halfGap).clamp(top, bottom);
    if (inactiveBottom > top) {
      final double h = inactiveBottom - top;
      final double big = bigR.clamp(0.0, h / 2);
      final double small = smallR.clamp(0.0, h / 2);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(left, top, trackW, h),
          topLeft: Radius.circular(big),
          topRight: Radius.circular(big),
          bottomLeft: Radius.circular(small),
          bottomRight: Radius.circular(small),
        ),
        Paint()
          ..color = trackColor
          ..isAntiAlias = true,
      );
    }

    // 底部 inset icon 的 well 底盘
    final double wellR = PlayerHudTokens.levelInsetWell / 2;
    final double wellCy = size.height - PlayerHudTokens.levelInsetPad - wellR;
    canvas.drawCircle(
      Offset(cx, wellCy),
      wellR,
      Paint()
        ..color = trackColor.withValues(alpha: 0.70)
        ..isAntiAlias = true,
    );

    // 下段已激活（内端小圆角、外端 bottom 大圆角）
    final double activeTop = (knobY + halfGap).clamp(top, bottom);
    if (bottom > activeTop) {
      final double h = bottom - activeTop;
      final double big = bigR.clamp(0.0, h / 2);
      final double small = smallR.clamp(0.0, h / 2);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(left, activeTop, trackW, h),
          topLeft: Radius.circular(small),
          topRight: Radius.circular(small),
          bottomLeft: Radius.circular(big),
          bottomRight: Radius.circular(big),
        ),
        Paint()
          ..color = accent
          ..isAntiAlias = true,
      );
    }

    // 横向手柄条（随拖动加宽/加高）
    final double handleW =
        size.width *
        (dragging
            ? PlayerHudTokens.levelHandleWidthFactorDragging
            : PlayerHudTokens.levelHandleWidthFactor);
    final double handleH = dragging
        ? PlayerHudTokens.levelHandleHeightDragging
        : PlayerHudTokens.levelHandleHeight;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(cx, knobY),
          width: handleW,
          height: handleH,
        ),
        Radius.circular(handleH / 2),
      ),
      Paint()
        ..color = accent
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(PlayerLevelSliderPainter old) =>
      old.value != value ||
      old.accent != accent ||
      old.trackColor != trackColor ||
      old.dragging != dragging ||
      old.overscroll != overscroll;
}
