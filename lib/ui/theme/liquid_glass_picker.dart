import 'dart:ui' show ImageFilter;

import 'package:m3_catvod/theme/theme_style.dart';
import 'package:m3_catvod/ui/expressive/expressive_motion.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring_profile.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/typography.dart';
import 'package:material_ui/material_ui.dart';

/// 液态玻璃三档选择器（R4.3）。
///
/// 三张等宽卡并排，每张卡用真实的合成方式预览该档位的玻璃质感：
/// - 关闭：不透明平涂样片，无背景模糊；
/// - 标准：单层 [BackdropFilter] 模糊 + 半透明玻璃面；
/// - 高质量：更强模糊 + 高光渐变 + 亮边（rim）双层质感。
///
/// 选中态用 AnimatedContainer 连续过渡（圆角/底色/描边），真实设置由
/// 调用方写入 `appearanceProvider.setLiquidGlassMode` 并持久化。
class LiquidGlassPicker extends StatelessWidget {
  const LiquidGlassPicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final LiquidGlassMode selected;
  final ValueChanged<LiquidGlassMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        for (int i = 0; i < LiquidGlassMode.values.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _GlassModeCard(
              mode: LiquidGlassMode.values[i],
              selected: selected == LiquidGlassMode.values[i],
              onTap: () => onChanged(LiquidGlassMode.values[i]),
            ),
          ),
        ],
      ],
    );
  }
}

class _GlassModeCard extends StatelessWidget {
  const _GlassModeCard({
    required this.mode,
    required this.selected,
    required this.onTap,
  });

  final LiquidGlassMode mode;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final bool reduce = ExpressiveSpringProfile.reduceMotionOf(context);
    final Duration duration = reduce
        ? Duration.zero
        : ExpressiveTokens.durationMedium;
    return Semantics(
      button: true,
      selected: selected,
      label: mode.label,
      excludeSemantics: true,
      child: MotionPressable(
        key: Key('liquid-glass-tier-${mode.name}'),
        restRadius: ExpressiveTokens.cornerLg,
        pressedRadius: ExpressiveTokens.cornerMd,
        color: Colors.transparent,
        onTap: onTap,
        child: AnimatedContainer(
          duration: duration,
          curve: AppMotionCurves.morph,
          padding: const EdgeInsets.fromLTRB(6, 8, 6, 9),
          decoration: BoxDecoration(
            color: selected
                ? cs.primaryContainer
                : cs.surfaceContainerHighest.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(ExpressiveTokens.cornerLg),
            border: Border.all(
              color: selected
                  ? cs.primary
                  : cs.outlineVariant.withValues(alpha: 0.5),
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _GlassSample(mode: mode, selected: selected),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  mode.label,
                  maxLines: 1,
                  style: AppTextStyle.caption1
                      .of(context, emphasized: selected)
                      .copyWith(
                        color: selected
                            ? cs.onPrimaryContainer
                            : cs.onSurfaceVariant,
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

class _GlassSample extends StatelessWidget {
  const _GlassSample({required this.mode, required this.selected});

  final LiquidGlassMode mode;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final double sigma = switch (mode) {
      LiquidGlassMode.none => 0,
      LiquidGlassMode.standard => 8,
      LiquidGlassMode.ultra => 20,
    };
    final double shellAlpha = switch (mode) {
      LiquidGlassMode.none => 1,
      LiquidGlassMode.standard => 0.24,
      LiquidGlassMode.ultra => 0.32,
    };
    final Widget label = Text(
      'Aa',
      style: AppTextStyle.caption1.of(context, emphasized: true).copyWith(
        color: mode == LiquidGlassMode.none
            ? cs.onSurfaceVariant
            : cs.onSurface.withValues(alpha: 0.92),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(ExpressiveTokens.cornerMd),
      child: SizedBox(
        height: 62,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[cs.primary, cs.tertiary, cs.secondary],
                ),
              ),
            ),
            // 硬边色块：用来直观看出背景是否被玻璃模糊。
            Positioned(
              left: 8,
              top: 8,
              child: _Disc(color: cs.surface, size: 20),
            ),
            Positioned(
              left: 34,
              top: 28,
              child: _Disc(color: cs.onSurface, size: 15),
            ),
            Positioned(
              right: 12,
              top: 6,
              child: _Disc(color: cs.inversePrimary, size: 18),
            ),
            Positioned(
              right: 30,
              bottom: 2,
              child: _Disc(color: cs.primaryContainer, size: 14),
            ),
            if (mode == LiquidGlassMode.none)
              Center(
                child: Container(
                  width: 72,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(
                      color: cs.outline.withValues(alpha: 0.5),
                    ),
                  ),
                  child: label,
                ),
              )
            else
              Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: BackdropFilter(
                    key: Key('liquid-glass-blur-${mode.name}'),
                    filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                    child: Container(
                      width: 72,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: <Color>[
                            cs.onSurface.withValues(
                              alpha: mode == LiquidGlassMode.ultra
                                  ? 0.34
                                  : 0.24,
                            ),
                            cs.surface.withValues(alpha: shellAlpha),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: cs.onSurface.withValues(
                            alpha: mode == LiquidGlassMode.ultra
                                ? 0.66
                                : 0.36,
                          ),
                          width: mode == LiquidGlassMode.ultra ? 1.4 : 1,
                        ),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: <Widget>[
                          if (mode == LiquidGlassMode.ultra)
                            Positioned(
                              left: 10,
                              right: 10,
                              top: 4,
                              child: Container(
                                height: 4,
                                decoration: BoxDecoration(
                                  color: cs.onSurface.withValues(alpha: 0.34),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                          label,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (selected)
              Positioned(
                right: 5,
                top: 5,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: cs.primary,
                    shape: BoxShape.circle,
                    border: Border.all(color: cs.onPrimary, width: 1),
                  ),
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: Center(
                      child: Icon(
                        Icons.check_rounded,
                        size: 11,
                        color: cs.onPrimary,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Disc extends StatelessWidget {
  const _Disc({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}
