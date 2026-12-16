/// MAZHA 点播源的 Explore 设计层（P5-VOD-EXPLORE-R3 / R4）。
///
/// 设计语言来自 BunPod Explore（M3 Expressive）：沉浸式顶部容器（延伸到
/// 系统状态栏后方）、当前站源切换标题、真实海报叠压扇组、Morph「查看全部」
/// 按钮、双列分类卡片（卡内是分类自己的真实海报扇组）、Morph 链接卡片、
/// 海报墙卡片。所有数据都是 MAZHA 真实业务数据，这里只负责呈现。
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/ui/explore/vod_poster_fan.dart';
import 'package:m3_catvod/ui/expressive/expressive_badge.dart';
import 'package:m3_catvod/ui/expressive/expressive_motion.dart';
import 'package:m3_catvod/ui/expressive/expressive_shape.dart';
import 'package:m3_catvod/ui/expressive/expressive_spring_profile.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:m3_catvod/ui/system_overlay.dart';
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

// ─────────────────────────────────────────────── 首页顶部容器动态配色（R4.2）

/// 主题色相偏移（从设计系统 theme hue 派生，不引入完全随机的 RGB）。
const List<double> _kHeroHueOffsets = <double>[
  0,
  0.11,
  0.23,
  0.37,
  0.53,
  0.67,
  0.83,
];

/// 站源 → 顶部容器色索引的稳定记忆（按明暗主题分开存）。
///
/// * 同一站源在页面重建 / 滚动 / 返回时保持已选颜色，绝不每次 build 随机；
/// * 连续切换站源时避免与上一个选中项相同；
/// * 从主题色板的固定候选集中选择（colorScheme 容器色 + 由 primary 色相派生的
///   若干深浅主题各自的容器色），保证对比度与主题一致性。
class VodHeroColorStore {
  VodHeroColorStore._();

  static final Map<String, int> _picked = <String, int>{};
  static final Map<Brightness, int> _last = <Brightness, int>{};
  static final math.Random _random = math.Random();

  static int pick({
    required String key,
    required Brightness brightness,
    required int count,
  }) {
    if (count <= 0) {
      return 0;
    }
    final String mapKey = '${brightness.name}:$key';
    final int? existing = _picked[mapKey];
    if (existing != null && existing < count) {
      return existing;
    }
    int next = _random.nextInt(count);
    if (count > 1 && _last[brightness] == next) {
      // 与上一个站源不同：在其余候选里随机挑一个。
      next = (next + 1 + _random.nextInt(count - 1)) % count;
    }
    _picked[mapKey] = next;
    _last[brightness] = next;
    return next;
  }

  /// 测试用：清空已选记忆，让每次测试从确定状态开始。
  static void resetForTest() {
    _picked.clear();
    _last.clear();
  }
}

List<VodExplorePalette> _heroCandidates(ColorScheme cs) {
  final bool dark = cs.brightness == Brightness.dark;
  final double baseHue = HSLColor.fromColor(cs.primary).hue;
  final List<VodExplorePalette> list = <VodExplorePalette>[
    VodExplorePalette(
      container: cs.primaryContainer,
      onContainer: cs.onPrimaryContainer,
      accent: cs.primary,
    ),
    VodExplorePalette(
      container: cs.secondaryContainer,
      onContainer: cs.onSecondaryContainer,
      accent: cs.secondary,
    ),
    VodExplorePalette(
      container: cs.tertiaryContainer,
      onContainer: cs.onTertiaryContainer,
      accent: cs.tertiary,
    ),
  ];
  for (final double offset in _kHeroHueOffsets) {
    final double hue = (baseHue + offset * 360) % 360;
    list.add(
      VodExplorePalette(
        container: HSLColor.fromAHSL(
          1,
          hue,
          dark ? 0.42 : 0.52,
          dark ? 0.26 : 0.88,
        ).toColor(),
        onContainer: HSLColor.fromAHSL(
          1,
          hue,
          0.55,
          dark ? 0.88 : 0.20,
        ).toColor(),
        accent: HSLColor.fromAHSL(
          1,
          hue,
          0.60,
          dark ? 0.72 : 0.42,
        ).toColor(),
      ),
    );
  }
  return list;
}

/// 首页顶部沉浸容器的动态配色：按站源 key 与当前明暗主题从主题色板中选一个。
VodExplorePalette vodHeroPaletteOf(ColorScheme cs, String key) {
  final List<VodExplorePalette> candidates = _heroCandidates(cs);
  final int index = VodHeroColorStore.pick(
    key: key,
    brightness: cs.brightness,
    count: candidates.length,
  );
  return candidates[index];
}

class _VodHeroPaletteTween extends Tween<VodExplorePalette> {
  _VodHeroPaletteTween({super.end});

  @override
  VodExplorePalette lerp(double t) {
    final VodExplorePalette a = begin!;
    final VodExplorePalette b = end!;
    return VodExplorePalette(
      container: Color.lerp(a.container, b.container, t)!,
      onContainer: Color.lerp(a.onContainer, b.onContainer, t)!,
      accent: Color.lerp(a.accent, b.accent, t)!,
    );
  }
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
    this.siteKey,
    required this.siteName,
    required this.posters,
    required this.onChangeSource,
    this.onOpenPoster,
    this.onSeeAll,
  });

  /// 当前站源 key（用于按站源选择顶部容器色）；缺省回退到站源名。
  final String? siteKey;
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
    final bool reduce = ExpressiveSpringProfile.reduceMotionOf(context);
    // R4.1：站源名原样展示（不 trim / 不剥离符号），仅在完全空白时显示占位。
    final String name = siteName.trim().isEmpty ? '未选择站源' : siteName;
    final String colorKey = (siteKey ?? '').trim().isNotEmpty
        ? siteKey!
        : (siteName.trim().isEmpty ? '__none__' : siteName.trim());
    final VodExplorePalette target = vodHeroPaletteOf(cs, colorKey);
    return TweenAnimationBuilder<VodExplorePalette>(
      tween: _VodHeroPaletteTween(end: target),
      duration: reduce ? Duration.zero : ExpressiveTokens.durationTransition,
      curve: AppMotionCurves.morph,
      builder: (BuildContext context, VodExplorePalette palette, _) {
        return MazhaSystemOverlayRegion(
          surface: palette.container,
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              // 向上铺满同色：滚动过冲（overscroll）时顶部也保持连续，不漏出页面底色。
              Positioned(
                top: -screenHeight,
                left: 0,
                right: 0,
                height: screenHeight + 1,
                child: ExcludeSemantics(
                  child: ColoredBox(color: palette.container),
                ),
              ),
              Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(24, topInset + 10, 24, 24),
                decoration: BoxDecoration(
                  color: palette.container,
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(52),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    _VodSourceTitle(
                      siteName: name,
                      foreground: palette.onContainer,
                      onTap: onChangeSource,
                    ),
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
                    VodExploreSeeAllButton(
                      onTap: onSeeAll,
                      foreground: palette.onContainer,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ───────────────────────────────────────────── 首页可收缩顶栏（R4.3）

/// 首页顶栏展开总高（不含状态栏 inset）。
const double kVodExploreHeaderExpanded = 368;

/// 收缩后的紧凑顶栏高度（不含状态栏 inset）。
const double kVodExploreHeaderCompact = 56;

/// 点播源首页的沉浸式可收缩顶栏（P5 VOD Explore R4.3）。
///
/// 与分类页同一套交互规则：初始展开 → 上滚逐渐收缩 → 收缩后紧凑顶栏固定在
/// 顶部（保留站源标题 + 查看全部入口）→ 下滚平滑恢复。用 `SliverPersistentHeader`
/// 直接按 `shrinkOffset` 连续驱动，不重建页面；背景始终覆盖状态栏区域。
class VodExploreHeaderSliver extends StatelessWidget {
  const VodExploreHeaderSliver({
    super.key,
    this.siteKey,
    required this.siteName,
    required this.posters,
    required this.onChangeSource,
    this.onOpenPoster,
    this.onSeeAll,
  });

  final String? siteKey;
  final String siteName;
  final List<Vod> posters;
  final VoidCallback onChangeSource;
  final ValueChanged<Vod>? onOpenPoster;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final MediaQueryData media = MediaQuery.of(context);
    final bool reduce = ExpressiveSpringProfile.reduceMotionOf(context);
    // R4.1：站源名原样展示（不 trim / 不剥离符号），仅在完全空白时显示占位。
    final String name = siteName.trim().isEmpty ? '未选择站源' : siteName;
    final String colorKey = (siteKey ?? '').trim().isNotEmpty
        ? siteKey!
        : (siteName.trim().isEmpty ? '__none__' : siteName.trim());
    final VodExplorePalette target = vodHeroPaletteOf(cs, colorKey);
    return SliverPersistentHeader(
      pinned: true,
      delegate: _VodExploreHeaderDelegate(
        topInset: media.padding.top,
        target: target,
        reduceMotion: reduce,
        siteName: name,
        posters: posters,
        heroTagPrefix: 'vod-hero-$colorKey',
        onChangeSource: onChangeSource,
        onOpenPoster: onOpenPoster,
        onSeeAll: onSeeAll,
      ),
    );
  }
}

class _VodExploreHeaderDelegate extends SliverPersistentHeaderDelegate {
  _VodExploreHeaderDelegate({
    required this.topInset,
    required this.target,
    required this.reduceMotion,
    required this.siteName,
    required this.posters,
    required this.heroTagPrefix,
    required this.onChangeSource,
    required this.onOpenPoster,
    required this.onSeeAll,
  });

  final double topInset;
  final VodExplorePalette target;
  final bool reduceMotion;
  final String siteName;
  final List<Vod> posters;
  final String heroTagPrefix;
  final VoidCallback onChangeSource;
  final ValueChanged<Vod>? onOpenPoster;
  final VoidCallback? onSeeAll;

  @override
  double get maxExtent => topInset + kVodExploreHeaderExpanded;

  @override
  double get minExtent => topInset + kVodExploreHeaderCompact;

  @override
  bool shouldRebuild(covariant _VodExploreHeaderDelegate old) {
    return old.topInset != topInset ||
        old.target.container != target.container ||
        old.reduceMotion != reduceMotion ||
        old.siteName != siteName ||
        old.posters != posters ||
        old.heroTagPrefix != heroTagPrefix ||
        old.onChangeSource != onChangeSource ||
        old.onOpenPoster != onOpenPoster ||
        old.onSeeAll != onSeeAll;
  }

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    final double extent = (maxExtent - shrinkOffset).clamp(minExtent, maxExtent);
    final double delta = maxExtent - minExtent;
    final double t = delta <= 0
        ? 0.0
        : (shrinkOffset / delta).clamp(0.0, 1.0);
    return TweenAnimationBuilder<VodExplorePalette>(
      tween: _VodHeroPaletteTween(end: target),
      duration: reduceMotion
          ? Duration.zero
          : ExpressiveTokens.durationTransition,
      curve: AppMotionCurves.morph,
      builder: (BuildContext context, VodExplorePalette palette, _) {
        final Color fg = palette.onContainer;
        final double radius = 52 - 16 * t;
        final double expandedOpacity = (1 - t / 0.7).clamp(0.0, 1.0);
        final double compactOpacity = ((t - 0.6) / 0.4).clamp(0.0, 1.0);
        return SizedBox(
          height: extent,
          child: MazhaSystemOverlayRegion(
            surface: palette.container,
            child: ClipRRect(
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(radius),
              ),
              child: ColoredBox(
                color: palette.container,
                child: Stack(
                  clipBehavior: Clip.hardEdge,
                  children: <Widget>[
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: topInset + kVodExploreHeaderExpanded,
                      child: IgnorePointer(
                        ignoring: t > 0.7,
                        child: Opacity(
                          opacity: expandedOpacity,
                          child: Transform.translate(
                            offset: Offset(0, -20 * t),
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                24,
                                topInset + 10,
                                24,
                                24,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  SizedBox(
                                    height: 76,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      child: _VodSourceTitle(
                                        siteName: siteName,
                                        foreground: fg,
                                        onTap: onChangeSource,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 20),
                                  SizedBox(
                                    height: 150,
                                    child: Center(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: VodPosterFan(
                                          vods: posters,
                                          onOpen: onOpenPoster,
                                          heroTagPrefix: heroTagPrefix,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 24),
                                  VodExploreSeeAllButton(
                                    onTap: onSeeAll,
                                    foreground: fg,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: topInset,
                      left: 0,
                      right: 0,
                      height: kVodExploreHeaderCompact,
                      child: IgnorePointer(
                        ignoring: t < 0.6,
                        child: Opacity(
                          opacity: compactOpacity,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
                            child: Row(
                              children: <Widget>[
                                Expanded(
                                  child: Semantics(
                                    button: true,
                                    label: '切换点播源：$siteName',
                                    excludeSemantics: true,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () {
                                        unawaited(ExpressiveHaptics.press());
                                        onChangeSource();
                                      },
                                      child: SizedBox(
                                        height: kVodExploreHeaderCompact,
                                        child: Align(
                                          alignment: AlignmentDirectional
                                              .centerStart,
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment: AlignmentDirectional
                                                .centerStart,
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: <Widget>[
                                                Text(
                                                  siteName,
                                                  maxLines: 1,
                                                  style: AppTextStyle.title3
                                                      .of(
                                                        context,
                                                        emphasized: true,
                                                      )
                                                      .copyWith(color: fg),
                                                ),
                                                const SizedBox(width: 4),
                                                GlyphIcon(
                                                  AppGlyphs.chevronDown,
                                                  size: 20,
                                                  color: fg,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                if (onSeeAll != null)
                                  Semantics(
                                    button: true,
                                    label: '查看全部',
                                    excludeSemantics: true,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () {
                                        unawaited(ExpressiveHaptics.press());
                                        onSeeAll!();
                                      },
                                      child: SizedBox(
                                        height: kVodExploreHeaderCompact,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: <Widget>[
                                              Text(
                                                '全部',
                                                style: AppTextStyle.caption1
                                                    .of(
                                                      context,
                                                      emphasized: true,
                                                    )
                                                    .copyWith(color: fg),
                                              ),
                                              const SizedBox(width: 2),
                                              GlyphIcon(
                                                AppGlyphs.chevronForward,
                                                size: 16,
                                                color: fg,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// R4.3 通用影视海报墙 Sliver（分类页与查看全部共用）。
///
/// 列数/卡片宽度由可用宽度决定（`SliverGridDelegateWithMaxCrossAxisExtent`），
/// 不写死列数；海报为卡片主体，标题等信息不挤压海报。
class VodPosterWallSliver extends StatelessWidget {
  const VodPosterWallSliver({
    super.key,
    required this.vods,
    required this.siteName,
    required this.onTap,
    this.showSource = false,
    this.padding = EdgeInsets.zero,
  });

  final List<Vod> vods;
  final String siteName;
  final ValueChanged<Vod> onTap;
  final bool showSource;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: padding,
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 148,
          mainAxisSpacing: 16,
          crossAxisSpacing: 12,
          childAspectRatio: 0.54,
        ),
        delegate: SliverChildBuilderDelegate(
          (BuildContext context, int index) => VodPosterWallCard(
            vod: vods[index],
            siteName: siteName,
            showSource: showSource,
            onTap: () => onTap(vods[index]),
          ),
          childCount: vods.length,
        ),
      ),
    );
  }
}

/// 当前站源名 + 下拉箭头（对标 BunPod ExploreRegionTitle）。
class _VodSourceTitle extends StatelessWidget {
  const _VodSourceTitle({
    required this.siteName,
    required this.foreground,
    required this.onTap,
  });

  final String siteName;
  final Color foreground;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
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
                  .copyWith(color: foreground),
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
                        .copyWith(color: foreground, letterSpacing: -1),
                  ),
                  const SizedBox(width: 8),
                  GlyphIcon(
                    AppGlyphs.chevronDown,
                    size: 30,
                    color: foreground,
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
  const VodExploreSeeAllButton({
    super.key,
    this.onTap,
    this.label = '查看全部',
    this.foreground,
  });

  final VoidCallback? onTap;
  final String label;

  /// 前景色（与 hero 容器动态色对比）；缺省用 colorScheme.onPrimaryContainer。
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final Color fg = foreground ?? cs.onPrimaryContainer;
    return MotionPressable(
      restRadius: ExpressiveTokens.cornerXxl,
      pressedRadius: ExpressiveTokens.cornerMd,
      color: fg.withValues(alpha: 0.12),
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
                    .copyWith(color: fg),
              ),
            ),
            const SizedBox(width: 8),
            GlyphIcon(AppGlyphs.chevronForward, size: 20, color: fg),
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
                  child: VodPosterFan(
                    vods: posters,
                    onOpen: null,
                    heroTagPrefix: 'vod-cat-$siteKey-${category.typeId}',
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

// ──────────────────────────────────────────────── 分类排行列表行（R4.2）

/// 分类页排行式列表项（对标 BunPod ExploreChartTile）：
/// 序号 + clover 异形真实海报 + 片名 + 副标题；整行独立圆角容器 + 按压 Morph。
class VodExploreRankTile extends StatelessWidget {
  const VodExploreRankTile({
    super.key,
    required this.rank,
    required this.vod,
    required this.siteName,
    required this.onTap,
  });

  final int rank;
  final Vod vod;
  final String siteName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final String name = vod.vodName.trim().isEmpty
        ? '未命名'
        : vod.vodName.trim();
    final String remarks = vod.vodRemarks.trim();
    final bool hasRemarks =
        remarks.isNotEmpty && remarks != '0' && remarks != '0.0';
    final String year = vod.vodYear.trim();
    final String subtitle = hasRemarks
        ? (year.isEmpty ? remarks : '$remarks · $year')
        : (year.isNotEmpty ? year : siteName);
    final bool first = rank == 1;
    final bool podium = rank == 2 || rank == 3;
    final Color rankBg = first
        ? cs.primary
        : podium
        ? cs.primaryContainer
        : Colors.transparent;
    final Color rankFg = first
        ? cs.onPrimary
        : podium
        ? cs.onPrimaryContainer
        : cs.onSurfaceVariant;
    return MotionPressable(
      restRadius: ExpressiveTokens.cornerXl,
      pressedRadius: ExpressiveTokens.cornerXxl,
      color: SurfaceLevel.card.colorOf(cs),
      onTap: onTap,
      semanticLabel: '第 $rank 名，$name',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 36,
              height: 36,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: rankBg,
                  shape: ExpressiveShape.squircle(ExpressiveTokens.cornerXl),
                ),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$rank',
                      style: AppTextStyle.headline
                          .of(context, emphasized: true)
                          .copyWith(color: rankFg),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            _RankCover(vod: vod),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.headline
                        .of(context, emphasized: true)
                        .copyWith(height: 1.2),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.footnote
                          .of(context)
                          .copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RankCover extends StatelessWidget {
  const _RankCover({required this.vod});

  final Vod vod;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Container(
      width: 58,
      height: 80,
      padding: const EdgeInsets.all(2),
      decoration: ShapeDecoration(
        color: cs.surface,
        shape: ExpressiveShapes.borderOf(ExpressiveShapes.cover),
      ),
      child: ClipPath(
        clipper: ShapeBorderClipper(
          shape: ExpressiveShapes.borderOf(ExpressiveShapes.cover),
        ),
        child: SizedBox.expand(
          child: vod.vodPic.trim().isEmpty
              ? const VodPosterPlaceholder()
              : VodImage(url: vod.vodPic),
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
