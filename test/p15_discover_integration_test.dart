import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/l10n/ui_localizations.dart';
import 'package:m3_catvod/metadata/tmdb_card.dart';
import 'package:m3_catvod/metadata/tmdb_client.dart';
import 'package:m3_catvod/metadata/tmdb_diag.dart';
import 'package:m3_catvod/metadata/tmdb_discover_filter.dart';
import 'package:m3_catvod/metadata/tmdb_models.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/providers/discover_modules.dart';
import 'package:m3_catvod/providers/history_scope.dart';
import 'package:m3_catvod/providers/tmdb_providers.dart';
import 'package:m3_catvod/ui/discover/collection_providers.dart';
import 'package:m3_catvod/ui/discover/discover_view.dart';
import 'package:m3_catvod/ui/navigation_dock.dart';
import 'package:material_ui/material_ui.dart';

typedef _SearchArgs = ({String query, String kind});

class _DiscoverAppearance extends AppearanceNotifier {
  @override
  AppearanceSettings build() =>
      const AppearanceSettings(discoverOrder: <String>['movie_trending']);
}

TmdbCard _card(String title) => TmdbCard(
  id: 1,
  kind: 'movie',
  title: title,
  year: '2024',
  voteAverage: 8.1,
);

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

Widget _discoverHost({
  bool verticalDock = false,
  bool withCandidate = true,
  bool removeTop = false,
  List<TmdbCard> moduleItems = const <TmdbCard>[],
  List<TmdbCandidatePageRequest>? requests,
}) {
  final TmdbClient client = TmdbClient(apiKey: 'fixture-key');
  final TmdbFeed<TmdbCard> feed = TmdbFeed<TmdbCard>(
    items: withCandidate ? <TmdbCard>[_card('Movie Pick')] : const <TmdbCard>[],
  );
  return ProviderScope(
    key: UniqueKey(),
    overrides: <Override>[
      appearanceProvider.overrideWith(_DiscoverAppearance.new),
      tmdbApiKeyProvider.overrideWith((Ref ref) async => 'fixture-key'),
      tmdbClientProvider.overrideWith((Ref ref) => client),
      tmdbFeedProvider.overrideWith((Ref ref, String kind) async => feed),
      tmdbCandidatePageProvider.overrideWith((
        Ref ref,
        TmdbCandidatePageRequest request,
      ) async {
        requests?.add(request);
        return feed;
      }),
      tmdbSearchFeedProvider.overrideWith(
        (Ref ref, _SearchArgs args) async => const TmdbFeed<TmdbCard>.empty(),
      ),
      tmdbHeroItemsProvider.overrideWith(
        (Ref ref) async => const <TmdbHeroItem>[],
      ),
      tmdbTrendingProvider.overrideWith(
        (Ref ref, String kind) async => const <TmdbCard>[],
      ),
      tmdbModuleProvider.overrideWith(
        (Ref ref, module) async =>
            TmdbFeed<TmdbCard>(items: moduleItems, failure: TmdbFailureKind.ok),
      ),
      tmdbWatchProvidersProvider.overrideWith(
        (Ref ref) async =>
            const TmdbProviderCatalog(region: 'CN', items: <TmdbRef>[]),
      ),
      tmdbCompanyRefsProvider.overrideWith(
        (Ref ref) async => const <TmdbRef>[],
      ),
      visibleWatchHistoryProvider.overrideWithValue(const []),
      if (verticalDock) innerDisplayProvider.overrideWith((Ref ref) => true),
    ],
    child: _localizedApp(
      Scaffold(
        body: Builder(
          builder: (BuildContext context) => removeTop
              ? MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: const DiscoverView(),
                )
              : const DiscoverView(),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('Discover FAB opens the glass quick menu and starts search', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(707, 823);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_discoverHost());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey<String>('mg-fab')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('mg-fab')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('mg-fab-item-search')),
      findsOneWidget,
    );
    expect(find.text('搜索影视'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('mg-fab-item-search')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('discover-search-field')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey<String>('mg-fab')), findsNothing);
  });

  testWidgets('Discover FAB stays clear of the vertical dock', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(707, 823);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_discoverHost(verticalDock: true));
    await tester.pumpAndSettle();

    final Finder fab = find.byKey(const ValueKey<String>('mg-fab'));
    final BuildContext context = tester.element(fab);
    final Rect rect = tester.getRect(fab);
    expect(
      rect.right,
      lessThanOrEqualTo(707 - NavigationDock.verticalInsetOf(context) - 24),
    );
  });

  testWidgets('Discover candidate long press opens radial actions', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(707, 823);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final SemanticsHandle semantics = tester.ensureSemantics();

    await tester.pumpWidget(_discoverHost());
    await tester.pumpAndSettle();

    await tester.longPress(find.text('Movie Pick'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.bySemanticsLabel('查看详情'), findsOneWidget);
    expect(find.bySemanticsLabel('搜索同名'), findsOneWidget);
    expect(find.bySemanticsLabel('刷新推荐'), findsOneWidget);

    await tester.tapAt(const Offset(8, 8));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.bySemanticsLabel('查看详情'), findsNothing);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('Discover search field clears the status bar', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(707, 823);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 40);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_discoverHost(removeTop: true));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('mg-fab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('mg-fab-item-search')));
    await tester.pumpAndSettle();

    final Rect field = tester.getRect(
      find.byKey(const ValueKey<String>('discover-search-field')),
    );
    expect(field.top, greaterThanOrEqualTo(40));
  });

  testWidgets('Discover module long press opens radial actions', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(707, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final SemanticsHandle semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      _discoverHost(
        withCandidate: false,
        moduleItems: <TmdbCard>[_card('Pick')],
      ),
    );
    await tester.pumpAndSettle();

    final Finder moduleCard = find.text('Pick');
    expect(moduleCard, findsOneWidget);
    await tester.ensureVisible(moduleCard);
    await tester.pumpAndSettle();
    await tester.longPress(moduleCard);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.bySemanticsLabel('查看详情'), findsOneWidget);
    expect(find.bySemanticsLabel('搜索同名'), findsOneWidget);

    await tester.tapAt(const Offset(8, 8));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.bySemanticsLabel('查看详情'), findsNothing);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });

  testWidgets('Discover filter chips reload candidates with year and genre', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(707, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final List<TmdbCandidatePageRequest> requests =
        <TmdbCandidatePageRequest>[];

    await tester.pumpWidget(_discoverHost(requests: requests));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('discover-filter-bar')),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey<String>('discover-year-filter')),
        matching: find.text('2024'),
      ),
    );
    await tester.pumpAndSettle();
    expect(requests.last.year, TmdbDiscoverYear.y2024);
    expect(
      requests
          .lastWhere((TmdbCandidatePageRequest r) => r.kind == 'movie')
          .query['primary_release_year'],
      2024,
    );
    expect(
      requests
          .lastWhere((TmdbCandidatePageRequest r) => r.kind == 'tv')
          .query['first_air_date_year'],
      2024,
    );

    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey<String>('discover-genre-filter')),
        matching: find.text('科幻'),
      ),
    );
    await tester.pumpAndSettle();
    final TmdbCandidatePageRequest movieRequest = requests.lastWhere(
      (TmdbCandidatePageRequest r) => r.kind == 'movie',
    );
    final TmdbCandidatePageRequest tvRequest = requests.lastWhere(
      (TmdbCandidatePageRequest r) => r.kind == 'tv',
    );
    expect(movieRequest.genre, TmdbDiscoverGenre.scifi);
    expect(movieRequest.query['with_genres'], '878');
    expect(movieRequest.query['primary_release_year'], 2024);
    expect(tvRequest.genre, TmdbDiscoverGenre.scifi);
    expect(tvRequest.query['with_genres'], '10765');
    expect(tvRequest.query['first_air_date_year'], 2024);
    expect(tester.takeException(), isNull);
  });
}
