import 'package:material_ui/material_ui.dart';

import 'package:m3_catvod/ui/expressive/expressive_haptics.dart';
import 'package:m3_catvod/ui/expressive/expressive_icon_button.dart';
import 'package:m3_catvod/ui/expressive/expressive_loading.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring_profile.dart';
import 'package:m3_catvod/ui/motion.dart';

import 'ref_glyph.dart';
import 'ref_hud_shapes.dart';
import 'ref_hud_tokens.dart';

/// 播放器控件的**三个层级**（P5-4 §3，P5-4-R1 保留）。
///
/// 层级只决定**尺寸与表面透明度**；轮廓一律来自 [PlayerHudShapes]，
/// 因此三档控件是同一个家族的不同成员，而不是三套设计。
enum PlayerHudLevel { primary, assist, tool }

/// 播放器 HUD 统一图标按钮。
///
/// * 视觉尺寸与命中尺寸分离：热区恒不小于 [PlayerHudTokens.minHit]；
/// * 轮廓 = 家族根形状（cookie4Sided），按压收拢成 clover4Leaf；
/// * 选中态（锁定）走**激活形状**（cookie7Sided）+ 更亮的表面，
///   状态由真实业务字段驱动，不在这里猜。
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
    return SizedBox.square(
      dimension: _visualSize,
      child: PlayerHudShapeFrame(
        rest: PlayerHudShapes.rest,
        pressed: PlayerHudShapes.pressed,
        stateTo: selected ? PlayerHudShapes.active : null,
        stateT: selected ? 1 : 0,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            // 暗底与浅面同形，保证明亮画面上的对比（见 tokens.surfaceUnderlay）。
            const ColoredBox(color: PlayerHudTokens.surfaceUnderlay),
            ExpressiveIconButton(
              key: const ValueKey<String>('hud-button'),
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
            ),
          ],
        ),
      ),
    );
  }
}

/// 中央主操作键：**形状随真实播放状态变化**（P5-4-R1 §四）。
///
/// 播放中 = 家族根形状（cookie4Sided），暂停 = 激活形状（cookie7Sided）；
/// 按压时向 clover4Leaf 收拢。状态形变由 [ExpressiveMotionTier.standard]
/// 驱动，按压由 [PlayerHudShapeFrame] 的 light 弹簧驱动，两者可叠加。
///
/// 缓冲中在按钮内**交叉淡入**加载指示器，但不改形状、也不阻断点击。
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

  @override
  Widget build(BuildContext context) {
    final bool reduce = ExpressiveSpringProfile.reduceMotionOf(context);
    const double side = PlayerHudTokens.primaryVisualSize;
    return SizedBox.square(
      dimension: side,
      child: ExpressiveSpringValue(
        value: playing ? 0 : 1,
        tier: ExpressiveMotionTier.standard,
        builder: (BuildContext context, double t) => PlayerHudShapeFrame(
          rest: PlayerHudShapes.primaryRest(true),
          stateTo: PlayerHudShapes.primaryRest(false),
          stateT: t,
          pressed: PlayerHudShapes.primaryPressed(),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              // 与工具键同一层暗底：明亮画面上主键不能"消失"。
              const ColoredBox(color: PlayerHudTokens.surfaceUnderlay),
              ExpressiveIconButton(
                label: playing ? '暂停' : '播放',
                onPressed: onTap,
                visualSize: side,
                iconSize: PlayerHudTokens.primaryIconSize,
                foreground: PlayerHudTokens.hudForeground,
                containerColor: PlayerHudTokens.primarySurface,
                hapticLevel: ExpressiveHapticLevel.press,
                icon: _PlayGlyph(
                  playing: playing,
                  buffering: buffering,
                  reduce: reduce,
                ),
              ),
            ],
          ),
        ),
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

/// 画面比例的**当前值**胶囊：家族里唯一的长条成员（pill 形状）。
///
/// P5-4-R1 起它与比例键**同一语义**（点一下切下一个比例），因此这里
/// 不再是纯展示：`onTap` 为空时才是只读标签。
class PlayerAspectPill extends StatelessWidget {
  const PlayerAspectPill({super.key, required this.label, this.onTap, this.semanticLabel});

  final String label;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    if (label.isEmpty) {
      return const SizedBox.shrink();
    }
    final Widget pill = Container(
      margin: const EdgeInsets.only(right: PlayerHudTokens.clusterInnerGap),
      padding: const EdgeInsets.symmetric(
        horizontal: PlayerHudTokens.pillPaddingH,
        vertical: 5,
      ),
      constraints: const BoxConstraints(minHeight: PlayerHudTokens.pillHeight),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: PlayerHudTokens.pillSurface,
        borderRadius: BorderRadius.circular(PlayerHudTokens.pillHeight / 2),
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
    );
    if (onTap == null) {
      return ExcludeSemantics(child: pill);
    }
    return Semantics(
      button: true,
      label: semanticLabel ?? label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ExcludeSemantics(child: pill),
      ),
    );
  }
}

/// 超椭圆近似的圆角裁剪（半径由弹簧逐帧给出）。
///
/// 保留给「按半径表达」的场景（如面板内的小色块）；HUD 常驻控件自 P5-4-R1
/// 起统一走 [PlayerHudShapeFrame] 的形状家族，不再用这个裁剪器。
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
