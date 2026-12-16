/// 点播源主页「查看全部」落地页（P5-VOD-EXPLORE-R4；R4.3 统一设计）。
///
/// 与分类页同一套设计：顶部大圆角沉浸容器（pinned + stretch，上滚收缩固定、
/// 下滚恢复）、真实站源海报扇组、自适应海报网格；数据仍来自同一份
/// `homeContentProvider(siteKey)` 的 `home.list`（不新建数据层、不跨分类聚合）。
/// 分类胶囊是进入既有 `CategoryListView`（分页 + 筛选）的快捷入口。
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/ui/context.dart';
import 'package:m3_catvod/ui/explore/vod_explore.dart';
import 'package:m3_catvod/ui/explore/vod_open.dart';
import 'package:m3_catvod/ui/explore/vod_poster_fan.dart';
import 'package:m3_catvod/ui/expressive/expressive_chips.dart';
import 'package:m3_catvod/ui/expressive/expressive_haptics.dart';
import 'package:m3_catvod/ui/expressive/expressive_loading.dart';
import 'package:m3_catvod/ui/expressive/expressive_state.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/home/home_view.dart' show CategoryListView;
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/shell/shell_inset.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:m3_catvod/ui/typography.dart';

/// 「查看全部」：当前站源的全部内容（`home.list` 的完整海报墙）。
class VodAllView extends ConsumerWidget {
  const VodAllView({
    super.key,
    required this.siteKey,
    required this.siteName,
  });

  final String siteKey;
  final String siteName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme cs = context.colorScheme;
    final AsyncValue<HomeContent> async = ref.watch(
      homeContentProvider(siteKey),
    );
    final VodExplorePalette palette = vodHeroPaletteOf(cs, siteKey);
    final String colorKey = siteKey.trim().isNotEmpty
        ? siteKey
        : (siteName.trim().isEmpty ? '__none__' : siteName.trim());
    return Scaffold(
      backgroundColor: SurfaceLevel.page.colorOf(cs),
      body: async.when(
        loading: () => CustomScrollView(
          slivers: <Widget>[
            _AllHeader(siteKey: siteKey, siteName: siteName, palette: palette),
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: ExpressivePageLoading()),
            ),
          ],
        ),
        error: (Object error, _) => CustomScrollView(
          slivers: <Widget>[
            _AllHeader(siteKey: siteKey, siteName: siteName, palette: palette),
            SliverFillRemaining(
              hasScrollBody: false,
              child: ExpressiveErrorState(
                kind: ExpressiveErrorKind.network,
                title: '全部内容加载失败',
                message: sanitizeErrorText(error),
                details: '$error',
                onRetry: () async =>
                    ref.invalidate(homeContentProvider(siteKey)),
              ),
            ),
          ],
        ),
        data: (HomeContent home) {
          final List<Vod> items = home.list;
          final List<VodCategory> categories = home.categories;
          return CustomScrollView(
            slivers: <Widget>[
              _AllHeader(
                siteKey: siteKey,
                siteName: siteName,
                palette: palette,
                posters: fanVodPosters(items),
                heroTagPrefix: 'vod-hero-$colorKey',
              ),
              if (categories.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: SizedBox(
                      height: 48,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: categories.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (BuildContext context, int index) {
                          final VodCategory category = categories[index];
                          final String label = category.typeName.trim().isEmpty
                              ? category.typeId
                              : category.typeName.trim();
                          return Center(
                            child: ExpressiveChip(
                              label: label,
                              role: ExpressiveChipRole.action,
                              onTap: () => _openCategory(
                                context,
                                ref,
                                home: home,
                                category: category,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Text(
                    '$siteName · 共 ${items.length} 部',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.caption2
                        .of(context)
                        .copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
              ),
              if (items.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: ExpressiveEmptyState(
                    title: '这个源没有返回内容',
                    description: '可以试试切换其它点播源，或从分类进入列表。',
                    icon: Icons.movie_outlined,
                  ),
                )
              else
                VodPosterWallSliver(
                  vods: items,
                  siteName: siteName,
                  padding: EdgeInsets.fromLTRB(
                    16,
                    8,
                    16,
                    shellTailGap(context),
                  ),
                  onTap: (Vod vod) => openVodDetail(
                    context,
                    siteKey: siteKey,
                    vodId: vod.vodId,
                    vodName: vod.vodName,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  void _openCategory(
    BuildContext context,
    WidgetRef ref, {
    required HomeContent home,
    required VodCategory category,
  }) {
    final AsyncValue<CategoryContent> preloaded = ref.read(
      categoryProvider((
        siteKey: siteKey,
        tid: category.typeId,
        page: 1,
      )),
    );
    final List<Vod> initialVods = fanVodPosters(
      preloaded.asData?.value.list ?? const <Vod>[],
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CategoryListView(
          siteKey: siteKey,
          typeId: category.typeId,
          title: category.typeName,
          filters:
              home.filters[category.typeId] ?? const <FilterGroup>[],
          initialVods: initialVods,
        ),
      ),
    );
  }
}

/// 查看全部顶部：与分类页一致的 BunPod ExploreCategoryHeader 式沉浸容器。
class _AllHeader extends StatelessWidget {
  const _AllHeader({
    required this.siteKey,
    required this.siteName,
    required this.palette,
    this.posters = const <Vod>[],
    this.heroTagPrefix,
  });

  final String siteKey;
  final String siteName;
  final VodExplorePalette palette;
  final List<Vod> posters;
  final String? heroTagPrefix;

  @override
  Widget build(BuildContext context) {
    return SliverAppBar(
      pinned: true,
      stretch: true,
      expandedHeight: 288,
      backgroundColor: palette.container,
      foregroundColor: palette.onContainer,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
      ),
      leadingWidth: 64,
      leading: Center(
        child: _AllBackButton(
          color: palette.onContainer,
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ),
      flexibleSpace: FlexibleSpaceBar(
        centerTitle: true,
        expandedTitleScale: 1.5,
        titlePadding: const EdgeInsets.fromLTRB(56, 0, 56, 4),
        stretchModes: const <StretchMode>[StretchMode.zoomBackground],
        title: SizedBox(
          width: MediaQuery.sizeOf(context).width - 112,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                '查看全部',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.title2
                    .of(context, emphasized: true)
                    .copyWith(color: palette.onContainer),
              ),
              const SizedBox(height: 2),
              Text(
                siteName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.caption2.of(context).copyWith(
                  color: palette.onContainer.withValues(alpha: 0.82),
                ),
              ),
            ],
          ),
        ),
        background: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 56, 24, 76),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: VodPosterFan(
                  vods: posters,
                  onOpen: null,
                  animate: false,
                  heroTagPrefix: heroTagPrefix,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 顶栏返回按钮：命中区 48dp，按压 Morph + 触觉。
class _AllBackButton extends StatelessWidget {
  const _AllBackButton({required this.color, required this.onTap});

  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '返回',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          unawaited(ExpressiveHaptics.press());
          onTap();
        },
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: color.withValues(alpha: 0.12),
                shape: ExpressiveShape.squircle(ExpressiveTokens.cornerXl),
              ),
              child: SizedBox(
                width: 40,
                height: 40,
                child: Center(
                  child: GlyphIcon(
                    AppGlyphs.arrowBack,
                    size: 20,
                    color: color,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
