import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/l10n/ui_localizations.dart';
import 'package:m3_catvod/metadata/tmdb_card.dart';
import 'package:m3_catvod/metadata/tmdb_diag.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/providers/tmdb_providers.dart';
import 'package:m3_catvod/ui/discover/discover_candidates.dart';
import 'package:m3_catvod/ui/discover/discover_explorer.dart';
import 'package:material_ui/material_ui.dart';

class _CandidateTestAppearance extends AppearanceNotifier {
  @override
  AppearanceSettings build() => const AppearanceSettings();
}

typedef _PageLoader = Future<TmdbFeed<TmdbCard>> Function(
  Ref ref,
  TmdbCandidatePageRequest request,
);

TmdbCard _card(
  int id,
  String title, {
  String kind = 'movie',
  String year = '2024',
  double vote = 0,
}) {
  return TmdbCard(
    id: id,
    kind: kind,
    title: title,
    year: year,
    voteAverage: vote,
  );
}

TmdbFeed<TmdbCard> _feed(
  List<TmdbCard> items, {
  int page = 1,
  int totalPages = 1,
  TmdbFailureKind failure = TmdbFailureKind.ok,
  String message = '',
}) {
  return TmdbFeed<TmdbCard>(
    items: items,
    failure: failure,
    message: message,
    page: page,
    totalPages: totalPages,
    totalResults: items.length * totalPages,
  );
}

Widget _localizedApp(Widget home) {
  return MaterialApp(
    locale: const Locale('zh', 'CN'),
    supportedLocales: AppStrings.supportedLocales,
    localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
      AppStrings.delegate,
      M3UiLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    theme: ThemeData(
      useMaterial3: true,
      colorSchemeSeed: const Color(0xFF006A6A),
    ),
    home: home,
  );
}

Widget _sectionHost(DiscoverScope scope, List<TmdbCard> opened) {
  return _localizedApp(
    Scaffold(
      body: SingleChildScrollView(
        child: DiscoverCandidateSection(
          scope: scope,
          onOpen: (TmdbCard card) => opened.add(card),
        ),
      ),
    ),
  );
}

Future<ProviderContainer> _pumpSection(
  WidgetTester tester, {
  required _PageLoader onPage,
  required List<TmdbCard> opened,
  DiscoverScope scope = DiscoverScope.all,
  Size size = const Size(700, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final ProviderContainer container = ProviderContainer(
    overrides: <Override>[
      appearanceProvider.overrideWith(_CandidateTestAppearance.new),
      tmdbCandidatePageProvider.overrideWith((
        Ref ref,
        TmdbCandidatePageRequest request,
      ) {
        ref.watch(appearanceProvider);
        return onPage(ref, request);
      }),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: _sectionHost(scope, opened),
    ),
  );
  await tester.pump();
  await tester.pump();
  return container;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DiscoverCandidateSection', () {
    testWidgets('初始加载显示骨架，完成后展示候选并可打开', (WidgetTester tester) async {
      final Completer<TmdbFeed<TmdbCard>> movieFeed =
          Completer<TmdbFeed<TmdbCard>>();
      final Completer<TmdbFeed<TmdbCard>> tvFeed =
          Completer<TmdbFeed<TmdbCard>>();
      final List<TmdbCard> opened = <TmdbCard>[];

      await _pumpSection(
        tester,
        opened: opened,
        onPage: (Ref ref, TmdbCandidatePageRequest request) {
          return request.kind == 'movie' ? movieFeed.future : tvFeed.future;
        },
      );

      expect(find.byType(DiscoverCandidateSkeletonGrid), findsOneWidget);
      expect(find.byType(DiscoverCandidateGrid), findsNothing);

      movieFeed.complete(_feed(<TmdbCard>[_card(1, '电影甲')]));
      tvFeed.complete(_feed(<TmdbCard>[_card(2, '剧集乙', kind: 'tv')]));
      await tester.pump();
      await tester.pump();

      expect(find.byType(DiscoverCandidateSkeletonGrid), findsNothing);
      expect(find.byType(DiscoverCandidateGrid), findsOneWidget);
      expect(find.text('电影甲'), findsOneWidget);
      expect(find.text('剧集乙'), findsOneWidget);

      await tester.tap(find.text('电影甲'));
      await tester.pump();
      expect(opened, hasLength(1));
      expect(opened.single.id, 1);
    });

    testWidgets('加载更多追加下一页且不重复，真实到底后给出结束文案', (WidgetTester tester) async {
      final Completer<TmdbFeed<TmdbCard>> page2Movie =
          Completer<TmdbFeed<TmdbCard>>();
      final Completer<TmdbFeed<TmdbCard>> page2Tv =
          Completer<TmdbFeed<TmdbCard>>();
      final List<TmdbCandidatePageRequest> requests =
          <TmdbCandidatePageRequest>[];
      final List<TmdbCard> opened = <TmdbCard>[];

      await _pumpSection(
        tester,
        opened: opened,
        onPage: (Ref ref, TmdbCandidatePageRequest request) {
          requests.add(request);
          if (request.kind == 'movie') {
            if (request.page == 1) {
              return Future<TmdbFeed<TmdbCard>>.value(
                _feed(<TmdbCard>[_card(1, '甲'), _card(2, '乙')], totalPages: 2),
              );
            }
            return page2Movie.future;
          }
          if (request.page == 1) {
            return Future<TmdbFeed<TmdbCard>>.value(
              _feed(<TmdbCard>[_card(3, '丙', kind: 'tv')], totalPages: 2),
            );
          }
          return page2Tv.future;
        },
      );

      expect(find.text('甲'), findsOneWidget);
      final Finder loadMore = find.byKey(
        const ValueKey<String>('discover-candidates-load-more'),
      );
      expect(loadMore, findsOneWidget);
      await tester.ensureVisible(loadMore);
      await tester.pump();
      await tester.tap(loadMore);
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('discover-candidates-loading-more')),
        findsOneWidget,
      );
      page2Movie.complete(
        _feed(<TmdbCard>[_card(1, '甲'), _card(4, '丁')], page: 2, totalPages: 2),
      );
      page2Tv.complete(_feed(const <TmdbCard>[], page: 2, totalPages: 2));
      await tester.pump();
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('discover-candidates-loading-more')),
        findsNothing,
      );
      expect(find.text('甲'), findsOneWidget);
      expect(find.text('丙'), findsOneWidget);
      expect(find.text('丁'), findsOneWidget);
      expect(find.text('已经到底了'), findsOneWidget);
      expect(loadMore, findsNothing);
      expect(
        requests.where((TmdbCandidatePageRequest r) => r.page == 3),
        isEmpty,
      );
    });

    testWidgets('下一页失败保留旧卡片，页脚重试只重试当前页', (WidgetTester tester) async {
      int page2MovieAttempts = 0;
      final List<TmdbCandidatePageRequest> requests =
          <TmdbCandidatePageRequest>[];
      final List<TmdbCard> opened = <TmdbCard>[];

      await _pumpSection(
        tester,
        opened: opened,
        onPage: (Ref ref, TmdbCandidatePageRequest request) {
          requests.add(request);
          if (request.kind == 'movie') {
            if (request.page == 1) {
              return Future<TmdbFeed<TmdbCard>>.value(
                _feed(<TmdbCard>[_card(1, '甲'), _card(2, '乙')], totalPages: 2),
              );
            }
            page2MovieAttempts++;
            if (page2MovieAttempts == 1) {
              return Future<TmdbFeed<TmdbCard>>.value(
                _feed(
                  const <TmdbCard>[],
                  page: 2,
                  totalPages: 2,
                  failure: TmdbFailureKind.network,
                  message: 'offline',
                ),
              );
            }
            return Future<TmdbFeed<TmdbCard>>.value(
              _feed(<TmdbCard>[_card(4, '丁')], page: 2, totalPages: 2),
            );
          }
          if (request.page == 1) {
            return Future<TmdbFeed<TmdbCard>>.value(
              _feed(<TmdbCard>[_card(3, '丙', kind: 'tv')], totalPages: 2),
            );
          }
          return Future<TmdbFeed<TmdbCard>>.value(
            _feed(const <TmdbCard>[], page: 2, totalPages: 2),
          );
        },
      );

      final Finder loadMore = find.byKey(
        const ValueKey<String>('discover-candidates-load-more'),
      );
      await tester.ensureVisible(loadMore);
      await tester.pump();
      await tester.tap(loadMore);
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(find.text('甲'), findsOneWidget);
      expect(find.text('丙'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('discover-candidates-retry')),
        findsOneWidget,
      );
      expect(loadMore, findsNothing);

      final Finder retry = find.byKey(
        const ValueKey<String>('discover-candidates-retry'),
      );
      await tester.ensureVisible(retry);
      await tester.pump();
      await tester.tap(retry);
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(page2MovieAttempts, 2);
      expect(find.text('丁'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('discover-candidates-retry')),
        findsNothing,
      );
      expect(find.text('已经到底了'), findsOneWidget);
      expect(
        requests.where((TmdbCandidatePageRequest r) => r.page == 3),
        isEmpty,
      );
    });

    testWidgets('初始失败显示空态，重试后恢复候选', (WidgetTester tester) async {
      bool fail = true;
      final List<TmdbCard> opened = <TmdbCard>[];

      await _pumpSection(
        tester,
        opened: opened,
        onPage: (Ref ref, TmdbCandidatePageRequest request) {
          if (fail) {
            return Future<TmdbFeed<TmdbCard>>.value(
              _feed(
                const <TmdbCard>[],
                failure: TmdbFailureKind.network,
                message: 'offline',
              ),
            );
          }
          return Future<TmdbFeed<TmdbCard>>.value(
            _feed(<TmdbCard>[
              request.kind == 'movie'
                  ? _card(1, '恢复电影')
                  : _card(2, '恢复剧集', kind: 'tv'),
            ]),
          );
        },
      );

      expect(find.byType(DiscoverCandidateSkeletonGrid), findsNothing);
      expect(find.text('重试'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('discover-candidates-load-more')),
        findsNothing,
      );

      fail = false;
      await tester.tap(find.text('重试'));
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(find.text('重试'), findsNothing);
      expect(find.text('恢复电影'), findsOneWidget);
      expect(find.text('恢复剧集'), findsOneWidget);
    });

    testWidgets('地区变化清空旧候选并加载新地区第一页', (WidgetTester tester) async {
      final List<({String kind, int page, String region})> requests =
          <({String kind, int page, String region})>[];
      final List<TmdbCard> opened = <TmdbCard>[];

      final ProviderContainer container = await _pumpSection(
        tester,
        opened: opened,
        onPage: (Ref ref, TmdbCandidatePageRequest request) {
          final String region = ref.read(appearanceProvider).region;
          requests.add((
            kind: request.kind,
            page: request.page,
            region: region,
          ));
          return Future<TmdbFeed<TmdbCard>>.value(
            _feed(<TmdbCard>[
              _card(
                request.kind == 'movie' ? 1 : 2,
                '$region-${request.kind}-${request.page}',
                kind: request.kind,
              ),
            ]),
          );
        },
      );

      expect(find.text('CN-movie-1'), findsOneWidget);
      expect(find.text('CN-tv-1'), findsOneWidget);

      container.read(appearanceProvider.notifier).setRegionCode('US');
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(find.text('CN-movie-1'), findsNothing);
      expect(find.text('CN-tv-1'), findsNothing);
      expect(find.text('US-movie-1'), findsOneWidget);
      expect(find.text('US-tv-1'), findsOneWidget);
      final Set<String> newRequests = requests
          .where(
            (({String kind, int page, String region}) r) => r.region == 'US',
          )
          .map(
            (({String kind, int page, String region}) r) =>
                '${r.kind}:${r.page}',
          )
          .toSet();
      expect(newRequests, <String>{'movie:1', 'tv:1'});
    });

    testWidgets('切换范围后移除不属于新范围的卡片', (WidgetTester tester) async {
      final List<TmdbCard> opened = <TmdbCard>[];

      final ProviderContainer container = await _pumpSection(
        tester,
        opened: opened,
        onPage: (Ref ref, TmdbCandidatePageRequest request) {
          return Future<TmdbFeed<TmdbCard>>.value(
            _feed(<TmdbCard>[
              _card(
                request.kind == 'movie' ? 1 : 2,
                '${request.kind}-卡片',
                kind: request.kind,
              ),
            ]),
          );
        },
      );

      expect(find.text('movie-卡片'), findsOneWidget);
      expect(find.text('tv-卡片'), findsOneWidget);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: _sectionHost(DiscoverScope.tv, opened),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump();

      expect(find.text('movie-卡片'), findsNothing);
      expect(find.text('tv-卡片'), findsOneWidget);
    });

    testWidgets('部分栏目失败时保留可用卡片并提示降级', (WidgetTester tester) async {
      final List<TmdbCard> opened = <TmdbCard>[];

      await _pumpSection(
        tester,
        opened: opened,
        onPage: (Ref ref, TmdbCandidatePageRequest request) {
          if (request.kind == 'movie') {
            return Future<TmdbFeed<TmdbCard>>.value(
              _feed(<TmdbCard>[_card(1, '可用电影')]),
            );
          }
          return Future<TmdbFeed<TmdbCard>>.value(
            _feed(
              const <TmdbCard>[],
              failure: TmdbFailureKind.network,
              message: 'offline',
            ),
          );
        },
      );

      expect(find.text('可用电影'), findsOneWidget);
      expect(find.text('部分 TMDB 栏目暂时不可用。'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('discover-candidates-load-more')),
        findsNothing,
      );
    });

    testWidgets('窄屏、内屏宽度和宽矮视口都不溢出', (WidgetTester tester) async {
      final List<TmdbCard> opened = <TmdbCard>[];

      await _pumpSection(
        tester,
        opened: opened,
        size: const Size(360, 640),
        onPage: (Ref ref, TmdbCandidatePageRequest request) {
          return Future<TmdbFeed<TmdbCard>>.value(
            _feed(<TmdbCard>[
              _card(1, '一部标题非常非常长的电影作品', vote: 8.4),
              _card(2, '另一部同样有很长名字的电影', vote: 7.6),
              _card(3, '较长名字的剧集作品', kind: 'tv', vote: 8.1),
              _card(4, '短剧', kind: 'tv', vote: 6.9),
            ]),
          );
        },
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(DiscoverCandidateGrid), findsOneWidget);

      tester.view.physicalSize = const Size(700, 800);
      await tester.pump();
      expect(tester.takeException(), isNull);

      tester.view.physicalSize = const Size(1024, 420);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('短剧'), findsOneWidget);
    });
  });
}
