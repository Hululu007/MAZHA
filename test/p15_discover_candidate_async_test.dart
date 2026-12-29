import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/l10n/ui_localizations.dart';
import 'package:m3_catvod/metadata/tmdb_card.dart';
import 'package:m3_catvod/metadata/tmdb_client.dart';
import 'package:m3_catvod/metadata/tmdb_diag.dart';
import 'package:m3_catvod/metadata/tmdb_discover_filter.dart';
import 'package:m3_catvod/providers/tmdb_image_providers.dart';
import 'package:m3_catvod/providers/tmdb_providers.dart';
import 'package:m3_catvod/ui/discover/discover_candidates.dart';
import 'package:m3_catvod/ui/discover/discover_explorer.dart';
import 'package:material_ui/material_ui.dart';

class _DelayedClient extends TmdbClient {
  _DelayedClient() : super(apiKey: 'fixture-key');

  @override
  Future<TmdbFeed<TmdbCard>> discover({
    required String kind,
    required Map<String, Object?> query,
    int page = 1,
    String sortBy = 'popularity.desc',
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return TmdbFeed<TmdbCard>(
      items: <TmdbCard>[TmdbCard(id: 11, kind: kind, title: 'Filtered $kind')],
      failure: TmdbFailureKind.ok,
    );
  }
}

class _Host extends StatefulWidget {
  const _Host();

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  TmdbDiscoverYear _year = TmdbDiscoverYear.any;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: <Widget>[
          TextButton(
            key: const ValueKey<String>('toggle-year'),
            onPressed: () => setState(() => _year = TmdbDiscoverYear.y2024),
            child: const Text('toggle'),
          ),
          Expanded(
            child: SingleChildScrollView(
              child: DiscoverCandidateSection(
                scope: DiscoverScope.all,
                year: _year,
                onOpen: (TmdbCard card) {},
              ),
            ),
          ),
        ],
      ),
    );
  }
}

void main() {
  testWidgets(
    'delayed discover and filter change keep candidate results without generic error',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tmdbImageBaseProvider.overrideWith((Ref ref) async => ''),
            tmdbClientProvider.overrideWithValue(_DelayedClient()),
          ],
          child: const MaterialApp(
            locale: Locale('zh', 'CN'),
            supportedLocales: AppStrings.supportedLocales,
            localizationsDelegates: <LocalizationsDelegate<dynamic>>[
              AppStrings.delegate,
              M3UiLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            home: _Host(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('Filtered movie'), findsOneWidget);
      expect(find.text('Filtered tv'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('toggle-year')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('TMDB 请求异常'), findsNothing);
      expect(find.text('Filtered movie'), findsOneWidget);
      expect(find.text('Filtered tv'), findsOneWidget);
    },
  );
}
