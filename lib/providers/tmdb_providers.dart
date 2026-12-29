import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:m3_catvod/metadata/tmdb_card.dart';
import 'package:m3_catvod/metadata/tmdb_default_credentials.dart';
import 'package:m3_catvod/metadata/tmdb_client.dart';
import 'package:m3_catvod/metadata/tmdb_diag.dart';
import 'package:m3_catvod/metadata/tmdb_discover_filter.dart';
import 'package:m3_catvod/metadata/tmdb_endpoint.dart';
import 'package:m3_catvod/metadata/tmdb_match.dart';
import 'package:m3_catvod/metadata/tmdb_models.dart';
import 'package:m3_catvod/metadata/tmdb_resolve_result.dart';
import 'package:m3_catvod/metadata/tmdb_image_base.dart';
import 'package:m3_catvod/metadata/tmdb_image_service.dart';
import 'package:m3_catvod/metadata/tmdb_net_probe.dart';
import 'package:m3_catvod/metadata/tmdb_settings.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/metadata/tmdb_worker_gateway.dart';
import 'package:m3_catvod/providers/tmdb_image_providers.dart';

/// 当前保存的 TMDB 凭据（API Key 与 Read Access Token 分开）。
/// 映匣 Yingxia Worker：无 VPN 时的 TMDB 备用线路。
final tmdbWorkerGatewayProvider = Provider<TmdbWorkerGateway>((Ref ref) {
  return TmdbWorkerGateway();
});

final tmdbCredentialsProvider = FutureProvider<TmdbCredentials>(
  (ref) => TmdbSettings.load(),
);

/// 兼容旧调用：只关心是否已配置时用这个（key 或 token 任一即算）。
final tmdbApiKeyProvider = FutureProvider<String>((ref) async {
  final TmdbCredentials credentials = await ref.watch(
    tmdbCredentialsProvider.future,
  );
  return credentials.readToken.isNotEmpty
      ? credentials.readToken
      : credentials.apiKey;
});

/// 当前连接方式（直连 / 内置反代 / 自定义），保存后 invalidate 即可刷新。
final tmdbConnectionModeProvider = FutureProvider<TmdbConnectionMode>(
  (ref) => loadTmdbMode(),
);

/// 按当前凭据构造客户端；保存后 `ref.invalidate(tmdbCredentialsProvider)` 即可刷新。
final tmdbClientProvider = Provider<TmdbClient>((ref) {
  // 探针开关在应用启动后的第一次凭据读取时加载（默认关闭）。
  unawaited(TmdbNetProbe.load());
  final TmdbCredentials credentials =
      ref.watch(tmdbCredentialsProvider).value ?? const TmdbCredentials();
  // 语言/地区是 TMDB 请求的一部分：切换后 client 重建，所有依赖它的
  // FutureProvider 会自动重新请求，旧语言的数据不会残留。
  final AppearanceSettings appearance = ref.watch(appearanceProvider);
  final TmdbConnectionMode mode =
      ref.watch(tmdbConnectionModeProvider).value ??
      TmdbConnectionMode.builtinProxy;
  return TmdbClient(
    apiKey: credentials.apiKey,
    readToken: credentials.readToken,
    baseUrl: credentials.baseUrl,
    language: appearance.tmdbLanguage,
    region: appearance.region,
    imageLanguage: appearance.language.imageLanguage,
    usingBuiltin: credentials.usingDefault,
    // 自定义凭据失效（401）时回落内置只读 Token，避免用户被旧值卡死。
    fallbackReadToken: credentials.usingDefault ? '' : kDefaultTmdbReadToken,
    // 主线路连不上时自动借用其它档位的基址（P6「不依赖 VPN 的备用线路」）。
    apiAlternates: tmdbApiAlternatesFor(
      mode: mode,
      customRoot: credentials.baseUrl,
    ),
  );
});

/// 连通性诊断：/configuration、两个 trending、一个详情。
final tmdbProbeProvider = FutureProvider<TmdbProbeReport>((ref) async {
  return ref.watch(tmdbClientProvider).probe();
});

/// 统一详情页用：一次匹配并保留失败分类，供加载/未匹配/错误+重试区分。
final tmdbResolveProvider = FutureProvider.family<TmdbResolveResult, TmdbQuery>(
  (Ref ref, TmdbQuery query) async {
    if (query.title.trim().isEmpty && query.originalTitle.trim().isEmpty) {
      return const TmdbResolveResult.unmatched();
    }
    // 图片基址存在 SharedPreferences 里（异步）。若不等它就绪，客户端会在首帧
    // 用官方域名把 poster/backdrop/logo 拼好并随 TmdbInfo 一起缓存，之后基址
    // 就绪也不会回改 —— 详情页图片基址切换因此完全不生效。这里先等基址，
    // 再解析，保证 URL 是按当前基址拼出来的。
    await ensureTmdbImageBase(ref);
    final TmdbResolveResult direct = await ref
        .watch(tmdbClientProvider)
        .resolveWithDiagnostics(query);
    if (direct.info != null) return direct;
    // 官方线路失败时仍可问映匣 Worker；Worker 自己抛错不能覆盖官方线路已经
    // 给出的失败分类，否则 UI 只能看到笼统的「请求异常」。
    if (direct.failure == TmdbFailureKind.notConfigured) return direct;
    try {
      final TmdbInfo? info = await ref
          .watch(tmdbWorkerGatewayProvider)
          .resolve(title: query.title, year: query.year);
      if (info != null) return TmdbResolveResult(info: info);
    } on Object {
      // keep classified failure from the direct client
    }
    return direct;
  },
);

/// 兼容旧调用：只需要 TmdbInfo 的页面继续读这个 provider。
final tmdbInfoProvider = FutureProvider.family<TmdbInfo?, TmdbQuery>((
  Ref ref,
  TmdbQuery query,
) async {
  final TmdbResolveResult result = await ref.watch(
    tmdbResolveProvider(query).future,
  );
  return result.info;
});

/// TMDB **资料季**（P1-D1）：键是 `(tvId, seasonNumber)`。
///
/// 只影响资料展示；站源线路与选集**不读**这里的数据，切季不得改变选集。
final tmdbSeasonProvider = FutureProvider.family<TmdbSeasonInfo?, (int, int)>((
  ref,
  (int, int) key,
) async {
  await ensureTmdbImageBase(ref);
  return ref.watch(tmdbClientProvider).tvSeason(key.$1, key.$2);
});

/// 发现页趋势列表（带失败分类）：`kind` ∈ {movie, tv, person}。
final tmdbFeedProvider = FutureProvider.family<TmdbFeed<TmdbCard>, String>((
  ref,
  String kind,
) async {
  // 趋势列表的卡片 URL 在解析阶段就拼好，基址必须先就位。
  await ensureTmdbImageBase(ref);
  final TmdbFeed<TmdbCard> feed = await ref
      .watch(tmdbClientProvider)
      .trendingFeed(kind: kind);
  if (feed.items.isNotEmpty) return feed;
  // 官方 API 走不通（网络层或凭据）时换映匣 Worker：这条线路在被墙的网络里
  // 仍然可用，且返回的是 TMDB 自己的数据（上游 Worker 持有服务端 Token）。
  // Worker 自身也可能超时/离线；它的异常不能覆盖官方线路已经给出的失败
  // 分类，否则页面只能显示笼统的「请求异常」。
  try {
    final TmdbFeed<TmdbCard> viaWorker = await ref
        .watch(tmdbWorkerGatewayProvider)
        .trending(kind: kind);
    return viaWorker.items.isEmpty ? feed : viaWorker;
  } on Object {
    return feed;
  }
});

/// 发现页就地搜索（P14-C）：按当前范围查 TMDB，保持自动释放与失败分类。
final tmdbSearchFeedProvider = FutureProvider.autoDispose
    .family<TmdbFeed<TmdbCard>, ({String query, String kind})>((
      ref,
      ({String query, String kind}) args,
    ) async {
      await ensureTmdbImageBase(ref);
      return ref
          .watch(tmdbClientProvider)
          .searchFeed(query: args.query, kind: args.kind);
    });

/// 发现候选的分页请求键（`kind` ∈ {movie, tv}，`page` 从 1 开始）。
class TmdbCandidatePageRequest {
  const TmdbCandidatePageRequest({
    required this.kind,
    required this.page,
    this.year = TmdbDiscoverYear.any,
    this.genre = TmdbDiscoverGenre.any,
  });

  final String kind;
  final int page;
  final TmdbDiscoverYear year;
  final TmdbDiscoverGenre genre;

  bool get hasFilters =>
      year != TmdbDiscoverYear.any || genre != TmdbDiscoverGenre.any;

  Map<String, Object?> get query {
    final Map<String, Object?> query = <String, Object?>{};
    final String? genreId = genre.idFor(kind);
    if (genreId != null) query['with_genres'] = genreId;
    if (year.isOlder) {
      query[kind == 'tv' ? 'first_air_date.lte' : 'primary_release_date.lte'] =
          '2019-12-31';
    } else if (year.year != null) {
      query[kind == 'tv' ? 'first_air_date_year' : 'primary_release_year'] =
          year.year;
    }
    return query;
  }

  @override
  bool operator ==(Object other) {
    return other is TmdbCandidatePageRequest &&
        other.kind == kind &&
        other.page == page &&
        other.year == year &&
        other.genre == genre;
  }

  @override
  int get hashCode => Object.hash(kind, page, year, genre);
}

/// 发现候选分页（P14-F）：真实 `/discover` 分页 + 失败分类。
///
/// 官方线路第一页为空/失败时问映匣 Worker；Worker 没有分页元数据，
/// 因此 `totalPages` 为 0 时界面不会误报「已经到底」。
///
/// 不挂 autoDispose：`DiscoverCandidateSection` 通过 `ref.read(...future)`
/// 持有分页请求（不是 build 里的持续监听）。若自动释放，`await
/// ensureTmdbImageBase(ref)` 跨帧后 provider 已被销毁，下一次
/// `ref.watch(tmdbClientProvider)` 会抛 "Ref ... after it has been disposed"，
/// 页面只能显示笼统的「TMDB 请求异常」。与 [tmdbFeedProvider] 一样保留
/// 请求结果，切换筛选/语言时由请求键与 invalidate 控制重建。
final tmdbCandidatePageProvider =
    FutureProvider.family<TmdbFeed<TmdbCard>, TmdbCandidatePageRequest>((
      Ref ref,
      TmdbCandidatePageRequest request,
    ) async {
      await ensureTmdbImageBase(ref);
      final TmdbFeed<TmdbCard> feed = await ref
          .watch(tmdbClientProvider)
          .discover(
            kind: request.kind,
            query: request.query,
            page: request.page,
          );
      if (feed.items.isNotEmpty || request.page != 1) return feed;
      // 筛选条件属于用户意图：没有结果时保持空结果，绝不拿无筛选趋势榜
      // 冒充筛选结果。
      if (request.hasFilters) return feed;
      // `/discover` 被线路或鉴权挡住、但同一账号的趋势榜可用时，退回发现页
      // 已在用的趋势 provider（官方 trending → 映匣 Worker 的完整链路）。
      // 这样「发现候选」不会因为 discover 单条接口受限而整块空白；若是真正
      // 断网/凭据失败，仍返回原始 feed 的真实失败分类与说明，Worker 抛错
      // 不再被 UI 吞成没有上下文的「TMDB 请求异常」。
      try {
        final TmdbFeed<TmdbCard> fallback = await ref.watch(
          tmdbFeedProvider(request.kind).future,
        );
        if (fallback.items.isNotEmpty) return fallback;
      } on Object {
        // fall through to original failure
      }
      return feed;
    });

/// 只要列表的旧接口。
final tmdbTrendingProvider = FutureProvider.family<List<TmdbCard>, String>((
  ref,
  String kind,
) async {
  final TmdbFeed<TmdbCard> feed = await ref.watch(
    tmdbFeedProvider(kind).future,
  );
  return feed.items;
});

/// 发现页 Hero：取趋势电影里第一张有背景图的条目。
final tmdbSpotlightProvider = FutureProvider<TmdbCard?>((ref) async {
  final List<TmdbCard> movies = await ref.watch(
    tmdbTrendingProvider('movie').future,
  );
  if (movies.isEmpty) return null;
  for (final TmdbCard card in movies) {
    if (card.backdropUrl.isNotEmpty) return card;
  }
  return movies.first;
});

/// 单条作品详情（按 TMDB id 直取，发现页 Hero 用）。
///
/// 与 `tmdbInfoProvider` 的区别：那个是按标题搜索再取详情，会先打一次
/// `/search`；Hero 手里已经有 id，直接取详情更准也更快。
final tmdbDetailProvider =
    FutureProvider.family<TmdbInfo?, ({String kind, int id})>((ref, arg) async {
      final TmdbClient client = ref.watch(tmdbClientProvider);
      if (arg.id <= 0) {
        return null;
      }
      await ensureTmdbImageBase(ref);
      if (client.configured) {
        final TmdbInfo? info = await client.info(
          arg.id,
          arg.kind == 'tv' ? TmdbKind.tv : TmdbKind.movie,
        );
        if (info != null) return info;
      }
      // 官方线路拿不到（被墙/凭据失效/条目被限流）时问映匣 Worker：
      // Worker 手里有服务端 Token，返回的仍是 TMDB 自己的数据。
      return ref
          .watch(tmdbWorkerGatewayProvider)
          .details(kind: arg.kind, id: arg.id);
    });

/// 发现页 Hero 轮播条目：趋势影/剧交替取前若干条，且必须有背景图。
class TmdbHeroItem {
  const TmdbHeroItem({required this.card, this.info});

  final TmdbCard card;
  final TmdbInfo? info;

  String get id => '${card.kind}:${card.id}';
}

final tmdbHeroItemsProvider = FutureProvider<List<TmdbHeroItem>>((ref) async {
  final List<TmdbCard> movies = await ref.watch(
    tmdbTrendingProvider('movie').future,
  );
  final List<TmdbCard> tv = await ref.watch(tmdbTrendingProvider('tv').future);
  final List<TmdbCard> merged = <TmdbCard>[];
  final int longest = movies.length > tv.length ? movies.length : tv.length;
  for (int i = 0; i < longest; i++) {
    if (i < movies.length) merged.add(movies[i]);
    if (i < tv.length) merged.add(tv[i]);
  }
  final List<TmdbCard> picked = <TmdbCard>[];
  final Set<String> seen = <String>{};
  for (final TmdbCard card in merged) {
    if (card.backdropUrl.isEmpty || card.id <= 0) {
      continue;
    }
    if (!seen.add('${card.kind}:${card.id}')) {
      continue;
    }
    picked.add(card);
    if (picked.length >= 5) {
      break;
    }
  }
  if (picked.isEmpty) {
    return const <TmdbHeroItem>[];
  }
  final List<TmdbHeroItem> items = <TmdbHeroItem>[];
  for (final TmdbCard card in picked) {
    TmdbInfo? info;
    try {
      info = await ref.watch(
        tmdbDetailProvider((kind: card.kind, id: card.id)).future,
      );
    } on Object {
      info = null;
    }
    items.add(TmdbHeroItem(card: card, info: info));
  }
  return items;
});

/// 平台 / 公司分区：取趋势影视前若干条的真实 `networks` 与
/// `production_companies`，不额外为每张卡片发请求。
final tmdbFacetsProvider = FutureProvider<TmdbFacets>((ref) async {
  final TmdbClient client = ref.watch(tmdbClientProvider);
  if (!client.configured) return const TmdbFacets.empty();

  final List<TmdbCard> movies = await ref.watch(
    tmdbTrendingProvider('movie').future,
  );
  final List<TmdbCard> shows = await ref.watch(
    tmdbTrendingProvider('tv').future,
  );
  final List<TmdbCard> picks = <TmdbCard>[...movies.take(4), ...shows.take(4)];

  final List<TmdbInfo?> infos = await Future.wait<TmdbInfo?>(
    picks.map(
      (TmdbCard card) => client.info(
        card.id,
        card.kind == 'tv' ? TmdbKind.tv : TmdbKind.movie,
      ),
    ),
  );

  final Map<String, int> networkCount = <String, int>{};
  final Map<String, int> companyCount = <String, int>{};
  for (final TmdbInfo? info in infos) {
    if (info == null) continue;
    for (final String n in info.networks) {
      if (n.trim().isEmpty) continue;
      networkCount[n] = (networkCount[n] ?? 0) + 1;
    }
    for (final String c in info.companies) {
      if (c.trim().isEmpty) continue;
      companyCount[c] = (companyCount[c] ?? 0) + 1;
    }
  }
  return TmdbFacets(
    networks: _ranked(networkCount),
    companies: _ranked(companyCount),
  );
});

List<TmdbFacet> _ranked(Map<String, int> counts) {
  final List<MapEntry<String, int>> entries = counts.entries.toList()
    ..sort((MapEntry<String, int> a, MapEntry<String, int> b) {
      final int byCount = b.value.compareTo(a.value);
      return byCount != 0 ? byCount : a.key.compareTo(b.key);
    });
  return entries
      .take(12)
      .map((MapEntry<String, int> e) => TmdbFacet(name: e.key, sample: e.value))
      .toList(growable: false);
}

/// 发现页的平台 + 公司聚合结果。
class TmdbFacets {
  const TmdbFacets({required this.networks, required this.companies});

  const TmdbFacets.empty()
    : networks = const <TmdbFacet>[],
      companies = const <TmdbFacet>[];

  final List<TmdbFacet> networks;
  final List<TmdbFacet> companies;

  bool get isEmpty => networks.isEmpty && companies.isEmpty;
}
