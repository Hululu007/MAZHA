/// MAZHA 点播源的 Explore 设计层（P5-VOD-EXPLORE-R3）。
///
/// 设计语言来自 BunPod Explore（M3 Expressive）：沉浸式顶部容器、分类卡片
/// （独立配色 + 异形装饰 + 按压形态变化）、Morph 链接卡片、海报墙卡片。
/// 所有数据都是 MAZHA 真实业务数据，这里只负责呈现。
library;

import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/ui/expressive/expressive_badge.dart';
import 'package:m3_catvod/ui/expressive/expressive_buttons.dart';
import 'package:m3_catvod/ui/expressive/expressive_motion.dart';
import 'package:m3_catvod/ui/expressive/expressive_shape.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:m3_catvod/ui/typography.dart';
import 'package:m3_catvod/ui/widgets/vod_image.dart';

// ────────────────────────────────────────────────────────────── 分类配色

/// 分类卡片的独立配色（每类一色，深浅主题各自取合适亮度，保证文字可读）。
class VodExplorePalette {
  const VodExplorePalette({
    required this.container,
    required this.onContainer,
    required this.accent,
  });

  final Color container;
  final Color onContainer;
  final Color accent;
}

int _seedOf(String key) {
  int h = 2166136261;
  for (final int code in key.codeUnits) {
    h ^= code;
    h = (h * 16777619) & 0x7fffffff;
  }
  return h;
}

/// 由分类 id 派生稳定配色：色相 = FNV 散列，亮度按当前主题明暗。
VodExplorePalette vodExplorePaletteOf(ColorScheme cs, String key) {
  final int seed = _seedOf(key);
  final double hue = (seed % 360).toDouble();
  final bool dark = cs.brightness == Brightness.dark;
  final Color container = HSLColor.fromAHSL(
    1,
    hue,
    dark ? 0.42 : 0.52,
    dark ? 0.26 : 0.88,
  ).toColor();
  final Color onContainer = HSLColor.fromAHSL(
    1,
    hue,
    dark ? 0.55 : 0.55,
    dark ? 0.88 : 0.20,
  ).toColor();
  final Color accent = HSLColor.fromAHSL(
    1,
    hue,
    0.60,
    dark ? 0.72 : 0.42,
  ).toColor();
  return VodExplorePalette(
    container: container,
    onContainer: onContainer,
    accent: accent,
  );
}

// ────────────────────────────────────────────────────────────── 顶部容器

/// 点播源主页的沉浸式顶部（圆角底、无返回键、无搜索栏）。
///
/// 「站源」与「分类」两个统计 pill 展示当前业务上下文对应的真实站源数据。
class VodExploreHeader extends StatelessWidget {
  const VodExploreHeader({
    super.key,
    required this.siteName,
    required this.siteCount,
    required this.categoryCount,
    required this.onChangeSource,
  });

  final String siteName;
  final int siteCount;
  final int categoryCount;
  final VoidCallback onChangeSource;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: const BorderRadius.vertical(
          bottom: Radius.circular(42),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '点播源',
                      style: AppTextStyle.caption1.of(context).copyWith(
                        color: cs.primary,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      siteName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.pageTitle.of(context, emphasized: true),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ExpressiveButton(
                variant: ExpressiveButtonVariant.tonal,
                size: ExpressiveButtonSize.small,
                label: '换源',
                icon: const GlyphIcon(AppGlyphs.swap, size: 16),
                onPressed: onChangeSource,
                tooltip: '切换点播源',
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _VodExploreStat(label: '$siteCount 个站源', icon: AppGlyphs.devices),
              _VodExploreStat(
                label: '$categoryCount 个分类',
                icon: AppGlyphs.listAdd,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VodExploreStat extends StatelessWidget {
  const _VodExploreStat({required this.label, required this.icon});

  final String label;
  final Glyph icon;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: cs.secondaryContainer,
        shape: ExpressiveShapes.pillBorder(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GlyphIcon(icon, size: 14, color: cs.onSecondaryContainer),
            const SizedBox(width: 4),
            Text(
              label,
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: cs.onSecondaryContainer),
            ),
          ],
        ),
      ),
    );
  }
}

// ──────────────────────────────────────────────────────── 分类卡片（Expressive）

/// 分类入口卡片：独立配色 + 异形装饰 + 按压 Morph 圆角（28→48）。
class VodExploreCategoryTile extends StatelessWidget {
  const VodExploreCategoryTile({
    super.key,
    required this.category,
    required this.onTap,
  });

  final VodCategory category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final VodExplorePalette palette = vodExplorePaletteOf(cs, category.typeId);
    final int seed = _seedOf(category.typeId);
    final ExpressivePolygon shape = ExpressiveShapes.of(seed);
    final String label = category.typeName.trim().isEmpty
        ? category.typeId
        : category.typeName.trim();
    return MotionPressable(
      restRadius: ExpressiveTokens.cornerXxl,
      pressedRadius: 48,
      color: palette.container,
      onTap: onTap,
      semanticLabel: '分类 $label',
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          PositionedDirectional(
            end: -26,
            top: -28,
            child: ExcludeSemantics(
              child: Transform.rotate(
                angle: (seed % 7) * 0.14,
                child: SizedBox(
                  width: 108,
                  height: 108,
                  child: ClipPath(
                    clipper: ShapeBorderClipper(
                      shape: ExpressiveShapes.borderOf(shape),
                    ),
                    child: ColoredBox(color: palette.accent.withValues(alpha: 0.28)),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.title3
                      .of(context, emphasized: true)
                      .copyWith(color: palette.onContainer),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ────────────────────────────────────────────────────────── 链接卡片（Morph）

/// 点播源地址匹配结果卡片（BunPod ExploreLinkCard 的 MAZHA 版本）。
///
/// 四态（已有点播源 / 可添加点播源 / 无效地址 / 无法识别的地址）共用此卡片。
class VodLinkCard extends StatelessWidget {
  const VodLinkCard({
    super.key,
    required this.title,
    required this.message,
    this.actionLabel = '',
    this.onAction,
    this.icon,
    this.isError = false,
  });

  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback? onAction;
  final Glyph? icon;

  /// 错误/无效态用 errorContainer 底色，其余走 tertiaryContainer。
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final Color container = isError ? cs.errorContainer : cs.tertiaryContainer;
    final Color onContainer = isError ? cs.onErrorContainer : cs.onTertiaryContainer;
    final Glyph glyph = icon ??
        (isError
            ? AppGlyphs.warning
            : onAction != null
            ? AppGlyphs.addCircle
            : AppGlyphs.link);
    return MotionPressable(
      restRadius: ExpressiveTokens.cornerXxl,
      pressedRadius: 16,
      color: container,
      onTap: onAction,
      semanticLabel: '$title，$message',
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            DecoratedBox(
              decoration: ShapeDecoration(
                color: onContainer.withValues(alpha: 0.14),
                shape: ExpressiveShape.squircle(20),
              ),
              child: SizedBox(
                width: 48,
                height: 48,
                child: Center(
                  child: GlyphIcon(glyph, size: 24, color: onContainer),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: AppTextStyle.headline
                        .of(context, emphasized: true)
                        .copyWith(color: onContainer),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    message,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.body
                        .of(context)
                        .copyWith(color: onContainer),
                  ),
                ],
              ),
            ),
            if (actionLabel.isNotEmpty) ...[
              const SizedBox(width: 12),
              Text(
                actionLabel,
                style: AppTextStyle.footnote
                    .of(context, emphasized: true)
                    .copyWith(color: onContainer),
              ),
              const SizedBox(width: 2),
              GlyphIcon(AppGlyphs.chevronForward, size: 16, color: onContainer),
            ],
          ],
        ),
      ),
    );
  }
}

// ────────────────────────────────────────────────────────── 海报墙卡片

/// 分类海报墙卡片：真实海报（无海报 → 统一 Expressive 占位）+ 备注角标 +
/// 片名 + 源信息。
class VodPosterWallCard extends StatelessWidget {
  const VodPosterWallCard({
    super.key,
    required this.vod,
    required this.siteName,
    required this.onTap,
    this.showSource = true,
  });

  final Vod vod;
  final String siteName;
  final VoidCallback onTap;
  final bool showSource;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final String remarks = vod.vodRemarks.trim();
    final bool hasRemarks =
        remarks.isNotEmpty && remarks != '0' && remarks != '0.0';
    final String name = vod.vodName.trim().isEmpty ? '未命名' : vod.vodName.trim();
    return MotionPressable(
      restRadius: ExpressiveTokens.cornerMd,
      pressedRadius: 24,
      color: SurfaceLevel.card.colorOf(cs),
      onTap: onTap,
      semanticLabel: name,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(ExpressiveTokens.cornerLg),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (vod.vodPic.trim().isEmpty)
                      const _VodPosterPlaceholder()
                    else
                      VodImage(url: vod.vodPic),
                    if (hasRemarks)
                      PositionedDirectional(
                        start: 6,
                        bottom: 6,
                        child: ExpressiveBadge(
                          label: remarks,
                          tone: ExpressiveBadgeTone.inverse,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.footnote.of(context, emphasized: true),
              ),
            ),
            if (showSource && siteName.isNotEmpty) ...[
              const SizedBox(height: 2),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text(
                  siteName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.caption2
                      .of(context)
                      .copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 无海报时的统一 Expressive 占位（形状 = 封面律 clover4Leaf，不伪造图片）。
class _VodPosterPlaceholder extends StatelessWidget {
  const _VodPosterPlaceholder();

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: cs.surfaceContainerHighest,
        shape: ExpressiveShapes.borderOf(ExpressiveShapes.cover),
      ),
      child: Center(
        child: GlyphIcon(
          AppGlyphs.photos,
          size: 26,
          color: cs.onSurfaceVariant.withValues(alpha: 0.6),
        ),
      ),
    );
  }
}
