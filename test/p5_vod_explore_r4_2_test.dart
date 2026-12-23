import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/catvod/catvod_repository.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/ui/explore/vod_explore.dart';
import 'package:m3_catvod/ui/expressive/expressive_motion.dart';
import 'package:m3_catvod/ui/home/home_view.dart';
import 'package:m3_catvod/ui/mine/mine_view.dart';
import 'package:m3_catvod/ui/system_overlay.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// P5-VOD-EXPLORE-R4.2：动态 hero 配色、分类页沉浸 pinned header + 排行列表、
/// 首页自适应分类网格、我的页 Wallet 状态面板。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ExpressiveHaptics.resetForTest();
    VodHeroColorStore.resetForTest();
  });

  test('顶部容器色：同站源稳定、换源取与上一个不同的色、深浅主题分开', () {
    final ColorScheme dark = ColorScheme.fromSeed(
      seedColor: const Color(0xFF0061A4),
      brightness: Brightness.dark,
    );
    final ColorScheme light = ColorScheme.fromSeed(
      seedColor: const Color(0xFF0061A4),
      brightness: Brightness.light,
    );
    final VodExplorePalette p1 = vodHeroPaletteOf(dark, 'site-a');
    expect(vodHeroPaletteOf(dark, 'site-a').container, p1.container);
    final VodExplorePalette p2 = vodHeroPaletteOf(dark, 'site-b');
    expect(p2.container, isNot(p1.container));
    final VodExplorePalette p3 = vodHeroPaletteOf(dark, 'site-c');
    expect(p3.container, isNot(p2.container));
    expect(vodHeroPaletteOf(light, 'site-a').container, isNot(p1.container));
    expect(
      VodHeroColorStore.pick(
        key: 'x',
        brightness: Brightness.dark,
        count: 1,
      ),
      0,
    );
    expect(
      VodHeroColorStore.pick(
        key: 'x',
        brightness: Brightness.dark,
        count: 0,
      ),
      0,
    );
  });

  testWidgets('VodExploreHero 顶部容器色随站源切换，同源重建稳定，状态栏样式跟随容器', (
    tester,
  ) async {
    Future<Color?> pumpHero(String siteKey, String siteName) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF0061A4),
              brightness: Brightness.dark,
            ),
          ),
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                padding: EdgeInsets.only(top: 64),
                size: Size(390, 844),
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: 390,
                  child: VodExploreHero(
                    siteKey: siteKey,
                    siteName: siteName,
                    posters: const <Vod>[],
                    onChangeSource: () {},
                    onSeeAll: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(MazhaSystemOverlayRegion), findsOneWidget);
      expect(tester.takeException(), isNull);
      for (final Container c in tester.widgetList<Container>(
        find.byType(Container),
      )) {
        final Decoration? d = c.decoration;
        if (d is BoxDecoration &&
            d.borderRadius ==
                const BorderRadius.vertical(bottom: Radius.circular(52))) {
          return d.color;
        }
      }
      return null;
    }

    final Color? a = await pumpHero('site-a', '片单┃');
    final Color? aAgain = await pumpHero('site-a', '片单┃');
    expect(a, isNotNull);
    expect(aAgain, a);
    final Color? b = await pumpHero('site-b', '玩偶┃');
    expect(b, isNotNull);
    expect(b, isNot(a));
  });

  testWidgets('分类页：SliverAppBar 顶部大圆角容器，上滚收缩并固定，下滚恢复', (tester) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    bool isBackSemantics(Widget w) =>
        w is Semantics && w.properties.label == '返回';

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          catVodRepositoryProvider.overrideWithValue(_PagedRepo()),
          subscriptionProvider.overrideWith(
            (ref) async => const TvBoxConfig(
              sites: <TvBoxSite>[
                TvBoxSite(
                  key: 's1',
                  name: '示例源',
                  type: 3,
                  api: 's1',
                  searchable: 1,
                ),
              ],
            ),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: <Locale>[Locale('zh'), Locale('en')],
          home: CategoryListView(siteKey: 's1', typeId: 't1', title: '自检分类'),
        ),
      ),
    );
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);

    final SliverAppBar bar = tester.widget<SliverAppBar>(
      find.byType(SliverAppBar),
    );
    expect(bar.pinned, isTrue);
    expect(bar.stretch, isTrue);
    expect(bar.expandedHeight, 288);
    expect(bar.clipBehavior, Clip.antiAlias);
    expect(
      (bar.shape! as RoundedRectangleBorder).borderRadius,
      const BorderRadius.vertical(bottom: Radius.circular(36)),
    );
    // R4.3：分类主体是自适应海报网格（排行行已被替换）。
    expect(find.byType(VodPosterWallSliver), findsOneWidget);
    expect(find.byType(VodPosterWallCard), findsWidgets);
    expect(find.text('影片1'), findsWidgets);
    expect(find.text('示例源 · 已加载 30 部'), findsOneWidget);

    final double yExpanded = tester.getCenter(find.text('自检分类')).dy;
    expect(yExpanded, greaterThan(150));

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();
    final double yCollapsed = tester.getCenter(find.text('自检分类')).dy;
    expect(yCollapsed, lessThan(yExpanded - 50));
    expect(yCollapsed, greaterThan(0));
    expect(find.text('自检分类'), findsOneWidget);
    expect(find.byWidgetPredicate(isBackSemantics), findsOneWidget);

    // 继续上滚：header 保持紧凑固定在屏顶，不整体滑走。
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -1200));
    await tester.pumpAndSettle();
    expect(find.byWidgetPredicate(isBackSemantics), findsOneWidget);
    expect(find.text('自检分类'), findsOneWidget);
    expect(tester.getCenter(find.text('自检分类')).dy, lessThan(120));

    // 下滚回到顶部：header 平滑恢复展开。
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 1800));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('自检分类')).dy, closeTo(yExpanded, 8));
  });

  testWidgets('首页分类网格按可用宽度自适应列数，hero 传入当前站源 key', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final List<VodCategory> cats = <VodCategory>[
      for (int i = 1; i <= 8; i++) VodCategory(typeId: '$i', typeName: '分类$i'),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          catVodRepositoryProvider.overrideWithValue(_PagedRepo()),
          subscriptionProvider.overrideWith(
            (ref) async => const TvBoxConfig(
              sites: <TvBoxSite>[
                TvBoxSite(
                  key: 's1',
                  name: '示例源',
                  type: 3,
                  api: 's1',
                  searchable: 1,
                ),
              ],
            ),
          ),
          homeContentProvider.overrideWith(
            (ref, siteKey) async =>
                HomeContent(categories: cats, list: const <Vod>[]),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: <Locale>[Locale('zh'), Locale('en')],
          home: Scaffold(body: HomeView()),
        ),
      ),
    );

    Future<int> columnsAt(double width) async {
      tester.view.physicalSize = Size(width, 800);
      await tester.pump();
      for (int i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);
      final SliverGrid grid = tester.widget<SliverGrid>(
        find.byType(SliverGrid).first,
      );
      final SliverGridDelegateWithFixedCrossAxisCount delegate =
          grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      return delegate.crossAxisCount;
    }

    expect(await columnsAt(390), 2); // (390-32)/272 = 1.32 → 2
    expect(await columnsAt(700), 3); // 668/272 = 2.46 → 3
    expect(await columnsAt(1200), 5); // 1168/272 = 4.29 → 5

    final VodExploreHeaderSliver hero = tester.widget<VodExploreHeaderSliver>(
      find.byType(VodExploreHeaderSliver),
    );
    expect(hero.siteKey, 's1');
  });

  testWidgets('我的页：P10-E 直播入口回归（重复外观/当前点播源移除，必要入口保留）', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const String rawName = '片单┃ <修复所有>';
    const TvBoxConfig config = TvBoxConfig(
      sites: <TvBoxSite>[
        TvBoxSite(
          key: 's1',
          name: rawName,
          type: 3,
          api: 's1',
          searchable: 1,
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          catVodRepositoryProvider.overrideWithValue(_PagedRepo()),
          subscriptionProvider.overrideWith((ref) async => config),
          parsedConfigProvider.overrideWith(
            (ref) async => const ParsedConfig(
              config: config,
              sourceUrl: 'https://example.com/tvbox.json',
              elapsedMs: 128,
            ),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: <Locale>[Locale('zh'), Locale('en')],
          home: Scaffold(body: MineView()),
        ),
      ),
    );
    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);

    // R1.2：当前点播源卡片已删除，站源名不再在 Mine 展示。
    expect(find.text(rawName), findsNothing);
    expect(find.text('当前点播源'), findsNothing);
    expect(find.text('运行概览'), findsNothing);
    expect(find.text('切换站源'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (Widget w) =>
            w is Semantics &&
            (w.properties.label ?? '').startsWith('切换站源'),
      ),
      findsNothing,
    );

    // P10-E 恢复直播入口；快捷卡区与下方重复外观入口仍不出现。
    expect(find.text('直播'), findsOneWidget);
    expect(find.text('外观'), findsNothing);
    expect(find.text('影视资源来源'), findsNothing);
    // R1.3：右上角只保留外观入口（图标按钮语义标签），搜索入口已删除。
    expect(find.byTooltip('外观'), findsOneWidget);
    expect(find.byTooltip('搜索'), findsNothing);

    // 两个分组标题 + 重新分组后的功能入口。
    expect(find.text('库'), findsOneWidget);
    expect(find.text('偏好'), findsOneWidget);
    expect(find.text('数据与同步'), findsOneWidget);
    expect(find.text('网盘'), findsOneWidget);
    expect(find.text('订阅源'), findsOneWidget);
    expect(find.text('播放设置'), findsOneWidget);
    expect(find.text('语言'), findsOneWidget);
    expect(find.text('站源运行时诊断'), findsOneWidget);
    expect(find.text('影视资料来源'), findsOneWidget);
    expect(find.text('关于 MAZHA'), findsOneWidget);

    // 入口均为同一套按压行（MotionPressable），不破坏点击能力。
    for (final String label in <String>['数据与同步', '网盘', '订阅源', '语言', '播放设置', '关于 MAZHA']) {
      expect(
        find.ancestor(
          of: find.text(label),
          matching: find.byType(MotionPressable),
        ),
        findsWidgets,
        reason: label,
      );
    }
    expect(tester.takeException(), isNull);
  });

  test('点播源页面不保留额外内容尾部留白（shellTailGap 不再叠 contentGap）', () {
    for (final String path in <String>[
      'lib/ui/home/home_view.dart',
      'lib/ui/explore/vod_all_view.dart',
    ]) {
      final String src = File(path).readAsStringSync();
      expect(
        RegExp(r'shellTailGap\(context,\s*contentGap').hasMatch(src),
        isFalse,
        reason: path,
      );
    }
  });
}

class _PagedRepo extends CatVodRepository {
  _PagedRepo() : super(api: null);

  @override
  Future<CategoryContent> category({
    required String siteKey,
    required String tid,
    required int page,
    bool quick = false,
    Map<String, String> filters = const <String, String>{},
  }) async {
    return CategoryContent(
      page: 1,
      pageCount: 1,
      limit: 30,
      total: 30,
      list: <Vod>[
        for (int i = 1; i <= 30; i++)
          Vod(vodId: 'v$i', vodName: '影片$i', vodRemarks: '更新至$i集'),
      ],
    );
  }
}
