import 'package:material_ui/material_ui.dart';

import 'ref_hud_surface.dart';
import 'ref_hud_tokens.dart';

/// 手势反馈的类型：左侧滑调亮度 / 右侧滑调音量（P5-4-R4 §十）。
enum PlayerLevelKind { brightness, volume }

/// M3 Expressive **竖向滑动条** + 百分比 + 图标（亮度 / 音量手势反馈）。
///
/// - 轨道 8dp → 10dp、圆形手柄 20dp、强调色来自全局 `ColorScheme`；
/// - 数值来自真实系统亮度 / 真实播放器音量，画面里不出现假百分比；
/// - 材质走 [PlayerHudSurface]（= 全局液态玻璃设置）。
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
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: PlayerHudTokens.gapSm,
              vertical: PlayerHudTokens.gapMd,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  iconFor(kind, level),
                  size: PlayerHudTokens.capsuleIcon,
                  color: PlayerHudTokens.foreground(scheme),
                ),
                const SizedBox(height: PlayerHudTokens.gapXs),
                Text(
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
                const SizedBox(height: PlayerHudTokens.gapSm),
                SizedBox(
                  width: PlayerHudTokens.levelTrackActive,
                  height: PlayerHudTokens.levelSliderHeight,
                  child: CustomPaint(
                    painter: PlayerLevelSliderPainter(
                      value: level,
                      accent: PlayerHudTokens.accent(scheme),
                      trackColor: PlayerHudTokens.track(scheme),
                      thumbRadius: PlayerHudTokens.levelThumb / 2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 竖向滑块绘制（自下而上填充）。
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

  @override
  void paint(Canvas canvas, Size size) {
    const double trackW = PlayerHudTokens.levelTrackWidth;
    final double cx = size.width / 2;
    final double top = thumbRadius;
    final double bottom = size.height - thumbRadius;
    final double usable = (bottom - top).clamp(0.0, double.infinity);
    final double knobY = bottom - usable * value.clamp(0.0, 1.0);

    final RRect track = RRect.fromRectAndRadius(
      Rect.fromLTWH(cx - trackW / 2, top, trackW, usable),
      const Radius.circular(trackW / 2),
    );
    canvas.drawRRect(
      track,
      Paint()
        ..color = trackColor.withValues(alpha: 0.32)
        ..isAntiAlias = true,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - trackW / 2, knobY, trackW, bottom - knobY),
        const Radius.circular(trackW / 2),
      ),
      Paint()
        ..color = accent
        ..isAntiAlias = true,
    );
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
      old.value != value || old.accent != accent || old.trackColor != trackColor;
}
