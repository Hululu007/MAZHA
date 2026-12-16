import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/catvod/catvod_repository.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/ui/explore/vod_all_view.dart';
import 'package:m3_catvod/ui/explore/vod_explore.dart';
import 'package:m3_catvod/ui/explore/vod_link_match.dart';
import 'package:m3_catvod/ui/explore/vod_poster_fan.dart';
import 'package:m3_catvod/ui/expressive/expressive_haptics.dart';
import 'package:m3_catvod/ui/home/home_view.dart';
import 'package:m3_catvod/ui/search/search_view.dart';
import 'package:m3_catvod/ui/subscription/subscription_view.dart';
import 'package:m3_catvod/ui/widgets/vod_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// P5-VOD-EXPLORE-R3：点播源 Explore 改造的纯逻辑 + widget 回归。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ExpressiveHaptics.resetForTest();
  });

  const TvBoxSite demo = TvBoxSite(
    key: 'csp_Demo',
    name: '示例源',
    type: 3,
    api: 'csp_Demo',
    searchable: 1,
  );

  Widget host(
    Widget child, {
    List<Override> overrides = const <Override>[],
  }) {
    return ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const <Locale>[Locale('zh'), Locale('en')],
        home: Scaffold(body: child),
      ),
    );
  }

  group('VodLinkMatch 地址匹配纯函数', () {
    test('looksLikeVodLinkInput 只对地址/配置输入生效', () {
      expect(looksLikeVodLinkInput('https://a.com/tvbox.json'), isTrue);
      expect(looksLikeVodLinkInput(' { "sites": [] } '), isTrue);
      expect(looksLikeVodLinkInput('www.example.com/tvbox.json'), isTrue);
      expect(looksLikeVodLinkInput('example.com'), isTrue);
      expect(looksLikeVodLinkInput('电影'), isFalse);
      expect(looksLikeVodLinkInput(''), isFalse);
    });

    test('已有 / 可添加 / 无效 / 无法识别 四态', () {
      final existing = matchVodLink(
        'https://a.com/tvbox.json',
        existingUrls: const <String>['https://a.com/tvbox.json'],
      );
      expect(existing.kind, VodLinkMatchKind.existing);
      expect(existing.title, '已有点播源');
      expect(existing.canManage, isTrue);
      expect(existing.actionLabel, '管理');

      final addable = matchVodLink(
        'https://b.com/sub.json',
        existingUrls: const <String>['https://a.com/tvbox.json'],
      );
      expect(addable.kind, VodLinkMatchKind.addable);
      expect(addable.title, '可添加点播源');
      expect(addable.canAdd, isTrue);
      expect(addable.message, contains('b.com'));
      expect(addable.actionLabel, '添加');

      final badScheme = matchVodLink('ftp://x.com/a', existingUrls: const []);
      expect(badScheme.kind, VodLinkMatchKind.invalid);
      expect(badScheme.title, '无效地址');

      final badJson = matchVodLink('{ not json', existingUrls: const []);
      expect(badJson.kind, VodLinkMatchKind.invalid);

      final noHost = matchVodLink('http://', existingUrls: const []);
      expect(noHost.kind, VodLinkMatchKind.invalid);

      final unknown = matchVodLink(
        'example.com/tvbox.json',
        existingUrls: const [],
      );
      expect(unknown.kind, VodLinkMatchKind.unrecognized);
      expect(unknown.title, '无法识别的地址');
      expect(unknown.message, contains('http'));
    });

    test('TVBox JSON 配置识别为可添加', () {
      final json = matchVodLink('{"sites": []}', existingUrls: const []);
      expect(json.kind, VodLinkMatchKind.addable);
    });
  });

  group('Explore 组件', () {
    test('分类配色按 typeId 稳定，深浅主题分开取色', () {
      final light = ColorScheme.fromSeed(
        seedColor: const Color(0xFF336699),
        brightness: Brightness.light,
      );
      final dark = ColorScheme.fromSeed(
        seedColor: const Color(0xFF336699),
        brightness: Brightness.dark,
      );
      final a = vodExplorePaletteOf(light, '1');
      final b = vodExplorePaletteOf(light, '1');
      final c = vodExplorePaletteOf(light, '2');
      expect(a.container, b.container);
      expect(a.onContainer, b.onContainer);
      expect(a.container, isNot(c.container));
      expect(a.container, isNot(vodExplorePaletteOf(dark, '1').container));
    });

    testWidgets('VodExploreHero 展示当前站源并可换源、查看全部', (tester) async {
      var changed = 0;
      var seeAll = 0;
      await tester.pumpWidget(
        host(
          SizedBox(
            width: 390,
            height: 520,
            child: VodExploreHero(
              siteName: '示例源',
              posters: const <Vod>[],
              onChangeSource: () => changed++,
              onSeeAll: () => seeAll++,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(VodPosterFan), findsOneWidget);
      expect(find.text('当前点播源'), findsOneWidget);
      expect(find.text('示例源'), findsOneWidget);
      expect(find.text('查看全部'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.byTooltip('返回'), findsNothing);

      await tester.tap(find.text('示例源'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(changed, 1);

      await tester.tap(find.text('查看全部'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(seeAll, 1);
    });

    testWidgets('VodExploreCategoryTile 渲染分类名与真实海报位并响应点击', (
      tester,
    ) async {
      var tapped = 0;
      await tester.pumpWidget(
        host(
          SizedBox(
            width: 300,
            height: 180,
            child: VodExploreCategoryTile(
              siteKey: 'csp_Demo',
              category: const VodCategory(typeId: '1', typeName: '电影'),
              onTap: () => tapped++,
            ),
          ),
          overrides: <Override>[
            catVodRepositoryProvider.overrideWithValue(_StubRepository()),
          ],
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('电影'), findsOneWidget);
      expect(find.byType(VodPosterFan), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('vod-fan-placeholder')),
        findsOneWidget,
      );
      await tester.tap(find.text('电影'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tapped, 1);
    });

    testWidgets('VodLinkCard 展示匹配结果并触发动作', (tester) async {
      var tapped = 0;
      await tester.pumpWidget(
        host(
          SizedBox(
            width: 360,
            child: VodLinkCard(
              title: '可添加点播源',
              message: '来自 a.com 的订阅地址',
              actionLabel: '添加',
              onAction: () => tapped++,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('可添加点播源'), findsOneWidget);
      expect(find.text('来自 a.com 的订阅地址'), findsOneWidget);
      expect(find.text('添加'), findsOneWidget);
      await tester.tap(find.text('可添加点播源'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(tapped, 1);
    });

    testWidgets('VodPosterWallCard 展示片名/备注/源名，无海报不虚构图片', (tester) async {
      await tester.pumpWidget(
        host(
          SizedBox(
            width: 140,
            height: 260,
            child: VodPosterWallCard(
              vod: const Vod(
                vodId: 'v1',
                vodName: '片一',
                vodRemarks: '更新至3集',
              ),
              siteName: '示例源',
              onTap: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('片一'), findsOneWidget);
      expect(find.text('更新至3集'), findsOneWidget);
      expect(find.text('示例源'), findsOneWidget);
      expect(find.byType(VodImage), findsNothing);
    });
  });

  testWidgets('点播源主页：Explore 头部 + 分类卡片 → 分类海报墙', (tester) async {
    tester.view.physicalSize = const Size(1200, 2700);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final repo = _StubRepository();
    await tester.pumpWidget(
      host(
        const HomeView(),
        overrides: <Override>[
          catVodRepositoryProvider.overrideWithValue(repo),
          subscriptionProvider.overrideWith(
            (ref) async => const TvBoxConfig(sites: <TvBoxSite>[demo]),
          ),
          homeContentProvider.overrideWith(
            (ref, siteKey) async => const HomeContent(
              categories: <VodCategory>[
                VodCategory(typeId: '1', typeName: '电影'),
              ],
              list: <Vod>[],
            ),
          ),
        ],
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(VodExploreHeaderSliver), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('示例源'), findsWidgets);
    expect(find.text('当前点播源'), findsOneWidget);
    expect(find.text('查看全部'), findsOneWidget);
    expect(find.text('电影'), findsOneWidget);

    await tester.tap(find.text('电影'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(CategoryListView), findsOneWidget);
    expect(find.byType(VodPosterWallSliver), findsOneWidget);
    expect(find.text('片一'), findsOneWidget);
    expect(find.text('示例源 · 已加载 1 部'), findsOneWidget);
  });

  testWidgets('查看全部：进入当前站源完整内容列表', (tester) async {
    tester.view.physicalSize = const Size(1200, 2700);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final repo = _StubRepository();
    await tester.pumpWidget(
      host(
        const HomeView(),
        overrides: <Override>[
          catVodRepositoryProvider.overrideWithValue(repo),
          subscriptionProvider.overrideWith(
            (ref) async => const TvBoxConfig(sites: <TvBoxSite>[demo]),
          ),
          homeContentProvider.overrideWith(
            (ref, siteKey) async => const HomeContent(
              categories: <VodCategory>[
                VodCategory(typeId: '1', typeName: '电影'),
              ],
              list: <Vod>[
                Vod(vodId: 'a', vodName: '片甲'),
                Vod(vodId: 'b', vodName: '片乙'),
              ],
            ),
          ),
        ],
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text('查看全部'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 150));

    expect(find.byType(VodAllView), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(VodAllView),
        matching: find.text('查看全部'),
      ),
      findsWidgets,
    );
    expect(find.text('示例源 · 共 2 部'), findsOneWidget);
    expect(find.text('片甲'), findsOneWidget);
    expect(find.text('片乙'), findsOneWidget);
  });

  testWidgets('搜索页：输入链接走真实地址匹配 LinkCard，不发起聚合搜索', (tester) async {
    await tester.pumpWidget(
      host(
        const SearchView(),
        overrides: <Override>[
          subscriptionProvider.overrideWith(
            (ref) async => const TvBoxConfig(sites: <TvBoxSite>[demo]),
          ),
          // 空关键词态会看当前源热词（homeContentProvider），给它一份空的真实数据，
          // 避免默认仓储去发起 20s 超时的网络请求（测试里会留下 pending timer）。
          homeContentProvider.overrideWith(
            (ref, siteKey) async => const HomeContent(
              categories: <VodCategory>[],
              list: <Vod>[],
            ),
          ),
        ],
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'https://a.com/tvbox.json');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(VodLinkCard), findsOneWidget);
    expect(find.text('可添加点播源'), findsOneWidget);
    expect(find.text('识别到输入的是地址/配置，不做片名搜索'), findsOneWidget);
  });

  testWidgets('订阅源页：预填地址显示匹配提示；清空后回到粘贴按钮', (tester) async {
    await tester.pumpWidget(
      host(
        const SubscriptionView(initialInput: 'https://a.com/tvbox.json'),
        overrides: <Override>[
          parsedConfigProvider.overrideWith((ref) async => null),
        ],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final TextField field = tester.widget<TextField>(
      find.byType(TextField).first,
    );
    expect(field.controller!.text, 'https://a.com/tvbox.json');
    expect(
      find.text('可添加点播源 · 来自 a.com 的订阅地址，添加后解析站点'),
      findsOneWidget,
    );
    expect(find.text('粘贴'), findsNothing);

    await tester.tap(find.byTooltip('清空输入'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(field.controller!.text, isEmpty);
    expect(find.text('粘贴'), findsOneWidget);
  });
}

class _StubRepository extends CatVodRepository {
  _StubRepository() : super(api: null);

  @override
  Future<CategoryContent> category({
    required String siteKey,
    required String tid,
    required int page,
    bool quick = false,
    Map<String, String> filters = const <String, String>{},
  }) async {
    return CategoryContent(
      page: page,
      pageCount: 1,
      limit: 1,
      total: 1,
      list: const <Vod>[
        Vod(vodId: 'v1', vodName: '片一', vodRemarks: '更新至3集'),
      ],
    );
  }
}
