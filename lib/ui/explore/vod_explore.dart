/// MAZHA 点播源的 Explore 设计层（P5-VOD-EXPLORE-R3 / R4）。
///
/// 设计语言来自 BunPod Explore（M3 Expressive）：沉浸式顶部容器（延伸到
/// 系统状态栏后方）、当前站源切换标题、真实海报叠压扇组、Morph「查看全部」
/// 按钮、双列分类卡片（卡内是分类自己的真实海报扇组）、Morph 链接卡片、
/// 海报墙卡片。所有数据都是 MAZHA 真实业务数据，这里只负责呈现。
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/ui/explore/vod_poster_fan.dart';
import 'package:m3_catvod/ui/expressive/expressive_badge.dart';
import 'package:m3_catvod/ui/expressive/expressive_motion.dart';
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

/// 点播源主页的沉浸式顶部容器（BunPod ExploreInk / ExploreHeader 的 MAZHA 版）。
///
/// * 背景从屏幕最顶端（系统状态栏后方）开始绘制，底部是大圆角；
/// * 不显示搜索栏、不显示返回按钮、不显示国家选择；
/// * 「当前点播源 + 下拉箭头」打开 MAZHA 既有站源选择流程；
/// * 海报扇组只用调用方传入的真实 `home.list` 数据；
/// * 「查看全部」进入当前站源的完整内容列表。
class VodExploreHero extends StatelessWidget {
  const VodExploreHero({
    super.key,
    required this.siteName,
    required this.posters,
    required this.onChangeSource,
    this.onOpenPoster,
    this.onSeeAll,
  });

  final String siteName;
  final List<Vod> posters;
  final VoidCallback onChangeSource;
  final ValueChanged<Vod>? onOpenPoster;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final MediaQueryData media = MediaQuery.of(context);
    final double topInset = media.padding.top;
    final double screenHeight = media.size.height;
    // R4.1：站源名原样展示（不 trim / 不剥离符号），仅在完全空白时显示占位。
    final String name = siteName.trim().isEmpty ? '未选择站源' : siteName;
    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        // 向上铺满同色：滚动过冲（overscroll）时顶部也保持连续，不漏出页面底色。
        Positioned(
          top: -screenHeight,
          left: 0,
          right: 0,
          height: screenHeight + 1,
          child: ExcludeSemantics(
            child: ColoredBox(color: cs.primaryContainer),
          ),
        ),
        Container(
          width: double.infinity,
          padding: EdgeInsets.fromLTRB(24, topInset + 10, 24, 24),
          decoration: BoxDecoration(
            color: cs.primaryContainer,
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(52),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _VodSourceTitle(siteName: name, onTap: onChangeSource),
              const SizedBox(height: 20),
              SizedBox(
                height: 150,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: VodPosterFan(
                      vods: posters,
                      onOpen: onOpenPoster,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              VodExploreSeeAllButton(onTap: onSeeAll),
            ],
          ),
        ),
      ],
    );
  }
}

/// 当前站源名 + 下拉箭头（对标 BunPod ExploreRegionTitle）。
class _VodSourceTitle extends StatelessWidget {
  const _VodSourceTitle({required this.siteName, required this.onTap});

  final String siteName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: '切换点播源：$siteName',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          unawaited(ExpressiveHaptics.press());
          onTap();
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              '当前点播源',
              style: AppTextStyle.subheadline
                  .of(context, emphasized: true)
                  .copyWith(color: cs.onPrimaryContainer),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    siteName,
                    maxLines: 1,
                    style: AppTextStyle.largeTitle
                        .of(context, emphasized: true)
                        .copyWith(
                          color: cs.onPrimaryContainer,
                          letterSpacing: -1,
                        ),
                  ),
                  const SizedBox(width: 8),
                  GlyphIcon(
                    AppGlyphs.chevronDown,
                    size: 30,
                    color: cs.onPrimaryContainer,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 大型横向 Morph「查看全部」按钮（对标 BunPod ExploreSeeAllButton）。
class VodExploreSeeAllButton extends StatelessWidget {
  const VodExploreSeeAllButton({super.key, this.onTap, this.label = '查看全部'});

  final VoidCallback? onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return MotionPressable(
      restRadius: ExpressiveTokens.cornerXxl,
      pressedRadius: ExpressiveTokens.cornerMd,
      color: cs.onPrimaryContainer.withValues(alpha: 0.12),
      enabled: onTap != null,
      onTap: onTap,
      semanticLabel: label,
      child: SizedBox(
        height: 56,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.title3
                    .of(context, emphasized: true)
                    .copyWith(color: cs.onPrimaryContainer),
              ),
            ),
            const SizedBox(width: 8),
            GlyphIcon(
              AppGlyphs.chevronForward,
              size: 20,
              color: cs.onPrimaryContainer,
            ),
          ],
        ),
      ),
    );
  }
}

// ──────────────────────────────────────────────────────── 分类卡片（Expressive）

/// 分类入口卡片（对标 BunPod ExploreCategoryTile）：
/// * 分类名在卡片上方；
/// * 卡片内部是该分类自己的真实海报叠压扇组（`categoryProvider` 第 1 页）；
/// * 独立配色 + 按压 Morph 圆角（28→48）。
///
/// 数据还没到时只显示统一 Expressive 占位，不借别的分类的图片、不造图。
class VodExploreCategoryTile extends ConsumerWidget {
  const VodExploreCategoryTile({
    super.key,
    required this.siteKey,
    required this.category,
    required this.onTap,
  });

  final String siteKey;
  final VodCategory category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final VodExplorePalette palette = vodExplorePaletteOf(cs, category.typeId);
    final String label = category.typeName.trim().isEmpty
        ? category.typeId
        : category.typeName.trim();
    final AsyncValue<CategoryContent> async = ref.watch(
      categoryProvider((siteKey: siteKey, tid: category.typeId, page: 1)),
    );
    final List<Vod> posters = fanVodPosters(
      async.asData?.value.list ?? const <Vod>[],
    );
    return MotionPressable(
      restRadius: ExpressiveTokens.cornerXxl,
      pressedRadius: 48,
      color: palette.container,
      onTap: onTap,
      semanticLabel: '分类 $label',
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                label,
                maxLines: 1,
                style: AppTextStyle.title3
                    .of(context, emphasized: true)
                    .copyWith(color: palette.onContainer),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: VodPosterFan(vods: posters, onOpen: null),
                ),
              ),
            ),
          ],
        ),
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
                      const VodPosterPlaceholder()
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
