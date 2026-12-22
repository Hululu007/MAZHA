import 'dart:math' as math;

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/common/poster_palette.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/theme/appearance_scheme.dart';
import 'package:m3_catvod/theme/dynamic_accent.dart';
import 'package:m3_catvod/theme/theme_style.dart';
import 'package:m3_catvod/ui/expressive/expressive_motion.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring_profile.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/shape.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:m3_catvod/ui/typography.dart';

/// ImageToolbox「Simple variants」式的配色方案选择条。
///
/// 横向滚动的一排 60dp 三色拼块（上 primary / 左下 tertiary / 右下 secondary），
/// 外圈是星形底托 + 描边，内层圆裁切；选中项叠加反色圆 + 勾选图标。
/// 左右各 8dp 渐隐边提示「可横向滚动」，单元间距 4dp。
/// 点按立即写入 [appearanceProvider]（选中即生效），不再走弹出菜单。
class ColorStyleVariants extends ConsumerWidget {
  const ColorStyleVariants({super.key});

  static const double cellSize = 60;
  static const double cellSpacing = 4;
  static const double edgeFade = 8;
  static const double horizontalPadding = 16;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppearanceSettings settings = ref.watch(appearanceProvider);
    final Color? accent = ref.watch(systemAccentProvider).value;
    final Brightness brightness = Theme.of(context).brightness;
    // 与 app.dart 相同的动态色来源：系统动态色 + 海报取色，逐变体只替换
    // ColorStyle 这一个自由度，其余外观设置（Emoji 主色 / 对比度 / 反色 /
    // AMOLED / 动态色…）全部沿用当前 settings。
    return DynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
        return ValueListenableBuilder<Color?>(
          valueListenable: PosterPalette.monetSeed,
          builder: (BuildContext context, Color? imageSeed, Widget? child) {
            final ColorScheme? dynamicBase = brightness == Brightness.dark
                ? darkDynamic
                : lightDynamic;
            return _buildStrip(
              context,
              ref,
              settings: settings,
              brightness: brightness,
              accent: accent,
              imageSeed: imageSeed,
              dynamicBase: dynamicBase,
            );
          },
        );
      },
    );
  }

  Widget _buildStrip(
    BuildContext context,
    WidgetRef ref, {
    required AppearanceSettings settings,
    required Brightness brightness,
    required Color? accent,
    required Color? imageSeed,
    required ColorScheme? dynamicBase,
  }) {
    final notifier = ref.read(appearanceProvider.notifier);
    final ColorScheme cs = Theme.of(context).colorScheme;
    final Color edgeColor = SurfaceLevel.card.colorOf(cs);
    const List<ColorStyle> styles = ColorStyle.values;
    ColorScheme schemeFor(ColorStyle style) => resolveAppearanceScheme(
      settings.copyWith(colorStyle: style),
      brightness: brightness,
      accent: accent,
      imageSeed: imageSeed,
      dynamicBase: dynamicBase,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          '简单变体',
          textAlign: TextAlign.center,
          style: AppTextStyle.headline.of(context, emphasized: true),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: cellSize,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: horizontalPadding,
                ),
                child: Row(
                  children: <Widget>[
                    for (var i = 0; i < styles.length; i++) ...<Widget>[
                      if (i > 0) const SizedBox(width: cellSpacing),
                      ColorStylePreview(
                        key: ValueKey<String>(
                          'color-style-variant-${styles[i].name}',
                        ),
                        style: styles[i],
                        scheme: schemeFor(styles[i]),
                        selected: settings.colorStyle == styles[i],
                        onTap: () {
                          if (settings.colorStyle == styles[i]) return;
                          ExpressiveHaptics.selection();
                          notifier.setColorStyle(styles[i]);
                        },
                      ),
                    ],
                  ],
                ),
              ),
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: _EdgeFade(color: edgeColor, fromLeft: true),
                ),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: _EdgeFade(color: edgeColor, fromLeft: false),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 单个配色方案预览单元（60×60dp）。
class ColorStylePreview extends StatelessWidget {
  const ColorStylePreview({
    super.key,
    required this.style,
    required this.scheme,
    required this.selected,
    required this.onTap,
  });

  final ColorStyle style;
  final ColorScheme scheme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool reduce = ExpressiveSpringProfile.reduceMotionOf(context);
    final Color primary = scheme.primary;
    final bool darkPrimary = primary.computeLuminance() < 0.3;
    final Color inverse = Color.lerp(
      primary,
      darkPrimary ? Colors.white : Colors.black,
      darkPrimary ? 0.8 : 0.5,
    )!;
    final Widget marker = selected
        ? Stack(
            alignment: Alignment.center,
            children: <Widget>[
              Container(
                width: 54 * 5 / 9,
                height: 54 * 5 / 9,
                decoration: BoxDecoration(color: inverse, shape: BoxShape.circle),
              ),
              GlyphIcon(AppGlyphs.check, size: 54 / 3, color: primary),
            ],
          )
        : const SizedBox.shrink();
    return Semantics(
      button: true,
      selected: selected,
      label: style.label,
      child: MotionPressable(
        onTap: onTap,
        haptic: false,
        restRadius: AppCorner.xxl,
        pressedRadius: AppCorner.xl,
        semanticLabel: style.label,
        child: SizedBox(
          width: ColorStyleVariants.cellSize,
          height: ColorStyleVariants.cellSize,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              CustomPaint(
                painter: _StarSurfacePainter(
                  fill: scheme.surfaceContainerHighest.withValues(alpha: 0.8),
                  stroke: scheme.outlineVariant.withValues(alpha: 0.2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(3),
                child: ClipPath(
                  clipper: const _StarClipper(),
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: scheme.surfaceContainerHighest),
                    child: ClipOval(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Expanded(
                            child: ColoredBox(color: scheme.primary),
                          ),
                          Expanded(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                Expanded(
                                  child: ColoredBox(color: scheme.tertiary),
                                ),
                                Expanded(
                                  child: ColoredBox(color: scheme.secondary),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // 选中标记叠加在内圆之上。
              Positioned.fill(
                child: IgnorePointer(
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: AnimatedSwitcher(
                      duration: reduce
                          ? Duration.zero
                          : ExpressiveTokens.durationInstant,
                      child: Center(
                        key: ValueKey<bool>(selected),
                        child: marker,
                      ),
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

class _EdgeFade extends StatelessWidget {
  const _EdgeFade({required this.color, required this.fromLeft});

  final Color color;
  final bool fromLeft;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: ColorStyleVariants.edgeFade,
      height: ColorStyleVariants.cellSize + 4,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: fromLeft ? Alignment.centerLeft : Alignment.centerRight,
            end: fromLeft ? Alignment.centerRight : Alignment.centerLeft,
            colors: <Color>[color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
}

class _StarSurfacePainter extends CustomPainter {
  const _StarSurfacePainter({required this.fill, required this.stroke});

  final Color fill;
  final Color stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final Path path = _materialStarPath(size);
    canvas.drawPath(path, Paint()..color = fill);
    if (stroke.a > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..color = stroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _StarSurfacePainter oldDelegate) =>
      oldDelegate.fill != fill || oldDelegate.stroke != stroke;
}

class _StarClipper extends CustomClipper<Path> {
  const _StarClipper();

  @override
  Path getClip(Size size) => _materialStarPath(size);

  @override
  bool shouldReclip(covariant _StarClipper oldClipper) => false;
}

/// 移植自 ImageToolbox `MaterialStarShape`（圆润星形）的原始三次贝塞尔路径。
Path _materialStarPath(Size size) {
  const double base = 865.0807;
  final double s = math.min(size.width, size.height) / base;
  final double ox = (size.width - base * s) / 2;
  final double oy = (size.height - base * s) / 2;
  Offset p(double x, double y) => Offset(ox + x * s, oy + y * s);
  final Path path = Path();
  void moveTo(double x, double y) {
    final Offset o = p(x, y);
    path.moveTo(o.dx, o.dy);
  }

  void lineTo(double x, double y) {
    final Offset o = p(x, y);
    path.lineTo(o.dx, o.dy);
  }

  void cubicTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
  ) {
    final Offset a = p(x1, y1);
    final Offset b = p(x2, y2);
    final Offset c = p(x3, y3);
    path.cubicTo(a.dx, a.dy, b.dx, b.dy, c.dx, c.dy);
  }

  moveTo(403.3913, 8.7356);
  cubicTo(421.0787, -2.9119, 444.002, -2.9119, 461.6894, 8.7356);
  lineTo(518.743, 46.3066);
  cubicTo(528.2839, 52.5895, 539.5995, 55.6215, 551.0036, 54.9508);
  lineTo(619.1989, 50.9402);
  cubicTo(640.3404, 49.6968, 660.1926, 61.1585, 669.6865, 80.0892);
  lineTo(700.3109, 141.1534);
  cubicTo(705.4321, 151.365, 713.7157, 159.6486, 723.9273, 164.7699);
  lineTo(784.9915, 195.3942);
  cubicTo(803.9222, 204.8881, 815.3839, 224.7403, 814.1406, 245.8818);
  lineTo(810.1299, 314.0771);
  cubicTo(809.4593, 325.4812, 812.4913, 336.7969, 818.7742, 346.3378);
  lineTo(856.3451, 403.3913);
  cubicTo(867.9926, 421.0787, 867.9927, 444.002, 856.3452, 461.6894);
  lineTo(818.7742, 518.743);
  cubicTo(812.4913, 528.2839, 809.4593, 539.5995, 810.1299, 551.0036);
  lineTo(814.1406, 619.1989);
  cubicTo(815.3839, 640.3404, 803.9223, 660.1926, 784.9916, 669.6865);
  lineTo(723.9274, 700.3109);
  cubicTo(713.7158, 705.4321, 705.4321, 713.7157, 700.3109, 723.9273);
  lineTo(669.6866, 784.9915);
  cubicTo(660.1926, 803.9222, 640.3404, 815.3839, 619.1989, 814.1406);
  lineTo(551.0036, 810.1299);
  cubicTo(539.5995, 809.4593, 528.2839, 812.4913, 518.743, 818.7742);
  lineTo(461.6894, 856.3451);
  cubicTo(444.0021, 867.9926, 421.0787, 867.9927, 403.3914, 856.3452);
  lineTo(346.3378, 818.7742);
  cubicTo(336.7969, 812.4913, 325.4812, 809.4593, 314.0771, 810.1299);
  lineTo(245.8818, 814.1406);
  cubicTo(224.7404, 815.3839, 204.8882, 803.9223, 195.3942, 784.9916);
  lineTo(164.7699, 723.9274);
  cubicTo(159.6486, 713.7158, 151.365, 705.4321, 141.1534, 700.3109);
  lineTo(80.0892, 669.6866);
  cubicTo(61.1585, 660.1926, 49.6968, 640.3404, 50.9402, 619.199);
  lineTo(54.9508, 551.0036);
  cubicTo(55.6215, 539.5995, 52.5895, 528.2839, 46.3066, 518.743);
  lineTo(8.7356, 461.6894);
  cubicTo(-2.9119, 444.0021, -2.9119, 421.0787, 8.7356, 403.3914);
  lineTo(46.3066, 346.3378);
  cubicTo(52.5895, 336.7969, 55.6215, 325.4813, 54.9508, 314.0771);
  lineTo(50.9402, 245.8818);
  cubicTo(49.6968, 224.7404, 61.1585, 204.8882, 80.0892, 195.3942);
  lineTo(141.1534, 164.7699);
  cubicTo(151.365, 159.6486, 159.6486, 151.365, 164.7699, 141.1534);
  lineTo(195.3942, 80.0892);
  cubicTo(204.8882, 61.1585, 224.7403, 49.6968, 245.8818, 50.9402);
  lineTo(314.0771, 54.9508);
  cubicTo(325.4813, 55.6215, 336.7969, 52.5895, 346.3378, 46.3066);
  lineTo(403.3913, 8.7356);
  path.close();
  return path;
}
