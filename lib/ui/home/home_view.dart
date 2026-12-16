import 'dart:async';

import 'package:flutter/foundation.dart';

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/common/poster_palette.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/providers/subscription_providers.dart';
import 'package:m3_catvod/ui/context.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/home/vod_page_merge.dart';
import 'package:m3_catvod/diag/diag_log.dart';
import 'package:m3_catvod/ui/inherited.dart';
import 'package:m3_catvod/ui/navigation_dock.dart';
import 'package:m3_catvod/ui/shell/shell_inset.dart';
import 'package:m3_catvod/ui/null_status.dart';
import 'package:m3_catvod/ui/home/prefetch_window.dart';
import 'package:m3_catvod/ui/shape.dart';
import 'package:m3_catvod/ui/shell/app_shell.dart';
import 'package:m3_catvod/ui/subscription/subscription_view.dart';
import 'package:m3_catvod/ui/explore/vod_explore.dart';
import 'package:m3_catvod/ui/explore/vod_all_view.dart';
import 'package:m3_catvod/ui/explore/vod_open.dart';
import 'package:m3_catvod/ui/explore/vod_poster_fan.dart';
import 'package:m3_catvod/ui/shell/source_sheet.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:m3_catvod/ui/expressive/expressive_buttons.dart';
import 'package:m3_catvod/ui/expressive/expressive_chips.dart';
import 'package:m3_catvod/ui/expressive/expressive_state.dart';
import 'package:m3_catvod/ui/expressive/expressive_motion.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/widgets/vod_image.dart';
import 'package:m3_catvod/ui/text_scale.dart';
import 'package:m3_catvod/ui/typography.dart';
import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/ui/expressive/expressive_badge.dart';
import 'package:m3_catvod/ui/expressive/expressive_loading.dart';

/// 当前选中的站点（首页/搜索共用；换源入口在「长按底部首页」）。
final selectedSiteProvider = NotifierProvider<SelectedSiteNotifier, String?>(
  SelectedSiteNotifier.new,
);

class SelectedSiteNotifier extends Notifier<String?> {
  /// 用户手动选过源：此后配置刷新都不该把它改掉。
  bool _touched = false;
  String? _chosen;

  @override
  String? build() {
    final config = ref.watch(subscriptionProvider).value;
    final List<TvBoxSite> sites = playableSites(config);
    if (sites.isEmpty) {
      return null;
    }
    // 1) 用户选过、且这个源还在 → 保持不动。
    final String? kept = _chosen;
    if (kept != null && sites.any((site) => site.key == kept)) {
      return kept;
    }
    // 2) 首次导入：按订阅原始顺序取第一个有效源（不再固定「玩偶」）。
    final String first = sites.first.key;
    _chosen = first;
    // 3) 上次会话的选择存在盘上，异步读回来再顶上，不阻塞首帧。
    unawaited(_restore(sites));
    return first;
  }

  Future<void> _restore(List<TvBoxSite> sites) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? saved = prefs.getString('ui.selected_site');
    if (_touched || saved == null || saved == _chosen) {
      return;
    }
    if (!sites.any((site) => site.key == saved)) {
      return;
    }
    _chosen = saved;
    state = saved;
  }

  void select(String key) {
    _touched = true;
    _chosen = key;
    state = key;
    unawaited(
      SharedPreferences.getInstance().then(
        (SharedPreferences prefs) => prefs.setString('ui.selected_site', key),
      ),
    );
  }
}

/// 影视类站点（首页可选源）。`type==0`；一条都没有时退回全部站点。
List<TvBoxSite> playableSites(TvBoxConfig? config) {
  if (config == null) {
    return const <TvBoxSite>[];
  }
  final movies = [
    for (final site in config.sites)
      if (site.type == 0) site,
  ];
  return movies.isEmpty ? config.sites : movies;
}

/// 首页：只有「推荐 + 分类」——搜索走底部栏，换源走长按底部「首页」。
///
/// 首屏还带「自动换源」：当前源超时没内容时，后台按顺序试后面几个源，
/// 谁先有分类/推荐就用谁。
class HomeView extends ConsumerStatefulWidget {
  const HomeView({super.key});

  @override
  ConsumerState<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends ConsumerState<HomeView> {
  String? _fallbackTriedFor;
  String? _fallbackTrying;

  Future<void> _tryFallback(String failedKey, List<TvBoxSite> sites) async {
    if (_fallbackTriedFor == failedKey) {
      return;
    }
    _fallbackTriedFor = failedKey;
    final repository = ref.read(catVodRepositoryProvider);
    for (final site in sites.where((site) => site.key != failedKey).take(8)) {
      if (!mounted) {
        return;
      }
      setState(() => _fallbackTrying = site.name);
      try {
        final home = await repository
            .home(site.key)
            .timeout(const Duration(seconds: 8));
        if (home.categories.isNotEmpty || home.list.isNotEmpty) {
          if (!mounted) {
            return;
          }
          setState(() => _fallbackTrying = null);
          ref.read(selectedSiteProvider.notifier).select(site.key);
          return;
        }
      } on Object {
        // 这个源也不行，换下一个
      }
    }
    if (mounted) {
      setState(() => _fallbackTrying = null);
    }
  }

  /// 标题就是当前站源名（点按标题可换源）。
  String _siteName() {
    final config = ref.watch(subscriptionProvider).value;
    final siteKey = ref.watch(selectedSiteProvider);
    if (config == null || config.sites.isEmpty) {
      return '';
    }
    for (final site in config.sites) {
      if (site.key == siteKey) {
        return site.name;
      }
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<TvBoxConfig?> config = ref.watch(subscriptionProvider);
    final String? siteKey = ref.watch(selectedSiteProvider);
    final bool hasSubscription = ref.watch(subscriptionListProvider).urls.isNotEmpty;
    // R4.1：站源名必须原样展示（例：片单┃<修复所有>），不做 HTML 剥离 / 符号归一化。
    // 与站源选择面板（site.name 原样渲染）保持一致；超长由 FittedBox 缩放处理。
    final String siteName = _siteName();
    void changeSource() => showSourceSheet(context);
    // R4：点播源主页整体就是一张可滚动的沉浸式页面——顶部容器自己从状态栏
    // 后方开始画（AppShell 对首页不再包 SafeArea），内部不出现搜索栏/返回键。
    return config.when(
      loading: () => _HomeStatePage(
        siteKey: siteKey,
        siteName: siteName,
        onChangeSource: changeSource,
        child: const ExpressivePageLoading(),
      ),
      error: (Object error, _) => _HomeStatePage(
        siteKey: siteKey,
        siteName: siteName,
        onChangeSource: changeSource,
        child: ExpressiveErrorState(
          kind: ExpressiveErrorKind.recoverable,
          title: '订阅解析失败',
          message: sanitizeErrorText(error),
          details: '$error',
          // Retry 绑的是原操作：重新拉订阅，不是关掉提示。
          onRetry: () async => ref.invalidate(subscriptionProvider),
          secondaryAction: ExpressiveButton(
            variant: ExpressiveButtonVariant.text,
            size: ExpressiveButtonSize.small,
            label: '去换一个订阅源',
            onPressed: () => openSubscriptionPage(context),
          ),
        ),
      ),
      data: (TvBoxConfig? config) {
        // 壳模式：没填订阅源时直接引导，不去连任何内置地址。
        if (config == null || config.sites.isEmpty) {
          return SafeArea(
            bottom: false,
            child: _NoSubscription(hasSubscription: hasSubscription),
          );
        }
        if (siteKey == null) {
          return _HomeStatePage(
            siteKey: siteKey,
            siteName: siteName,
            onChangeSource: changeSource,
            child: const NullStatus(
              label: '没有站点',
              description: '订阅里没有可用站点',
            ),
          );
        }
        return ref
            .watch(homeContentProvider(siteKey))
            .when(
              loading: () => _HomeStatePage(
                siteKey: siteKey,
                siteName: siteName,
                onChangeSource: changeSource,
                child: const ExpressivePageLoading(),
              ),
              error: (Object error, _) {
                Future<void>.microtask(
                  () => _tryFallback(siteKey, config.sites),
                );
                return _HomeStatePage(
                  siteKey: siteKey,
                  siteName: siteName,
                  onChangeSource: changeSource,
                  child: ExpressiveErrorState(
                    kind: ExpressiveErrorKind.network,
                    title: _fallbackTrying == null
                        ? '该源无响应'
                        : '该源无响应，正在试「$_fallbackTrying」',
                    message: sanitizeErrorText(error),
                    details: '$error',
                    onRetry: () async =>
                        ref.invalidate(homeContentProvider(siteKey)),
                  ),
                );
              },
              data: (HomeContent home) => _HomeBody(
                siteKey: siteKey,
                siteName: siteName,
                home: home,
              ),
            );
      },
    );
  }
}

/// 加载中 / 出错 / 没有站点时的首页：顶部仍是同一块沉浸式容器（统一海报
/// 占位），状态内容放在其下方的剩余区域里。
class _HomeStatePage extends StatelessWidget {
  const _HomeStatePage({
    required this.siteKey,
    required this.siteName,
    required this.onChangeSource,
    required this.child,
  });

  final String? siteKey;
  final String siteName;
  final VoidCallback onChangeSource;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: <Widget>[
        VodExploreHeaderSliver(
          siteKey: siteKey,
          siteName: siteName,
          posters: const <Vod>[],
          onChangeSource: onChangeSource,
        ),
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: child),
        ),
      ],
    );
  }
}

class _HomeBody extends StatefulWidget {
  const _HomeBody({
    required this.siteKey,
    required this.siteName,
    required this.home,
  });

  final String siteKey;
  final String siteName;
  final HomeContent home;

  @override
  State<_HomeBody> createState() => _HomeBodyState();
}

class _HomeBodyState extends State<_HomeBody> {
  @override
  Widget build(BuildContext context) {
    final List<VodCategory> categories = widget.home.categories;
    return CustomScrollView(
      slivers: <Widget>[
        // R4.3：沉浸式可收缩顶部（BunPod ExploreHeader 的 MAZHA 版）——
        // 展开时是站源标题 + 真实海报扇组 + 「查看全部」；上滚收缩为固定
        // 紧凑顶栏（站源标题 + 查看全部入口），下滚平滑恢复。
        VodExploreHeaderSliver(
          siteKey: widget.siteKey,
          siteName: widget.siteName,
          posters: fanVodPosters(widget.home.list),
          onChangeSource: () => showSourceSheet(context),
          onOpenPoster: (Vod vod) => openVodDetail(
            context,
            siteKey: widget.siteKey,
            vodId: vod.vodId,
            vodName: vod.vodName,
          ),
          onSeeAll: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => VodAllView(
                siteKey: widget.siteKey,
                siteName: widget.siteName,
              ),
            ),
          ),
        ),
        // R4：当前站源真实分类 → 大卡网格（卡片内是该分类自己的真实海报扇组）。
        // R4.2：列数由当前可用宽度决定（大卡最小约 272dp 一列），不再写死
        // 二档阈值；窄屏自动 1~2 列，内屏/横屏/平板按宽度自然增列。
        if (categories.isNotEmpty)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            sliver: SliverLayoutBuilder(
              builder: (BuildContext context, constraints) {
                const double gap = 12;
                final double width = constraints.crossAxisExtent;
                final int columns = math.max(1, (width / 272).ceil());
                final double cell = (width - gap * (columns - 1)) / columns;
                final double extent = (cell * 0.66).clamp(150.0, 224.0);
                return SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisExtent: extent,
                    mainAxisSpacing: gap,
                    crossAxisSpacing: gap,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (BuildContext context, int index) {
                      final VodCategory category = categories[index];
                      return VodExploreCategoryTile(
                        siteKey: widget.siteKey,
                        category: category,
                        onTap: () {
                          // R4.3：把分类卡已展示的真实海报带入分类页，目标页
                          // 第一帧就有同源 Hero（共享元素 Morph）可飞。
                          final AsyncValue<CategoryContent> preloaded =
                              ProviderScope.containerOf(
                                context,
                                listen: false,
                              ).read(
                                categoryProvider((
                                  siteKey: widget.siteKey,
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
                                siteKey: widget.siteKey,
                                typeId: category.typeId,
                                title: category.typeName,
                                // 首页为该分类声明的筛选项（类型/地区/年份…）：
                                // 带进分类页，保留原有筛选与翻页能力。
                                filters:
                                    widget.home.filters[category.typeId] ??
                                    const <FilterGroup>[],
                                initialVods: initialVods,
                              ),
                            ),
                          );
                        },
                      );
                    },
                    childCount: categories.length,
                  ),
                );
              },
            ),
          ),
        // 这个源既没有分类也没有推荐时的兜底提示。
        if (categories.isEmpty && widget.home.list.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
              child: Text(
                '这个源没有返回分类内容（详情页仍可正常观看）',
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: context.colorScheme.onSurfaceVariant),
              ),
            ),
          ),
        // R4.2：尾部只保留系统手势安全区，不保留人为内容间隙 / Dock 避让。
        SliverToBoxAdapter(
          child: SizedBox(height: shellTailGap(context)),
        ),
      ],
    );
  }
}

/// 一个分类 = 一条横向推荐带（标题 + 「更多」+ 海报列表，懒加载）。
class CategoryStrip extends ConsumerStatefulWidget {
  const CategoryStrip({
    super.key,
    required this.siteKey,
    required this.category,
    this.filters = const <FilterGroup>[],
    this.onLoaded,
  });

  final String siteKey;
  final VodCategory category;

  /// 首页为该分类声明的筛选项；点「更多」进分类页时原样带过去。
  final List<FilterGroup> filters;

  /// 加载完通知父级：这一带有没有内容（用来决定要不要退回分类网格）
  final ValueChanged<bool>? onLoaded;

  @override
  ConsumerState<CategoryStrip> createState() => _CategoryStripState();
}

class _CategoryStripState extends ConsumerState<CategoryStrip> {
  final _scroll = ScrollController();
  List<Vod> _items = const [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _loadMoreFailed = false;
  String? _error;
  int _page = 1;
  int _pageCount = 1;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    unawaited(_load());
  }

  @override
  void dispose() {
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) {
      return;
    }
    // 横向滚到接近尾部就续拉下一页，做到「一行无限」。
    // 窗口按视口比例算（`prefetch_window.dart`），不再写死 420 px：
    // 卡片/字号一变高，写死的像素就等于「滑到底才发请求」。
    final double window = prefetchWindow(_scroll.position.viewportDimension);
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - window) {
      unawaited(_loadMore());
    }
  }

  Future<void> _load() async {
    debugPrint('STRIP start site= tid=');
    try {
      final content = await ref
          .read(catVodRepositoryProvider)
          .category(
            siteKey: widget.siteKey,
            tid: widget.category.typeId,
            page: 1,
          );
      if (!mounted) {
        return;
      }
      setState(() {
        _items = content.list;
        _pageCount = content.pageCount <= 0 ? 1 : content.pageCount;
        _page = 2;
        _loading = false;
        _error = null;
        _loadMoreFailed = false;
      });
      debugPrint('STRIP ok tid= items=');
      widget.onLoaded?.call(_items.isNotEmpty);
    } on Object catch (error) {
      debugPrint('STRIP fail tid=${widget.category.typeId} err=$error');
      if (mounted) {
        // P4-5：失败不再静默 —— 记下错误让分类条显示可重试的错误态，
        // 而不是让整块内容凭空消失（那会把错误伪装成"这个分类没有内容"）。
        setState(() {
          _loading = false;
          _error = sanitizeErrorText(error);
        });
        widget.onLoaded?.call(false);
      }
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _loading || _page > _pageCount) {
      return;
    }
    setState(() => _loadingMore = true);
    try {
      final content = await ref
          .read(catVodRepositoryProvider)
          .category(
            siteKey: widget.siteKey,
            tid: widget.category.typeId,
            page: _page,
          );
      if (!mounted) {
        return;
      }
      setState(() {
        // 站源分页偶尔把同一条作品放进相邻两页，追加时按 vodId 去重。
        final int before = _items.length;
        _items = mergePageUnique(_items, content.list);
        final int dropped = before + content.list.length - _items.length;
        if (dropped > 0) {
          sourceLog('CATEGORY dedupe strip page=$_page dropped=$dropped');
        }
        _pageCount = content.pageCount <= 0 ? _pageCount : content.pageCount;
        _page++;
        _loadingMore = false;
        _loadMoreFailed = false;
        _error = null;
      });
    } on Object catch (error) {
      if (mounted) {
        // P4-5：分页失败不再静默吞掉，暴露成"点此重试"。
        setState(() {
          _loadingMore = false;
          _loadMoreFailed = true;
          _error = sanitizeErrorText(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_loading && _items.isEmpty) {
      // P4-5：空分类不再"整块消失"（那会让用户以为首页少了东西），
      // 也不能把"加载失败"显示成"这个分类没有内容" —— 两者分开渲染。
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(
              title: widget.category.typeName,
              trailing: ExpressiveButton(
                variant: ExpressiveButtonVariant.text,
                size: ExpressiveButtonSize.small,
                label: '更多',
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => CategoryListView(
                        siteKey: widget.siteKey,
                        typeId: widget.category.typeId,
                        title: widget.category.typeName,
                        filters: widget.filters,
                      ),
                    ),
                  );
                },
              ),
            ),
            SizedBox(
              height: 214 + textBlockGrowth(context, fontSize: 13, lines: 2) - 48,
              child: _error == null
                  ? const ExpressiveEmptyState(
                      kind: ExpressiveEmptyKind.inline,
                      title: '这个分类暂时没有内容',
                      description: '换个分类，或稍后再看看',
                    )
                  : ExpressiveErrorState(
                      kind: ExpressiveErrorKind.inline,
                      title: '这个分类没加载出来',
                      message: _error,
                      compact: true,
                      onRetry: () async {
                        setState(() {
                          _error = null;
                          _loading = true;
                        });
                        await _load();
                      },
                    ),
            ),
          ],
        ),
      );
    }
    final colorScheme = context.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: widget.category.typeName,
          trailing: ExpressiveButton(
            variant: ExpressiveButtonVariant.text,
            size: ExpressiveButtonSize.small,
            label: '更多',
            onPressed: () {
              ExpressiveHaptics.press();
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => CategoryListView(
                    siteKey: widget.siteKey,
                    typeId: widget.category.typeId,
                    title: widget.category.typeName,
                    filters: widget.filters,
                  ),
                ),
              );
            },
          ),
        ),
        SizedBox(
          height: 214 + textBlockGrowth(context, fontSize: 13, lines: 2),
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: NeverScrollableScrollPhysics(),
                    child: Row(
                      children: [
                        _PosterSkeleton(),
                        SizedBox(width: 12),
                        _PosterSkeleton(),
                        SizedBox(width: 12),
                        _PosterSkeleton(),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  // 末尾留一格：还有下一页时显示加载指示
                  itemCount: _items.length + (_page <= _pageCount ? 1 : 0),
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    if (index >= _items.length) {
                      return SizedBox(
                        width: 96,
                        child: Center(
                          child: _loadingMore
                              ? const ExpressiveInlineLoading(size: 22)
                              : _loadMoreFailed
                                  ? IconButton(
                                      tooltip: '加载失败，点此重试',
                                      icon: Icon(
                                        Icons.refresh_rounded,
                                        size: 20,
                                        color: colorScheme.error,
                                      ),
                                      // Retry 绑原操作：真的再拉一页。
                                      onPressed: () {
                                        setState(() => _loadMoreFailed = false);
                                        unawaited(_loadMore());
                                      },
                                    )
                                  : Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 20,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                        ),
                      );
                    }
                    return VodPosterCard(
                      vod: _items[index],
                      siteKey: widget.siteKey,
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _PosterSkeleton extends StatelessWidget {
  const _PosterSkeleton();

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return SizedBox(
      width: 116,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 2 / 3,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                color: SurfaceLevel.block.colorOf(colorScheme),
                shape: AppShape.all(14),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            height: 10,
            width: 70,
            decoration: ShapeDecoration(
              color: SurfaceLevel.block.colorOf(colorScheme),
              shape: AppShape.full,
            ),
          ),
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    // 浮条形态下右侧会盖住内容：标题行的 trailing（「更多」等按钮）必须让开。
    // 让开的距离比浮条的视觉宽度再多一截——浮条的可点区域比看上去宽，
    // 只让到边缘时按钮仍会被它吃掉点击（真机实测点不动）。
    final double gutter = DockGutterScope.of(context);
    final double rightPad = gutter > 0 ? gutter + 20 : 16;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 18, math.max(16, rightPad), 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: AppTextStyle.headline.of(context, emphasized: true),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

/// 分类页顶部的筛选条：一组筛选 = 一个 key（类型/地区/年份…），点芯片即选中。
/// 站源没声明筛选项时整条不出现（`CategoryListView.filters` 为空）。
class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.groups,
    required this.selected,
    required this.onPick,
  });

  final List<FilterGroup> groups;
  final Map<String, String> selected;
  final void Function(FilterGroup group, FilterValue value) onPick;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (final group in groups) ...[
            Center(
              child: Text(
                group.name,
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: context.colorScheme.onSurfaceVariant),
              ),
            ),
            const SizedBox(width: 8),
            for (final value in group.values) ...[
              _FilterChip(
                label: value.name,
                selected: selected[group.key] == value.value,
                onTap: () => onPick(group, value),
              ),
              const SizedBox(width: 8),
            ],
          ],
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // 筛选是「选择」语义：交给 ExpressiveChip 统一收角、状态层与触觉，
    // 页面不再自己拼 Material + InkWell（P9 第一批）。
    return Center(
      child: ExpressiveChip(
        label: label,
        role: ExpressiveChipRole.choice,
        selected: selected,
        onTap: onTap,
        dense: true,
      ),
    );
  }
}

class CategoryCard extends StatelessWidget {
  const CategoryCard({
    super.key,
    required this.category,
    required this.siteKey,
  });

  final VodCategory category;
  final String siteKey;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    return Material(
      color: SurfaceLevel.card.colorOf(colorScheme),
      borderRadius: AppRadius.all(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          ExpressiveHaptics.press();
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => CategoryListView(
                siteKey: siteKey,
                typeId: category.typeId,
                title: category.typeName,
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  category.typeName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.callout.of(context, emphasized: true),
                ),
              ),
              const SizedBox(width: 6),
              GlyphIcon(
                AppGlyphs.chevronForward,
                size: 14,
                color: colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 单张海报卡：2:3 封面 + 两行标题 + 更新集数角标。
class VodPosterCard extends StatelessWidget {
  const VodPosterCard({
    super.key,
    required this.vod,
    required this.siteKey,
    this.width = 116,
  });

  final Vod vod;
  final String siteKey;
  final double width;

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    // 列表里出现就顺手取主色，点进详情页时颜色已经算好
    PosterPalette.warm(vod.vodPic);
    return SizedBox(
      width: width,
      // 卡片是「容器 + 动作」：按压收角与触觉交给 MotionPressable，
      // 页面不再自己拼 Material + InkWell（P9 第一批）。
      child: MotionPressable(
        restRadius: ExpressiveTokens.cornerMd,
        onTap: () {
          openVodDetail(
            context,
            siteKey: siteKey,
            vodId: vod.vodId,
            vodName: vod.vodName,
          );
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 2 / 3,
              child: ClipRRect(
                borderRadius: AppRadius.all(14),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: SurfaceLevel.block.colorOf(colorScheme)),
                    VodImage(url: vod.vodPic),
                    // F1：更新标注走语义角标 —— 底色是 `onSurface` 半透明、
                    // 字色是 `surface`，随主题翻转；不再拿 scrim 黑遮罩一刀切。
                    if (_remarkLabel(vod.vodRemarks).isNotEmpty)
                      PositionedDirectional(
                        start: 6,
                        bottom: 6,
                        child: ExpressiveBadge(
                          label: _remarkLabel(vod.vodRemarks),
                          tone: ExpressiveBadgeTone.inverse,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              vod.vodName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.footnote.of(context, emphasized: true),
            ),
          ],
        ),
      ),
    );
  }
}

/// 分类列表页（无限滚动）：每页调一次内核 `categoryContent(tid, page)`。
class CategoryListView extends ConsumerStatefulWidget {
  const CategoryListView({
    super.key,
    required this.siteKey,
    required this.typeId,
    required this.title,
    this.filters = const <FilterGroup>[],
    this.initialVods = const <Vod>[],
  });

  final String siteKey;
  final String typeId;
  final String title;

  /// 站源在首页为该分类声明的筛选项（类型/地区/年份…）。空表就不显示筛选条。
  final List<FilterGroup> filters;

  /// R4.3：来源页（分类卡）已展示的真实海报；用于目标页第一帧即建立
  /// 与来源同 tag 的 Hero 扇组（共享元素 Morph），不借用其它分类数据。
  final List<Vod> initialVods;

  @override
  ConsumerState<CategoryListView> createState() => _CategoryListViewState();
}

class _CategoryListViewState extends ConsumerState<CategoryListView> {
  final _items = <Vod>[];
  final _scroll = ScrollController();
  int _page = 1;
  int _pageCount = 1;
  bool _loading = false;

  /// 当前选中的筛选值（key → value）。切换后清空已加载内容，从第 1 页重拉，
  /// 否则新条件的结果会拼在旧结果后面，看起来像「筛了但没变」。
  final Map<String, String> _selected = <String, String>{};

  Future<void> _reload() async {
    if (!mounted) {
      return;
    }
    setState(() {
      _items.clear();
      _page = 1;
      _pageCount = 1;
    });
    await _loadNext();
  }

  void _pick(FilterGroup group, FilterValue value) {
    ExpressiveHaptics.press();
    final bool same = _selected[group.key] == value.value;
    setState(() {
      if (same) {
        _selected.remove(group.key);
      } else {
        _selected[group.key] = value.value;
      }
    });
    unawaited(_reload());
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialVods.isNotEmpty) {
      _items.addAll(widget.initialVods);
    }
    _scroll.addListener(_onScroll);
    unawaited(_loadNext());
  }

  @override
  void dispose() {
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) {
      return;
    }
    // 与分类条同一套口径：预取窗口随视口高度走。
    final double window = prefetchWindow(_scroll.position.viewportDimension);
    if (_scroll.position.pixels > _scroll.position.maxScrollExtent - window) {
      unawaited(_loadNext());
    }
  }

  Future<void> _loadNext() async {
    if (_loading || _page > _pageCount) {
      return;
    }
    _loading = true;
    try {
      final content = await ref
          .read(catVodRepositoryProvider)
          .category(
            siteKey: widget.siteKey,
            tid: widget.typeId,
            page: _page,
            filters: _selected,
          );
      if (!mounted) {
        return;
      }
      setState(() {
        final List<Vod> merged = mergePageUnique(_items, content.list);
        final int dropped = _items.length + content.list.length - merged.length;
        if (dropped > 0) {
          sourceLog('CATEGORY dedupe list page=$_page dropped=$dropped');
        }
        _items
          ..clear()
          ..addAll(merged);
        _pageCount = content.pageCount;
        _page++;
      });
      _fillViewportIfNeeded();
    } on Object {
      // 单页失败就停在这里，用户下拉可重试。
    } finally {
      _loading = false;
    }
  }

  /// 一页装不满屏幕时 `_onScroll` 永远不会触发（没有滚动事件），
  /// 于是第 2 页永远不加载 —— 真机 2026-12-02 现场：8 条一页的分类页只停在 P1。
  /// 这里在首页装下之后主动补一次，直到填满视口或没有下一页。
  void _fillViewportIfNeeded() {
    if (_page > _pageCount) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) {
        return;
      }
      if (_scroll.position.maxScrollExtent <= 0) {
        unawaited(_loadNext());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    // 真实站点名（找不到就退回 siteKey）。
    final TvBoxConfig? cfg = ref.watch(subscriptionProvider).value;
    String siteName = '';
    if (cfg != null) {
      for (final TvBoxSite site in cfg.sites) {
        if (site.key == widget.siteKey) {
          siteName = site.name;
          break;
        }
      }
    }
    if (siteName.isEmpty) {
      siteName = widget.siteKey;
    }
    final VodExplorePalette palette = vodExplorePaletteOf(cs, widget.typeId);
    final String title = widget.title.trim().isEmpty
        ? widget.typeId
        : widget.title;
    return Scaffold(
      backgroundColor: SurfaceLevel.page.colorOf(cs),
      body: CustomScrollView(
        controller: _scroll,
        slivers: <Widget>[
          // R4.2：BunPod ExploreCategoryHeader 式顶栏——pinned + stretch；
          // 背景从屏幕最顶端（状态栏后方）开始绘制，底部大圆角。向上滚动
          // 收缩并固定在顶部（不整体滑走），向下滚动平滑恢复展开。
          SliverAppBar(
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
              child: _CategoryBackButton(
                color: palette.onContainer,
                onTap: () => Navigator.of(context).maybePop(),
              ),
            ),
            flexibleSpace: FlexibleSpaceBar(
              centerTitle: true,
              expandedTitleScale: 1.5,
              titlePadding: const EdgeInsets.fromLTRB(56, 0, 56, 14),
              stretchModes: const <StretchMode>[StretchMode.zoomBackground],
              title: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  title,
                  maxLines: 1,
                  style: AppTextStyle.title2
                      .of(context, emphasized: true)
                      .copyWith(color: palette.onContainer),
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
                        vods: fanVodPosters(_items),
                        onOpen: null,
                        animate: false,
                        heroTagPrefix: 'vod-cat-${widget.siteKey}-${widget.typeId}',
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (widget.filters.isNotEmpty)
            SliverToBoxAdapter(
              child: _FilterBar(
                groups: widget.filters,
                selected: _selected,
                onPick: _pick,
              ),
            ),
          // 真实源名 + 已加载数量（保留原有文案口径）。
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Text(
                '$siteName · 已加载 ${_items.length} 部',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.caption2
                    .of(context)
                    .copyWith(color: cs.onSurfaceVariant),
              ),
            ),
          ),
          // R4.3：分类主体改自适应影视海报网格（全宽海报墙，不再是排行行）。
          VodPosterWallSliver(
            vods: _items,
            siteName: siteName,
            padding: EdgeInsets.fromLTRB(16, 8, 16, shellTailGap(context)),
            onTap: (Vod vod) => openVodDetail(
              context,
              siteKey: widget.siteKey,
              vodId: vod.vodId,
              vodName: vod.vodName,
            ),
          ),
          SliverToBoxAdapter(
            // 分页尾部：只在真的发请求时转圈，翻完给「没有更多了」，
            // 空闲时高度归零（不占位、不影响滚动）。
            child: ExpressiveLoadMoreFooter(
              state: _loading
                  ? ExpressiveLoadMoreState.loading
                  : _page > _pageCount
                  ? ExpressiveLoadMoreState.exhausted
                  : ExpressiveLoadMoreState.idle,
            ),
          ),
        ],
      ),
    );
  }
}

/// 分类页顶栏返回按钮：命中区 48dp，按压 Morph + 触觉。
class _CategoryBackButton extends StatelessWidget {
  const _CategoryBackButton({required this.color, required this.onTap});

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
                  child: GlyphIcon(AppGlyphs.arrowBack, size: 20, color: color),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 分类 tab：展示当前源的全部分类（复用同一份 homeContent）。
class CategoryHomeView extends ConsumerWidget {
  const CategoryHomeView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final siteKey = ref.watch(selectedSiteProvider);
    if (siteKey == null) {
      return const Column(
        children: [
          ShellAppBar(title: '分类'),
          Expanded(
            child: NullStatus(label: '没有站点', description: '还没有可用站点'),
          ),
        ],
      );
    }
    return Column(
      children: [
        const ShellAppBar(title: '分类'),
        Expanded(
          child: ref
              .watch(homeContentProvider(siteKey))
              .when(
                loading: () => const ExpressivePageLoading(),
                error: (error, _) => ExpressiveErrorState(
                  kind: ExpressiveErrorKind.recoverable,
                  title: '分类加载失败',
                  message: sanitizeErrorText(error),
                  details: '$error',
                  onRetry: () async => ref.invalidate(homeContentProvider(siteKey)),
                ),
                data: (home) => GridView.builder(
                  // R4.2：点播源页面只保留系统手势安全区，不叠加额外内容间隙。
                  padding: EdgeInsets.fromLTRB(
                    16,
                    16,
                    16,
                    shellTailGap(context),
                  ),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 168,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 2.4,
                  ),
                  itemCount: home.categories.length,
                  itemBuilder: (context, index) => CategoryCard(
                    category: home.categories[index],
                    siteKey: siteKey,
                  ),
                ),
              ),
        ),
      ],
    );
  }
}

/// 第一次使用：没有任何订阅源时的引导。
class _NoSubscription extends StatelessWidget {
  const _NoSubscription({required this.hasSubscription});

  final bool hasSubscription;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Expanded(
          child: NullStatus(
            label: '还没有订阅源',
            description: '这个 App 不内置任何播放源，填一个 TVBox 订阅地址就能用',
          ),
        ),
        Padding(
          padding: EdgeInsets.only(
            bottom: NavigationDock.insetOf(context) + 12,
          ),
          child: Text(
            hasSubscription ? '订阅源在「我的」里管理' : '先去「我的」→ 订阅源 添加一条',
            style: AppTextStyle.caption1
                .of(context)
                .copyWith(color: context.colorScheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

/// 备注里的 `0` / 空白没有信息量，直接不显示角标。
String _remarkLabel(String remarks) {
  final text = remarks.trim();
  if (text.isEmpty || text == '0' || text == '0.0') {
    return '';
  }
  return text;
}
