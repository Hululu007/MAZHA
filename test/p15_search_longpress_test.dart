import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:m3_catvod/catvod/aggregate_search_coordinator.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/l10n/ui_localizations.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/providers/playback_providers.dart';
import 'package:m3_catvod/providers/tmdb_providers.dart';
import 'package:m3_catvod/ui/search/search_view.dart';

const TvBoxSite _siteA = TvBoxSite(
  key: 'siteA',
  name: 'Site A',
  type: 3,
  api: 'fixture-a',
  searchable: 1,
);

AggregateHit _hit(String title) {
  return AggregateHit(
    site: _siteA,
    vod: Vod(vodId: 'm1', vodName: title, vodYear: '2024', typeName: '动作片'),
    configVersion: 'test-version',
  );
}

SearchSession _session(String keyword) {
  return SearchSession(
    sessionId: 1,
    keyword: keyword,
    configVersion: 'test-version',
    sources: const <SourceSearchState>[
      SourceSearchState(
        sourceKey: 'siteA',
        sourceName: 'Site A',
        status: SourceSearchStatus.hasResults,
        resultCount: 1,
      ),
    ],
    hits: <AggregateHit>[_hit('Movie A')],
    done: true,
    elapsedMs: 12,
  );
}

void main() {
  testWidgets('Search result poster opens the shared radial actions', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(700, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final SemanticsHandle semantics = tester.ensureSemantics();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    int requests = 0;
    final ProviderContainer container = ProviderContainer(
      overrides: [
        subscriptionProvider.overrideWith(
          (Ref ref) async => const TvBoxConfig(sites: <TvBoxSite>[_siteA]),
        ),
        searchableSitesProvider.overrideWith(
          (Ref ref) => const <TvBoxSite>[_siteA],
        ),
        homeContentProvider.overrideWith(
          (Ref ref, String siteKey) async => const HomeContent(),
        ),
        configVersionProvider.overrideWithValue('test-version'),
        searchSessionProvider.overrideWith((Ref ref, String keyword) {
          requests += 1;
          return Stream<SearchSession>.value(_session(keyword));
        }),
        detailProvider.overrideWith(
          (Ref ref, DetailQuery query) async =>
              const Vod(vodId: 'm1', vodName: 'Movie A'),
        ),
        tmdbInfoProvider.overrideWith((Ref ref, Object? query) async => null),
        tmdbApiKeyProvider.overrideWith((Ref ref) async => ''),
      ],
    );
    addTearDown(container.dispose);
    await container.read(playbackSettingsProvider.notifier).load();
    container.read(searchIntentProvider.notifier).request('x');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('zh', 'CN'),
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: <LocalizationsDelegate<dynamic>>[
            AppStrings.delegate,
            M3UiLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: Scaffold(body: SearchView()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    await tester.pump(const Duration(milliseconds: 150));
    for (int i = 0; i < 6; i += 1) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('Movie A'), findsOneWidget);
    final int before = requests;

    await tester.longPress(find.text('Movie A'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.bySemanticsLabel('查看详情'), findsOneWidget);
    expect(find.bySemanticsLabel('搜索同名'), findsOneWidget);
    expect(find.bySemanticsLabel('重新搜索'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('重新搜索'), warnIfMissed: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(requests, greaterThan(before));
    semantics.dispose();
  });
}
