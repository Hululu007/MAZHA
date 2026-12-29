import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/l10n/ui_localizations.dart';
import 'package:m3_catvod/metadata/tmdb_client.dart';
import 'package:m3_catvod/metadata/tmdb_diag.dart';
import 'package:m3_catvod/metadata/tmdb_match.dart';
import 'package:m3_catvod/metadata/tmdb_models.dart';
import 'package:m3_catvod/metadata/tmdb_resolve_result.dart';
import 'package:m3_catvod/metadata/tmdb_worker_gateway.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/providers/playback_providers.dart';
import 'package:m3_catvod/providers/tmdb_providers.dart';
import 'package:m3_catvod/ui/detail/unified_detail_view.dart';

class _RetryClient extends TmdbClient {
  _RetryClient() : super(apiKey: 'fixture-key');

  int resolveCalls = 0;

  @override
  Future<TmdbResolveResult> resolveWithDiagnostics(TmdbQuery query) async {
    resolveCalls++;
    if (resolveCalls == 1) {
      return const TmdbResolveResult(
        failure: TmdbFailureKind.network,
        message: 'offline',
      );
    }
    return const TmdbResolveResult.found(
      TmdbInfo(
        id: 42,
        kind: TmdbKind.movie,
        title: 'Movie A',
        overview: 'Synopsis A',
      ),
    );
  }
}

class _NoWorkerGateway extends TmdbWorkerGateway {
  @override
  Future<TmdbInfo?> resolve({required String title, String year = ''}) async {
    return null;
  }
}

class _ThrowingWorkerGateway extends TmdbWorkerGateway {
  @override
  Future<TmdbInfo?> resolve({required String title, String year = ''}) async {
    throw StateError('worker unavailable');
  }
}

void main() {
  testWidgets('Detail shows classified TMDB error and retries on demand', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final _RetryClient client = _RetryClient();
    final ProviderContainer container = ProviderContainer(
      overrides: [
        detailProvider.overrideWith(
          (Ref ref, Object? query) async => const Vod(
            vodId: 'movie-a',
            vodName: 'Movie A',
            vodPlayFrom: 'Line A',
            vodPlayUrl: 'https://cdn.invalid/a.m3u8',
          ),
        ),
        tmdbClientProvider.overrideWithValue(client),
        tmdbApiKeyProvider.overrideWith((Ref ref) async => 'fixture-key'),
        tmdbWorkerGatewayProvider.overrideWithValue(_NoWorkerGateway()),
      ],
    );
    addTearDown(container.dispose);
    await container.read(playbackSettingsProvider.notifier).load();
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
          home: UnifiedDetailView(
            title: 'Movie A',
            year: '2024',
            hits: [
              AggregateHit(
                site: TvBoxSite(
                  key: 'site-a',
                  name: 'Site A',
                  type: 1,
                  api: 'https://a.invalid/api',
                ),
                vod: Vod(
                  vodId: 'movie-a',
                  vodName: 'Movie A',
                  vodPlayFrom: 'Line A',
                  vodPlayUrl: 'https://cdn.invalid/a.m3u8',
                ),
                configVersion: 'test',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('TMDB 资料加载失败（网络不可达）'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('detail-tmdb-retry')),
      findsOneWidget,
    );
    expect(client.resolveCalls, 1);

    await tester.tap(find.byKey(const ValueKey<String>('detail-tmdb-retry')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(client.resolveCalls, 2);
    expect(find.text('TMDB 资料加载失败（网络不可达）'), findsNothing);
    expect(find.textContaining('Synopsis A'), findsWidgets);
  });

  test('worker exception does not replace the direct TMDB failure', () async {
    final ProviderContainer container = ProviderContainer(
      overrides: [
        tmdbClientProvider.overrideWithValue(_RetryClient()),
        tmdbApiKeyProvider.overrideWith((Ref ref) async => 'fixture-key'),
        tmdbWorkerGatewayProvider.overrideWithValue(_ThrowingWorkerGateway()),
      ],
    );
    addTearDown(container.dispose);
    final TmdbResolveResult result = await container.read(
      tmdbResolveProvider(const TmdbQuery(title: 'Movie A')).future,
    );
    expect(result.failure, TmdbFailureKind.network);
    expect(result.hasError, isTrue);
  });
}
