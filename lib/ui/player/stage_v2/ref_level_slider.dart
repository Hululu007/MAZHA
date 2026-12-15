import 'package:material_ui/material_ui.dart';

import 'ref_hud_surface.dart';
import 'ref_hud_tokens.dart';

/// 手势反馈的类型：左侧滑调亮度 / 右侧滑调音量（P5-4-R4 §十）。
enum PlayerLevelKind { brightness, volume }

/// M3 Expressive **Inset icon / Vertical / Size L** 竖向滑动条（亮度 / 音量手势反馈）。
///
/// P5-4-R6（C 阶段）按组件形态重做：
/// - 图标**嵌入轨道内部**（轨道底端的圆形 well 里，不再浮在轨道上方）；
/// - 竖向、Size L 规格（16dp 轨道、26dp 手柄、整条 76×208dp）；
/// - 百分比文字在轨道顶端，数值来自真实系统亮度 / 真实播放器音量；
/// - 颜色一律来自全局 `ColorScheme`；材质走 [PlayerHudSurface]（全局玻璃设置）。
class PlayerLevelSlider extends StatelessWidget {
  const PlayerLevelSlider({
    super.key,
    required this.kind,
    required this.value,
  });

  final PlayerLevelKind kind;

  /// 0..1 的真实数值（亮度 = 设备屏幕亮度，音量 = 播放器音量）。
  final double value;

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
            children: <Widget>[
              Positioned.fill(
                child: CustomPaint(
                  painter: PlayerLevelSliderPainter(
                    value: level,
                    accent: PlayerHudTokens.accent(scheme),
                    trackColor: PlayerHudTokens.track(scheme),
                    thumbRadius: PlayerHudTokens.levelThumb / 2,
                  ),
                ),
              ),
              Positioned(
                top: 12,
                left: 0,
                right: 0,
                child: Center(
                  child: Text(
                    '$percent%',
                    style: TextStyle(
                      color: PlayerHudTokens.foreground(scheme),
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

/// 竖向滑块绘制（自下而上填充；Size L 轨道 + 底部 inset well）。
class PlayerLevelSliderPainter extends CustomPainter {
  PlayerLevelSliderPainter({
    required this.value,
    required this.accent,
    required this.trackColor,
    required this.thumbRadius,
  });

  final double value;
  final Color accent;
  final Color trackColor;
  final double thumbRadius;

  /// 顶部百分比文字区（轨道从这里下方开始）。
  static const double topPad = 46;

  @override
  void paint(Canvas canvas, Size size) {
    const double trackW = PlayerHudTokens.levelTrackWidth;
    final double cx = size.width / 2;
    final double bottom = size.height - PlayerHudTokens.levelInsetPad;
    final double top = topPad;
    // 底部 well（inset icon 的圆形容器）中心与上沿。
    final double wellR = PlayerHudTokens.levelInsetWell / 2;
    final double wellCy = bottom - wellR;
    final double knobMaxY = wellCy - wellR - thumbRadius - 2;
    final double knobMinY = top + thumbRadius;
    final double usable = (knobMaxY - knobMinY).clamp(0.0, double.infinity);
    final double knobY = knobMaxY - usable * value.clamp(0.0, 1.0);

    // 未激活轨道
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - trackW / 2, top, trackW, bottom - top),
        Radius.circular(trackW / 2),
      ),
      Paint()
        ..color = trackColor
        ..isAntiAlias = true,
    );

    // 底部 inset icon 的 well 底盘
    canvas.drawCircle(
      Offset(cx, wellCy),
      wellR,
      Paint()
        ..color = trackColor.withValues(alpha: 0.70)
        ..isAntiAlias = true,
    );

    // 已激活段（自下而上到 knob）
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - trackW / 2, knobY, trackW, bottom - knobY),
        Radius.circular(trackW / 2),
      ),
      Paint()
        ..color = accent
        ..isAntiAlias = true,
    );

    // 手柄
    canvas.drawCircle(
      Offset(cx, knobY),
      thumbRadius,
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
      old.thumbRadius != thumbRadius;
}
