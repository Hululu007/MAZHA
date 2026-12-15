/// 点播源主页「查看全部」落地页（P5-VOD-EXPLORE-R4）。
///
/// 当前站源的完整推荐内容列表：数据来自同一份 `homeContentProvider(siteKey)`
/// 的 `home.list` 全部条目（不新建数据层），海报墙沿用分类页的
/// [VodPosterWallCard]，详情走统一 [openVodDetail]。
/// 分类 chip 是进入既有 `CategoryListView`（分页 + 筛选）的快捷入口。
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/ui/context.dart';
import 'package:m3_catvod/ui/explore/vod_explore.dart';
import 'package:m3_catvod/ui/explore/vod_open.dart';
import 'package:m3_catvod/ui/expressive/expressive_chips.dart';
import 'package:m3_catvod/ui/expressive/expressive_loading.dart';
import 'package:m3_catvod/ui/expressive/expressive_state.dart';
import 'package:m3_catvod/ui/home/home_view.dart' show CategoryListView;
import 'package:m3_catvod/ui/shell/shell_inset.dart';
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
    final AsyncValue<HomeContent> async = ref.watch(
      homeContentProvider(siteKey),
    );
    return Scaffold(
      body: async.when(
        loading: () => const Center(child: ExpressivePageLoading()),
        error: (Object error, _) => SafeArea(
          bottom: false,
          child: ExpressiveErrorState(
            kind: ExpressiveErrorKind.network,
            title: '全部内容加载失败',
            message: sanitizeErrorText(error),
            details: '$error',
            onRetry: () async => ref.invalidate(homeContentProvider(siteKey)),
          ),
        ),
        data: (HomeContent home) {
          final List<Vod> items = home.list;
          final List<VodCategory> categories = home.categories;
          return CustomScrollView(
            slivers: <Widget>[
              SliverAppBar(
                floating: true,
                backgroundColor: Colors.transparent,
                surfaceTintColor: Colors.transparent,
                shadowColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
                titleSpacing: 0,
                title: Text(
                  '全部内容',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyle.title3.of(context, emphasized: true),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
                  child: Text(
                    '$siteName · 共 ${items.length} 部',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.caption2
                        .of(context)
                        .copyWith(color: context.colorScheme.onSurfaceVariant),
                  ),
                ),
              ),
              if (categories.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: SizedBox(
                      height: 44,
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
                              dense: true,
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => CategoryListView(
                                      siteKey: siteKey,
                                      typeId: category.typeId,
                                      title: category.typeName,
                                      filters:
                                          home.filters[category.typeId] ??
                                          const <FilterGroup>[],
                                    ),
                                  ),
                                );
                              },
                            ),
                          );
                        },
                      ),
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
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    16,
                    16,
                    shellTailGap(context, contentGap: 24),
                  ),
                  sliver: SliverGrid(
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 140,
                          mainAxisSpacing: 14,
                          crossAxisSpacing: 12,
                          childAspectRatio: 0.54,
                        ),
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final Vod vod = items[index];
                      return VodPosterWallCard(
                        vod: vod,
                        siteName: siteName,
                        onTap: () => openVodDetail(
                          context,
                          siteKey: siteKey,
                          vodId: vod.vodId,
                          vodName: vod.vodName,
                        ),
                      );
                    }, childCount: items.length),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
