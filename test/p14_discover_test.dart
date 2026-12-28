import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/l10n/ui_localizations.dart';
import 'package:m3_catvod/metadata/tmdb_card.dart';
import 'package:m3_catvod/metadata/tmdb_client.dart';
import 'package:m3_catvod/metadata/tmdb_diag.dart';
import 'package:m3_catvod/metadata/tmdb_models.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/providers/discover_modules.dart';
import 'package:m3_catvod/providers/history_providers.dart';
import 'package:m3_catvod/providers/history_scope.dart';
import 'package:m3_catvod/providers/tmdb_providers.dart';
import 'package:m3_catvod/ui/discover/collection_providers.dart';
import 'package:m3_catvod/ui/discover/discover_explorer.dart';
import 'package:m3_catvod/ui/discover/discover_view.dart';
import 'package:m3_catvod/ui/expressive/expressive_chips.dart';
import 'package:m3_catvod/ui/expressive/expressive_icon_button.dart';
import 'package:m3_catvod/ui/expressive/expressive_loading.dart';
import 'package:material_ui/material_ui.dart';

typedef _SearchArgs = ({String query, String kind});

/// 仅暴露 discovery 测试需要的发现模块，避免测试时构建豆瓣等无关网络分区。
class _DiscoverTestAppearance extends AppearanceNotifier {
  @override
  AppearanceSettings build() =>
      const AppearanceSettings(discoverOrder: <String>['movie_trending']);
}

class _FixtureServer {
  _FixtureServer._(this._server, this.requests);

  final HttpServer _server;
  final List<Uri> requests;

  static Future<_FixtureServer> start(
    Future<void> Function(HttpRequest request) handle,
  ) async {
    final HttpServer server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    final _FixtureServer fixture = _FixtureServer._(server, <Uri>[]);
    server.listen((HttpRequest request) async {
      fixture.requests.add(request.uri);
      try {
        await handle(request);
      } on Object {
        try {
          request.response.statusCode = HttpStatus.internalServerError;
          await request.response.close();
        } on Object {
          // 测试服务已在 close(force: true) 后退出，忽略收尾错误。
        }
      }
    });
    return fixture;
  }

  String get baseUrl => 'http://127.0.0.1:${_server.port}/3';

  Future<void> close() => _server.close(force: true);
}

Future<void> _json(
  HttpRequest request,
  Object body, {
  int status = HttpStatus.ok,
}) async {
  request.response.statusCode = status;
  request.response.headers.contentType = ContentType.json;
  request.response.write(jsonEncode(body));
  await request.response.close();
}

TmdbCard _card(
  String title, {
  int id = 1,
  String kind = 'movie',
  String year = '2024',
  double vote = 8.1,
}) {
  return TmdbCard(
    id: id,
    kind: kind,
    title: title,
    year: year,
    voteAverage: vote,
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

Widget _discoverHost({
  String apiKey = 'fixture-key',
  required Future<TmdbFeed<TmdbCard>> Function(String kind) feed,
  required Future<TmdbFeed<TmdbCard>> Function(_SearchArgs args) search,
}) {
  final TmdbClient client = TmdbClient(apiKey: 'fixture-key');
  return ProviderScope(
    key: UniqueKey(),
    overrides: <Override>[
      appearanceProvider.overrideWith(_DiscoverTestAppearance.new),
      tmdbApiKeyProvider.overrideWith((Ref ref) async => apiKey),
      tmdbClientProvider.overrideWith((Ref ref) => client),
      tmdbFeedProvider.overrideWith((Ref ref, String kind) async => feed(kind)),
      tmdbCandidatePageProvider.overrideWith(
        (Ref ref, TmdbCandidatePageRequest request) async =>
            feed(request.kind),
      ),
      tmdbSearchFeedProvider.overrideWith(
        (Ref ref, _SearchArgs args) async => search(args),
      ),
      tmdbHeroItemsProvider.overrideWith(
        (Ref ref) async => const <TmdbHeroItem>[],
      ),
      tmdbTrendingProvider.overrideWith(
        (Ref ref, String kind) async => const <TmdbCard>[],
      ),
      tmdbModuleProvider.overrideWith(
        (Ref ref, module) async => const TmdbFeed<TmdbCard>.empty(),
      ),
      tmdbWatchProvidersProvider.overrideWith(
        (Ref ref) async =>
            const TmdbProviderCatalog(region: 'CN', items: <TmdbRef>[]),
      ),
      tmdbCompanyRefsProvider.overrideWith(
        (Ref ref) async => const <TmdbRef>[],
      ),
      visibleWatchHistoryProvider.overrideWithValue(const <WatchRecord>[]),
    ],
    child: _localizedApp(const Scaffold(body: DiscoverView())),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  group('TmdbClient.searchFeed 数据层', () {
    test('未配置凭据时不发请求并返回 notConfigured', () async {
      final _FixtureServer server = await _FixtureServer.start(
        (HttpRequest request) async => _json(request, <String, Object?>{}),
      );
      addTearDown(server.close);
      final TmdbClient client = TmdbClient(baseUrl: server.baseUrl);

      final TmdbFeed<TmdbCard> feed = await client.searchFeed(query: 'matrix');

      expect(feed.failure, TmdbFailureKind.notConfigured);
      expect(feed.items, isEmpty);
      expect(server.requests, isEmpty);
    });

    test('空白关键词直接返回 match 且不发请求', () async {
      final _FixtureServer server = await _FixtureServer.start(
        (HttpRequest request) async => _json(request, <String, Object?>{}),
      );
      addTearDown(server.close);
      final TmdbClient client = TmdbClient(
        apiKey: 'fixture-key',
        baseUrl: server.baseUrl,
      );

      final TmdbFeed<TmdbCard> feed = await client.searchFeed(query: '   ');

      expect(feed.failure, TmdbFailureKind.match);
      expect(feed.message, '请输入搜索关键词');
      expect(server.requests, isEmpty);
    });

    test('movie 搜索使用专用端点、语言与分页参数并映射卡片', () async {
      late Uri captured;
      final _FixtureServer server = await _FixtureServer.start((
        HttpRequest request,
      ) async {
        captured = request.uri;
        await _json(request, <String, Object?>{
          'page': 2,
          'results': <Object?>[
            <String, Object?>{
              'id': 603,
              'title': 'The Matrix',
              'release_date': '1999-03-31',
              'vote_average': 8.2,
              'overview': 'Neo',
            },
          ],
        });
      });
      addTearDown(server.close);
      final TmdbClient client = TmdbClient(
        apiKey: 'fixture-key',
        baseUrl: server.baseUrl,
      );

      final TmdbFeed<TmdbCard> feed = await client.searchFeed(
        query: '  matrix  ',
        kind: 'movie',
        page: 2,
      );

      expect(captured.path, '/3/search/movie');
      expect(captured.queryParameters['query'], 'matrix');
      expect(captured.queryParameters['language'], 'zh-CN');
      expect(captured.queryParameters['include_adult'], 'false');
      expect(captured.queryParameters['page'], '2');
      expect(captured.queryParameters['api_key'], 'fixture-key');
      expect(feed.failure, TmdbFailureKind.ok);
      expect(feed.items, hasLength(1));
      expect(feed.items.single.id, 603);
      expect(feed.items.single.kind, 'movie');
      expect(feed.items.single.title, 'The Matrix');
      expect(feed.items.single.year, '1999');
      expect(feed.items.single.voteAverage, 8.2);
      expect(feed.items.single.overview, 'Neo');
    });

    test('all 搜索走 multi 并跳过人物与缺少 media_type 的条目', () async {
      late Uri captured;
      final _FixtureServer server = await _FixtureServer.start((
        HttpRequest request,
      ) async {
        captured = request.uri;
        await _json(request, <String, Object?>{
          'results': <Object?>[
            <String, Object?>{'media_type': 'person', 'id': 1, 'name': 'Actor'},
            <String, Object?>{
              'media_type': 'movie',
              'id': 2,
              'title': 'Film',
              'release_date': '2020-01-01',
            },
            <String, Object?>{
              'media_type': 'tv',
              'id': 3,
              'name': 'Show',
              'first_air_date': '2023-02-01',
            },
            <String, Object?>{'id': 4, 'title': 'Untyped'},
          ],
        });
      });
      addTearDown(server.close);
      final TmdbClient client = TmdbClient(
        apiKey: 'fixture-key',
        baseUrl: server.baseUrl,
      );

      final TmdbFeed<TmdbCard> feed = await client.searchFeed(query: 'lost');

      expect(captured.path, '/3/search/multi');
      expect(feed.failure, TmdbFailureKind.ok);
      expect(feed.items.map((TmdbCard card) => card.kind), <String>[
        'movie',
        'tv',
      ]);
      expect(feed.items.map((TmdbCard card) => card.title), <String>[
        'Film',
        'Show',
      ]);
      expect(feed.items.last.year, '2023');
    });

    test('tv 搜索走专用端点并解析 name 与 first_air_date', () async {
      late Uri captured;
      final _FixtureServer server = await _FixtureServer.start((
        HttpRequest request,
      ) async {
        captured = request.uri;
        await _json(request, <String, Object?>{
          'results': <Object?>[
            <String, Object?>{
              'id': 42,
              'name': 'Severance',
              'first_air_date': '2022-02-18',
              'vote_average': 8.7,
            },
          ],
        });
      });
      addTearDown(server.close);
      final TmdbClient client = TmdbClient(
        apiKey: 'fixture-key',
        baseUrl: server.baseUrl,
      );

      final TmdbFeed<TmdbCard> feed = await client.searchFeed(
        query: 'severance',
        kind: 'tv',
      );

      expect(captured.path, '/3/search/tv');
      expect(feed.failure, TmdbFailureKind.ok);
      expect(feed.items.single.kind, 'tv');
      expect(feed.items.single.title, 'Severance');
      expect(feed.items.single.year, '2022');
    });

    test('空结果返回 match；响应缺少 results 返回 parse', () async {
      int call = 0;
      final _FixtureServer server = await _FixtureServer.start((
        HttpRequest request,
      ) async {
        call++;
        await _json(
          request,
          call == 1
              ? <String, Object?>{'results': <Object?>[]}
              : <String, Object?>{'page': 1},
        );
      });
      addTearDown(server.close);
      final TmdbClient client = TmdbClient(
        apiKey: 'fixture-key',
        baseUrl: server.baseUrl,
      );

      final TmdbFeed<TmdbCard> empty = await client.searchFeed(query: 'none');
      expect(empty.failure, TmdbFailureKind.match);
      expect(empty.message, '没有找到匹配的影视资料');
      expect(empty.items, isEmpty);

      final TmdbFeed<TmdbCard> malformed = await client.searchFeed(
        query: 'malformed',
      );
      expect(malformed.failure, TmdbFailureKind.parse);
      expect(malformed.message, '响应缺少 results 数组');
    });

    test('自定义凭据 401 时回退内置凭据而且只重试一次', () async {
      final _FixtureServer server = await _FixtureServer.start((
        HttpRequest request,
      ) async {
        final String key = request.uri.queryParameters['api_key'] ?? '';
        if (key == 'fallback-key') {
          await _json(request, <String, Object?>{
            'results': <Object?>[
              <String, Object?>{
                'id': 9,
                'title': 'Fallback Film',
                'media_type': 'movie',
                'release_date': '2021-04-01',
              },
            ],
          });
        } else {
          await _json(request, <String, Object?>{
            'status_message': 'Invalid API key',
          }, status: HttpStatus.unauthorized);
        }
      });
      addTearDown(server.close);
      final TmdbClient client = TmdbClient(
        apiKey: 'bad-key',
        fallbackApiKey: 'fallback-key',
        baseUrl: server.baseUrl,
      );

      final TmdbFeed<TmdbCard> feed = await client.searchFeed(query: 'matrix');

      expect(server.requests, hasLength(2));
      expect(
        server.requests.map((Uri uri) => uri.queryParameters['api_key']),
        <String>['bad-key', 'fallback-key'],
      );
      expect(feed.failure, TmdbFailureKind.ok);
      expect(feed.usedFallback, isTrue);
      expect(feed.message, contains('自定义凭据已失效'));
      expect(feed.items.single.title, 'Fallback Film');
    });

    test('非 401 的 HTTP 失败归为 http 且不走兜底', () async {
      final _FixtureServer server = await _FixtureServer.start(
        (HttpRequest request) async => _json(request, <String, Object?>{
          'status_message': 'server error',
        }, status: HttpStatus.internalServerError),
      );
      addTearDown(server.close);
      final TmdbClient client = TmdbClient(
        apiKey: 'bad-key',
        fallbackApiKey: 'fallback-key',
        baseUrl: server.baseUrl,
      );

      final TmdbFeed<TmdbCard> feed = await client.searchFeed(query: 'matrix');

      expect(feed.failure, TmdbFailureKind.http);
      expect(feed.items, isEmpty);
      expect(server.requests, hasLength(1));
    });
  });

  group('发现页组件', () {
    testWidgets('范围条是单选 filter，搜索按钮的标签随开关切换', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final List<DiscoverScope> changes = <DiscoverScope>[];
      int toggles = 0;

      await tester.pumpWidget(
        _localizedApp(
          Scaffold(
            body: DiscoverScopeBar(
              scope: DiscoverScope.all,
              onScopeChanged: changes.add,
              searching: false,
              onToggleSearch: () => toggles++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final ExpressiveChipGroup<DiscoverScope> group = tester
          .widget<ExpressiveChipGroup<DiscoverScope>>(
            find.byType(ExpressiveChipGroup<DiscoverScope>),
          );
      expect(group.selected, <DiscoverScope>{DiscoverScope.all});
      expect(group.mode, ExpressiveChipGroupMode.single);
      expect(group.role, ExpressiveChipRole.filter);

      final Finder toggle = find.byKey(
        const ValueKey<String>('discover-search-toggle'),
      );
      expect(tester.getSize(toggle), const Size(48, 48));
      expect(tester.widget<ExpressiveIconButton>(toggle).label, '搜索');
      // 搜索开关位于 chip 组左侧，内屏右侧竖向 dock 不会把它盖住。
      expect(
        tester.getCenter(toggle).dx,
        lessThan(tester.getCenter(find.text('全部')).dx),
      );
      await tester.tap(toggle);
      expect(toggles, 1);

      await tester.tap(find.text('电影'));
      expect(changes, <DiscoverScope>[DiscoverScope.movie]);

      await tester.pumpWidget(
        _localizedApp(
          Scaffold(
            body: DiscoverScopeBar(
              scope: DiscoverScope.movie,
              onScopeChanged: changes.add,
              searching: true,
              onToggleSearch: () => toggles++,
            ),
          ),
        ),
      );
      expect(tester.widget<ExpressiveIconButton>(toggle).label, '关闭搜索');
    });

    testWidgets('搜索框支持输入、清除与键盘搜索提交', (WidgetTester tester) async {
      final TextEditingController controller = TextEditingController();
      final FocusNode focus = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focus.dispose);
      final List<String> changed = <String>[];
      final List<String> submitted = <String>[];
      int clears = 0;

      await tester.pumpWidget(
        _localizedApp(
          Scaffold(
            body: DiscoverSearchBar(
              controller: controller,
              focusNode: focus,
              onChanged: changed.add,
              onSubmitted: submitted.add,
              onClear: () {
                clears++;
                controller.clear();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final Finder field = find.byKey(
        const ValueKey<String>('discover-search-field'),
      );
      final Finder clear = find.byKey(
        const ValueKey<String>('discover-search-clear'),
      );
      expect(field, findsOneWidget);
      expect(clear, findsNothing);

      await tester.enterText(field, 'matrix');
      await tester.pump();
      expect(changed.last, 'matrix');
      expect(clear, findsOneWidget);
      expect(tester.getSize(clear).width, greaterThanOrEqualTo(48));

      await tester.tap(clear);
      await tester.pump();
      expect(clears, 1);
      expect(controller.text, isEmpty);
      expect(clear, findsNothing);

      await tester.enterText(field, 'severance');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      expect(submitted.last, 'severance');
    });

    testWidgets('候选网格按宽度换列、语义不暴露子节点且点击回调卡片', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final SemanticsHandle semantics = tester.ensureSemantics();
      final List<TmdbCard> opened = <TmdbCard>[];
      final List<TmdbCard> cards = <TmdbCard>[
        _card('Alpha', id: 1),
        _card('Beta', id: 2),
        _card('Gamma', id: 3),
      ];

      await tester.pumpWidget(
        _localizedApp(
          Scaffold(
            body: SingleChildScrollView(
              child: DiscoverCandidateGrid(cards: cards, onOpen: opened.add),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsLabel('Alpha · 电影 · 2024 · TMDB 8.1'),
        findsOneWidget,
      );
      final Offset alphaSmall = tester.getTopLeft(find.text('Alpha'));
      final Offset betaSmall = tester.getTopLeft(find.text('Beta'));
      final Offset gammaSmall = tester.getTopLeft(find.text('Gamma'));
      expect(betaSmall.dx, greaterThan(alphaSmall.dx));
      expect(gammaSmall.dx, closeTo(alphaSmall.dx, 0.5));
      expect(gammaSmall.dy, greaterThan(alphaSmall.dy));

      await tester.tap(find.text('Alpha'));
      expect(opened.single.title, 'Alpha');

      tester.view.physicalSize = const Size(1000, 800);
      await tester.pump();
      final Offset alphaWide = tester.getTopLeft(find.text('Alpha'));
      final Offset betaWide = tester.getTopLeft(find.text('Beta'));
      final Offset gammaWide = tester.getTopLeft(find.text('Gamma'));
      expect(betaWide.dx, greaterThan(alphaWide.dx));
      expect(gammaWide.dx, greaterThan(betaWide.dx));
      expect(gammaWide.dy, closeTo(alphaWide.dy, 0.5));
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });

    testWidgets('候选骨架网格按宽度自适应且不朗读书屏占位', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final SemanticsHandle semantics = tester.ensureSemantics();

      await tester.pumpWidget(
        _localizedApp(
          const Scaffold(body: DiscoverCandidateSkeletonGrid(count: 4)),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byType(ExpressiveSkeleton), findsNWidgets(12));
      expect(
        tester.getCenter(find.byType(ExpressiveSkeleton).first).dx,
        greaterThan(0),
      );
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  });

  group('发现页就地搜索集成', () {
    testWidgets('搜索打开后隐藏旧内容，防抖提交、随范围重查并可关闭恢复', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(707, 823);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final List<_SearchArgs> calls = <_SearchArgs>[];
      final TmdbFeed<TmdbCard> movieFeed = TmdbFeed<TmdbCard>(
        items: <TmdbCard>[_card('Movie Pick', id: 1)],
      );
      final TmdbFeed<TmdbCard> tvFeed = TmdbFeed<TmdbCard>(
        items: <TmdbCard>[_card('Series Pick', id: 2, kind: 'tv')],
      );

      await tester.pumpWidget(
        _discoverHost(
          feed: (String kind) async => kind == 'movie' ? movieFeed : tvFeed,
          search: (_SearchArgs args) async {
            calls.add(args);
            return TmdbFeed<TmdbCard>(
              items: <TmdbCard>[
                _card(
                  'Result ${args.query} ${args.kind}',
                  id: 10,
                  kind: args.kind == 'tv' ? 'tv' : 'movie',
                ),
              ],
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('发现候选'), findsOneWidget);
      expect(find.text('Movie Pick'), findsOneWidget);
      expect(find.text('Series Pick'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('discover-search-field')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('discover-search-toggle')),
      );
      await tester.pumpAndSettle();

      final Finder field = find.byKey(
        const ValueKey<String>('discover-search-field'),
      );
      expect(field, findsOneWidget);
      expect(find.text('本周精选'), findsNothing);
      expect(find.text('发现候选'), findsNothing);
      expect(find.text('输入片名，查找 TMDB 影视资料。'), findsOneWidget);

      await tester.enterText(field, '  matrix  ');
      await tester.pump();
      expect(find.text('正在搜索 TMDB…'), findsOneWidget);
      expect(calls, isEmpty);

      await tester.pump(const Duration(milliseconds: 449));
      expect(calls, isEmpty);
      await tester.pump(const Duration(milliseconds: 2));
      await tester.pumpAndSettle();
      expect(calls, hasLength(1));
      expect(calls.single.query, 'matrix');
      expect(calls.single.kind, 'all');
      expect(find.text('Result matrix all'), findsOneWidget);

      await tester.tap(find.text('剧集'));
      await tester.pumpAndSettle();
      expect(calls, hasLength(2));
      expect(calls.last.query, 'matrix');
      expect(calls.last.kind, 'tv');
      expect(find.text('Result matrix tv'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey<String>('discover-search-toggle')),
      );
      await tester.pumpAndSettle();
      expect(field, findsNothing);
      expect(find.text('本周精选'), findsOneWidget);
      // 关闭搜索保留当前范围：只显示剧集候选，不显示电影候选。
      expect(find.text('Series Pick'), findsOneWidget);
      expect(find.text('Movie Pick'), findsNothing);

      await tester.tap(find.text('全部'));
      await tester.pumpAndSettle();
      expect(find.text('Movie Pick'), findsOneWidget);
      expect(find.text('Series Pick'), findsOneWidget);
    });

    testWidgets('窄屏首屏范围条在继续观看之前且仍在屏幕内', (WidgetTester tester) async {
      // 368.8×905.1dp：外屏/窄分屏下常驻导航会贴在底部。范围条紧贴 hero，
      // 才能保证首屏可见、不被继续观看挤到底部导航后面。
      tester.view.physicalSize = const Size(968, 2376);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _discoverHost(
          feed: (String kind) async => const TmdbFeed<TmdbCard>.empty(),
          search: (_SearchArgs args) async => const TmdbFeed<TmdbCard>.empty(),
        ),
      );
      await tester.pumpAndSettle();

      final Rect scope = tester.getRect(find.byType(DiscoverScopeBar));
      expect(scope.top, greaterThanOrEqualTo(0));
      // 首屏高度 905.1dp；hero 占 62%，范围条应落在 hero 之后、首屏之内。
      expect(scope.top, lessThan(680));
      expect(scope.bottom, lessThanOrEqualTo(905));
      expect(tester.takeException(), isNull);
    });

    testWidgets('搜索空结果展示空态提示且不给重试按钮', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(707, 823);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _discoverHost(
          feed: (String kind) async => const TmdbFeed<TmdbCard>.empty(),
          search: (_SearchArgs args) async => const TmdbFeed<TmdbCard>(
            items: <TmdbCard>[],
            failure: TmdbFailureKind.match,
            message: '',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('discover-search-toggle')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('discover-search-field')),
        'nothing',
      );
      await tester.pump(const Duration(milliseconds: 460));
      await tester.pumpAndSettle();

      expect(find.text('没有找到匹配的影视资料'), findsOneWidget);
      expect(find.text('重试'), findsNothing);
    });

    testWidgets('搜索失败可在原地重试且未配置凭据时不显示搜索入口', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(707, 823);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      int attempts = 0;

      await tester.pumpWidget(
        _discoverHost(
          feed: (String kind) async => const TmdbFeed<TmdbCard>.empty(),
          search: (_SearchArgs args) async {
            attempts++;
            if (attempts == 1) {
              return const TmdbFeed<TmdbCard>(
                items: <TmdbCard>[],
                failure: TmdbFailureKind.network,
                message: 'offline',
              );
            }
            return TmdbFeed<TmdbCard>(
              items: <TmdbCard>[_card('Recovered', id: 33)],
            );
          },
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('discover-search-toggle')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('discover-search-field')),
        'lost',
      );
      await tester.pump(const Duration(milliseconds: 460));
      await tester.pumpAndSettle();

      expect(find.text('TMDB 网络不可达 NETWORK · offline'), findsOneWidget);
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(find.text('Recovered'), findsOneWidget);

      await tester.pumpWidget(
        _discoverHost(
          apiKey: '',
          feed: (String kind) async => const TmdbFeed<TmdbCard>.empty(),
          search: (_SearchArgs args) async => const TmdbFeed<TmdbCard>.empty(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('还没有配置 TMDB'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('discover-search-toggle')),
        findsNothing,
      );
    });
  });
}
