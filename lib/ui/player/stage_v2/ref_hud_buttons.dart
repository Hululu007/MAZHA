import 'package:material_ui/material_ui.dart';

import 'package:m3_catvod/ui/expressive/expressive_haptics.dart';
import 'package:m3_catvod/ui/expressive/expressive_icon_button.dart';
import 'package:m3_catvod/ui/expressive/expressive_loading.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring_profile.dart';
import 'package:m3_catvod/ui/motion.dart';

import 'ref_glyph.dart';
import 'ref_hud_tokens.dart';

/// 播放器控件的**三个层级**（P5-4 §3）。
///
/// 层级决定表面材质、视觉尺寸与触觉语义，调用处不再自己挑颜色/尺寸：
/// * [primary] —— 中央播放/暂停，最大、实色表面、形状随状态 morph；
/// * [assist] —— 前后 10 秒，中等、弱一档表面；
/// * [tool] —— 顶栏与底部工具键，最小、最弱表面。
enum PlayerHudLevel { primary, assist, tool }

/// 播放器 HUD 统一图标按钮。
///
/// 视觉尺寸与命中尺寸分离：任何层级的热区都不小于 [PlayerHudTokens.minHit]。
/// 形状与按压几何来自 [ExpressiveIconButton]（`ExpressiveControlGeometry` +
/// `MotionPressable`），这里只负责**层级 → 材质/尺寸/触觉**的映射，
/// 保证全部常驻控件用同一套语汇（P5-4 §3.2）。
class PlayerHudIconButton extends StatelessWidget {
  const PlayerHudIconButton({
    super.key,
    required this.glyph,
    required this.label,
    required this.onTap,
    this.level = PlayerHudLevel.tool,
    this.compact = false,
    this.selected = false,
    this.iconSize,
  });

  final RefGlyph glyph;
  final String label;
  final VoidCallback? onTap;
  final PlayerHudLevel level;

  /// 仅对 [PlayerHudLevel.tool] 生效：底部一行的紧凑工具键用 40 视觉尺寸。
  final bool compact;
  final bool selected;

  /// 覆盖图标尺寸（默认按层级取 Token）。
  final double? iconSize;

  double get _visualSize => switch (level) {
    PlayerHudLevel.primary => PlayerHudTokens.primaryVisualSize,
    PlayerHudLevel.assist => PlayerHudTokens.assistVisualSize,
    PlayerHudLevel.tool =>
      compact ? PlayerHudTokens.toolVisualSize : PlayerHudTokens.toolVisualSizeRegular,
  };

  double get _iconSize =>
      iconSize ??
      switch (level) {
        PlayerHudLevel.primary => PlayerHudTokens.primaryIconSize,
        PlayerHudLevel.assist => PlayerHudTokens.assistIconSize,
        PlayerHudLevel.tool => PlayerHudTokens.toolIconSize,
      };

  Color get _container => switch (level) {
    PlayerHudLevel.primary => PlayerHudTokens.primarySurface,
    PlayerHudLevel.assist => PlayerHudTokens.assistSurface,
    PlayerHudLevel.tool => PlayerHudTokens.toolSurface,
  };

  ExpressiveHapticLevel get _haptic => selected
      ? ExpressiveHapticLevel.toggle
      : (level == PlayerHudLevel.primary
            ? ExpressiveHapticLevel.press
            : ExpressiveHapticLevel.selection);

  @override
  Widget build(BuildContext context) {
    final bool reduce = ExpressiveSpringProfile.reduceMotionOf(context);
    return ExpressiveIconButton(
      label: label,
      onPressed: onTap,
      selected: selected,
      visualSize: _visualSize,
      iconSize: _iconSize,
      foreground: PlayerHudTokens.hudForeground,
      containerColor: _container,
      hapticLevel: _haptic,
      icon: AnimatedSwitcher(
        duration: ExpressiveSpringProfile.durationFor(context),
        switchInCurve: AppMotion.enter,
        switchOutCurve: AppMotion.exit,
        transitionBuilder: (Widget child, Animation<double> a) {
          final Widget faded = FadeTransition(opacity: a, child: child);
          if (reduce) {
            return faded;
          }
          return FadeTransition(
            opacity: a,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.86, end: 1).animate(a),
              child: child,
            ),
          );
        },
        child: RefGlyphIcon(
          glyph,
          key: ValueKey<RefGlyph>(glyph),
          size: _iconSize,
        ),
      ),
    );
  }
}

/// 中央主操作键：**形状随状态变化**（P5-4 §3.2）。
///
/// 机制取自 BunPod `play_button.dart`：同一根弹簧驱动半径 ——
/// 播放中 = 正圆，暂停 = 收窄超椭圆（[PlayerHudTokens.primaryPausedCorner]，
/// 与 BunPod `pausedRadius = round * 0.42` 等价），按下另有
/// `ExpressiveIconButton` 自己的收角几何。缓冲中在按钮内**交叉淡入**加载指示器，
/// 但不改形状、也不阻断点击（用户仍可暂停）。
class PlayerPlayButton extends StatelessWidget {
  const PlayerPlayButton({
    super.key,
    required this.playing,
    required this.onTap,
    this.buffering = false,
  });

  final bool playing;
  final bool buffering;
  final VoidCallback onTap;

  /// 形状真值表：播放 = 正圆，暂停 = 收窄超椭圆。
  static double cornerFor(bool playing) => playing
      ? PlayerHudTokens.primaryVisualSize / 2
      : PlayerHudTokens.primaryPausedCorner;

  @override
  Widget build(BuildContext context) {
    final bool reduce = ExpressiveSpringProfile.reduceMotionOf(context);
    const double side = PlayerHudTokens.primaryVisualSize;
    return SizedBox.square(
      dimension: side,
      child: ExpressiveSpringValue(
        value: playing ? 0 : 1,
        animateWhen: !reduce,
        tier: ExpressiveMotionTier.standard,
        builder: (BuildContext context, double t) {
          final double k = t.clamp(0.0, 1.0);
          final double radius =
              side / 2 + (PlayerHudTokens.primaryPausedCorner - side / 2) * k;
          return ClipPath(
            clipper: PlayerHudCornerClipper(radius),
            child: ExpressiveIconButton(
              label: playing ? '暂停' : '播放',
              onPressed: onTap,
              visualSize: side,
              iconSize: PlayerHudTokens.primaryIconSize,
              foreground: PlayerHudTokens.hudForeground,
              containerColor: PlayerHudTokens.primarySurface,
              hapticLevel: ExpressiveHapticLevel.press,
              icon: _PlayGlyph(playing: playing, buffering: buffering, reduce: reduce),
            ),
          );
        },
      ),
    );
  }
}

/// 播放/暂停字形与缓冲指示器的交叉淡入（BunPod 用 200ms `AnimatedOpacity`）。
class _PlayGlyph extends StatelessWidget {
  const _PlayGlyph({
    required this.playing,
    required this.buffering,
    required this.reduce,
  });

  final bool playing;
  final bool buffering;
  final bool reduce;

  @override
  Widget build(BuildContext context) {
    const double side = PlayerHudTokens.primaryIconSize;
    return SizedBox.square(
      dimension: side,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          AnimatedOpacity(
            opacity: buffering ? 0 : 1,
            duration: PlayerHudTokens.loadingFade,
            child: AnimatedSwitcher(
              duration: ExpressiveSpringProfile.durationFor(context),
              switchInCurve: AppMotion.enter,
              switchOutCurve: AppMotion.exit,
              transitionBuilder: (Widget child, Animation<double> a) {
                final Widget faded = FadeTransition(opacity: a, child: child);
                if (reduce) {
                  return faded;
                }
                return FadeTransition(
                  opacity: a,
                  child: ScaleTransition(
                    scale: Tween<double>(begin: 0.86, end: 1).animate(a),
                    child: child,
                  ),
                );
              },
              child: RefGlyphIcon(
                playing ? RefGlyph.pause : RefGlyph.play,
                key: ValueKey<bool>(playing),
                size: side,
                filled: !playing,
              ),
            ),
          ),
          AnimatedOpacity(
            opacity: buffering ? 1 : 0,
            duration: PlayerHudTokens.loadingFade,
            // 只在真的缓冲时才把指示器放进树里：它是无限循环动画，
            // 常驻会拖住 pumpAndSettle，也会白白占一个逐帧重绘。
            child: buffering
                ? const ExpressiveLoadingIndicator(size: 20)
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

/// 画面比例的**当前值**胶囊（P5-4 §3.2，唯一非圆形状，已登记）。
class PlayerAspectPill extends StatelessWidget {
  const PlayerAspectPill({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    if (label.isEmpty) {
      return const SizedBox.shrink();
    }
    return ExcludeSemantics(
      child: Container(
        margin: const EdgeInsets.only(right: 6),
        padding: const EdgeInsets.symmetric(
          horizontal: PlayerHudTokens.pillPaddingH,
          vertical: 5,
        ),
        constraints: const BoxConstraints(minHeight: PlayerHudTokens.pillHeight),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: PlayerHudTokens.pillSurface,
          borderRadius: BorderRadius.circular(PlayerHudTokens.pillCorner),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: PlayerHudTokens.hudForeground,
            fontSize: PlayerHudTokens.timeFontSize,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
            height: 1.1,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }
}

/// 超椭圆近似的圆角裁剪（半径由弹簧逐帧给出）。
///
/// 公开而非私有：测试要能读到「弹簧当前给出的半径」，否则只能靠截图比对，
/// 那既不稳定也无法覆盖 Reduced Motion 的直接落位分支。
class PlayerHudCornerClipper extends CustomClipper<Path> {
  const PlayerHudCornerClipper(this.radius);

  final double radius;

  @override
  Path getClip(Size size) => Path()
    ..addRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
    );

  @override
  bool shouldReclip(PlayerHudCornerClipper oldClipper) => oldClipper.radius != radius;
}
