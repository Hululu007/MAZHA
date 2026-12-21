import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/aggregate_search_coordinator.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/catvod/catvod_repository.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/providers/subscription_providers.dart';
import 'package:m3_catvod/theme/app_theme.dart';
import 'package:m3_catvod/theme/theme_style.dart';
import 'package:m3_catvod/ui/explore/vod_all_view.dart';
import 'package:m3_catvod/ui/explore/vod_explore.dart';
import 'package:m3_catvod/ui/explore/vod_poster_fan.dart';
import 'package:m3_catvod/ui/expressive/expressive_badge.dart';
import 'package:m3_catvod/ui/expressive/expressive_motion.dart';
import 'package:m3_catvod/ui/home/home_view.dart';
import 'package:m3_catvod/ui/live/live_view.dart';
import 'package:m3_catvod/ui/mine/mine_view.dart';
import 'package:m3_catvod/ui/search/search_view.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:m3_catvod/ui/system_overlay.dart';
import 'package:m3_catvod/ui/theme/liquid_glass_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// P5-VOD-EXPLORE-R4.3：BunPod 对齐的首页可收缩顶栏 / 海报 Hero / 海报网格 /
/// 搜索胶囊上标与底板 / Mine 订阅源大状态面板 / 液态玻璃三档 / 全局转场规范。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ExpressiveHaptics.resetForTest();
    VodHeroColorStore.resetForTest();
  });

  const TvBoxSite site = TvBoxSite(
    key: 's1',
    name: '示例源',
    type: 3,
    api: 's1',
    searchable: 1,
  );
  const TvBoxConfig config = TvBoxConfig(sites: <TvBoxSite>[site]);

  Widget host(
    Widget child, {
    List<Override> overrides = const <Override>[],
    ThemeData? theme,
  }) {
    return ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: theme,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const <Locale>[Locale('zh'), Locale('en')],
        home: Scaffold(body: child),
      ),
    );
  }

  List<Vod> vodsWithPics(int count, {String prefix = 'v'}) {
    return <Vod>[
      for (int i = 1; i <= count; i++)
        Vod(
          vodId: '$prefix$i',
          vodName: '影片$i',
          vodPic: 'https://img.test/$prefix$i.jpg',
          vodRemarks: '更新至$i集',
        ),
    ];
  }

  Future<int> firstRowCards(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 900);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final List<Element> cards = find
        .byType(VodPosterWallCard)
        .evaluate()
        .toList();
    final double top =
        (cards.first.renderObject! as RenderBox).localToGlobal(Offset.zero).dy;
    int count = 0;
    for (final Element e in cards) {
      final double y =
          (e.renderObject! as RenderBox).localToGlobal(Offset.zero).dy;
      if ((y - top).abs() < 0.5) count++;
    }
    return count;
  }

  group('全局页面转场规范', () {
    test('Android 使用 BunPod 同款 FadeForwards，并显式传入页面底色', () {
      final ColorScheme dark = ColorScheme.fromSeed(
        seedColor: const Color(0xFF0061A4),
        brightness: Brightness.dark,
      );
      final ThemeData theme = buildAppTheme(
        colorScheme: dark,
        brightness: Brightness.dark,
      );
      final PageTransitionsTheme pt = theme.pageTransitionsTheme;
      final PageTransitionsBuilder? android =
          pt.builders[TargetPlatform.android];
      expect(android, isA<FadeForwardsPageTransitionsBuilder>());
      expect(
        (android! as FadeForwardsPageTransitionsBuilder).backgroundColor,
        SurfaceLevel.page.colorOf(dark),
      );
      expect(
        const FadeForwardsPageTransitionsBuilder().transitionDuration,
        const Duration(milliseconds: 450),
      );
      // iOS / 其它平台不显式覆盖，沿用 material_ui 默认回退。
      expect(pt.builders.containsKey(TargetPlatform.iOS), isFalse);
      expect(pt.builders.containsKey(TargetPlatform.macOS), isFalse);
    });
  });

  group('首页可收缩顶栏', () {
    testWidgets('展开 → 上滚收缩并固定 → 下滚恢复', (tester) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final List<VodCategory> cats = <VodCategory>[
        for (int i = 1; i <= 12; i++)
          VodCategory(typeId: 'c$i', typeName: '分类$i'),
      ];
      await tester.pumpWidget(
        host(
          const HomeView(),
          overrides: <Override>[
            catVodRepositoryProvider.overrideWithValue(
              _StubRepo(const <Vod>[]),
            ),
            subscriptionProvider.overrideWith((ref) async => config),
            homeContentProvider.overrideWith(
              (ref, siteKey) async =>
                  HomeContent(categories: cats, list: const <Vod>[]),
            ),
          ],
        ),
      );
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);

      double headerHeight() => tester
          .getSize(
            find.descendant(
              of: find.byType(VodExploreHeaderSliver),
              matching: find.byType(MazhaSystemOverlayRegion),
            ),
          )
          .height;

      expect(headerHeight(), closeTo(kVodExploreHeaderExpanded, 0.5));
      expect(find.text('查看全部'), findsOneWidget);

      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
      expect(headerHeight(), closeTo(kVodExploreHeaderCompact, 0.5));
      // 紧凑栏保留标题与「全部」入口，内容是同一份站源名。
      expect(
        find.byWidgetPredicate(
          (Widget w) =>
              w is Semantics &&
              (w.properties.label ?? '') == '切换点播源：示例源',
        ),
        findsWidgets,
      );
      expect(
        find.byWidgetPredicate(
          (Widget w) =>
              w is Semantics && (w.properties.label ?? '') == '查看全部',
        ),
        findsWidgets,
      );
      // 紧凑栏出现「全部」文字入口。
      expect(find.text('全部'), findsOneWidget);

      // 继续上滚仍然固定在屏顶（pinned）。
      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, -800),
      );
      await tester.pumpAndSettle();
      expect(headerHeight(), closeTo(kVodExploreHeaderCompact, 0.5));

      // 回到顶部：展开高度恢复。
      await tester.drag(
        find.byType(CustomScrollView).first,
        const Offset(0, 3000),
      );
      await tester.pumpAndSettle();
      expect(headerHeight(), closeTo(kVodExploreHeaderExpanded, 0.5));
    });
  });

  group('首页 → 分类共享元素转场', () {
    testWidgets('Hero 标签连续、目标页首帧携带初始海报、返回恢复', (tester) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final List<Vod> catVods = vodsWithPics(6);
      await tester.pumpWidget(
        host(
          const HomeView(),
          overrides: <Override>[
            catVodRepositoryProvider.overrideWithValue(_StubRepo(catVods)),
            subscriptionProvider.overrideWith((ref) async => config),
            homeContentProvider.overrideWith(
              (ref, siteKey) async => HomeContent(
                categories: const <VodCategory>[
                  VodCategory(typeId: 't1', typeName: '电影'),
                ],
                list: vodsWithPics(4, prefix: 'h'),
              ),
            ),
          ],
        ),
      );
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);

      // 首页分类卡扇组已经挂上共享 Hero 标签。
      expect(
        find.byWidgetPredicate(
          (Widget w) => w is Hero && w.tag == 'vod-cat-s1-t1-0',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('电影'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.takeException(), isNull);
      expect(find.byType(CategoryListView), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final CategoryListView page = tester.widget<CategoryListView>(
        find.byType(CategoryListView),
      );
      expect(page.initialVods, isNotEmpty);
      expect(page.initialVods.first.vodId, 'v1');
      // 目标页扇组使用同前缀 Hero 标签，替换动作衔接。
      expect(
        find.byWidgetPredicate(
          (Widget w) => w is Hero && w.tag == 'vod-cat-s1-t1-0',
        ),
        findsOneWidget,
      );
      final VodPosterFan fan = tester.widget<VodPosterFan>(
        find
            .descendant(
              of: find.byType(CategoryListView),
              matching: find.byType(VodPosterFan),
            )
            .first,
      );
      expect(fan.heroTagPrefix, 'vod-cat-s1-t1');
      expect(fan.vods.first.vodId, 'v1');
      expect(find.byType(VodPosterWallSliver), findsOneWidget);
      expect(find.byType(VodPosterWallCard), findsWidgets);

      // 返回：回到首页，转场状态不残留。
      await tester.tap(
        find.byWidgetPredicate(
          (Widget w) =>
              w is Semantics && (w.properties.label ?? '') == '返回',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HomeView), findsOneWidget);
      expect(find.byType(CategoryListView), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('查看全部 / 分类页海报网格', () {
    testWidgets('查看全部：统一沉浸头部 + 分类胶囊 + 真实海报扇 + 网格随宽度自适应', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final List<Vod> items = vodsWithPics(40, prefix: 'a');
      final HomeContent home = HomeContent(
        categories: const <VodCategory>[
          VodCategory(typeId: 'c1', typeName: '电影'),
          VodCategory(typeId: 'c2', typeName: '剧集'),
        ],
        list: items,
      );
      await tester.pumpWidget(
        host(
          const VodAllView(siteKey: 's1', siteName: '示例源'),
          overrides: <Override>[
            catVodRepositoryProvider.overrideWithValue(
              _StubRepo(const <Vod>[]),
            ),
            subscriptionProvider.overrideWith((ref) async => config),
            homeContentProvider.overrideWith((ref, siteKey) async => home),
          ],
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
      expect(find.text('查看全部'), findsOneWidget);
      expect(find.text('示例源 · 共 40 部'), findsOneWidget);
      expect(find.text('电影'), findsOneWidget);
      expect(find.text('剧集'), findsOneWidget);
      expect(find.byType(VodPosterWallSliver), findsOneWidget);
      final SliverGrid grid = tester.widget<SliverGrid>(
        find.byType(SliverGrid),
      );
      final SliverGridDelegateWithMaxCrossAxisExtent delegate =
          grid.gridDelegate as SliverGridDelegateWithMaxCrossAxisExtent;
      expect(delegate.maxCrossAxisExtent, 148);
      expect(delegate.mainAxisSpacing, 16);
      expect(delegate.crossAxisSpacing, 12);
      expect(delegate.childAspectRatio, 0.54);

      // crossAxisCount = ceil((width - 32) / (148 + 12))
      expect(await firstRowCards(tester, 390), 3);
      expect(tester.takeException(), isNull);
      expect(await firstRowCards(tester, 800), 5);
      expect(tester.takeException(), isNull);
      expect(await firstRowCards(tester, 1200), 8);
      expect(tester.takeException(), isNull);
    });

    testWidgets('分类页：头部收缩/恢复 + 海报网格自适应 3/5/8 列', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(390, 900);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        host(
          const CategoryListView(
            siteKey: 's1',
            typeId: 't1',
            title: '自检分类',
          ),
          overrides: <Override>[
            catVodRepositoryProvider.overrideWithValue(
              _StubRepo(vodsWithPics(40)),
            ),
            subscriptionProvider.overrideWith((ref) async => config),
          ],
        ),
      );
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);
      expect(find.byType(VodPosterWallSliver), findsOneWidget);
      expect(find.byType(VodPosterWallCard), findsWidgets);

      final double yExpanded = tester.getCenter(find.text('自检分类')).dy;
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pumpAndSettle();
      final double yCollapsed = tester.getCenter(find.text('自检分类')).dy;
      expect(yCollapsed, lessThan(yExpanded - 50));
      expect(yCollapsed, greaterThan(0));
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 1800));
      await tester.pumpAndSettle();
      expect(tester.getCenter(find.text('自检分类')).dy, closeTo(yExpanded, 8));

      // 回到顶部后再量列数（避免头部收缩影响首行可见性）。
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 3000));
      await tester.pumpAndSettle();
      expect(await firstRowCards(tester, 390), 3);
      expect(await firstRowCards(tester, 800), 5);
      expect(await firstRowCards(tester, 1200), 8);
    });
  });

  group('搜索页胶囊与结果区', () {
    testWidgets('结果区自绘主题底色（非纯黑），胶囊徽章挂在按压层外侧', (tester) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final SearchSession session = const SearchSession(
        sessionId: 1,
        keyword: '测试',
        configVersion: 'v1',
        sources: <SourceSearchState>[
          SourceSearchState(
            sourceKey: 's1',
            sourceName: '示例源',
            status: SourceSearchStatus.hasResults,
            resultCount: 12,
          ),
        ],
        hits: <AggregateHit>[
          AggregateHit(
            site: site,
            vod: Vod(vodId: 'v1', vodName: '测试片'),
            configVersion: 'v1',
          ),
        ],
        done: true,
        elapsedMs: 120,
      );
      final ColorScheme dark = ColorScheme.fromSeed(
        seedColor: const Color(0xFF0061A4),
        brightness: Brightness.dark,
      );
      await tester.pumpWidget(
        host(
          const SearchView(),
          theme: ThemeData(colorScheme: dark, useMaterial3: true),
          overrides: <Override>[
            subscriptionProvider.overrideWith((ref) async => config),
            homeContentProvider.overrideWith(
              (ref, siteKey) async =>
                  const HomeContent(categories: <VodCategory>[], list: <Vod>[]),
            ),
            searchSessionProvider.overrideWith(
              (ref, keyword) => Stream<SearchSession>.value(session),
            ),
          ],
        ),
      );
      for (int i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.enterText(find.byType(TextField), '测试');
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
      expect(find.text('测试片'), findsOneWidget);

      // 1) 胶囊：数量徽章独立挂在按压层之外、右上突出，文字居中。
      // 外层胶囊语义带 selected 属性；徽章自己的语义（同文案）在 ExcludeSemantics 内。
      final Finder chip = find.byWidgetPredicate(
        (Widget w) =>
            w is Semantics &&
            w.properties.label == '示例源，12 条结果' &&
            w.properties.selected == false,
      );
      expect(chip, findsOneWidget);
      final Rect chipRect = tester.getRect(chip);
      final Finder badge = find.descendant(
        of: chip,
        matching: find.byType(ExpressiveCountBadge),
      );
      expect(badge, findsOneWidget);
      expect(find.descendant(of: badge, matching: find.text('12')), findsOneWidget);
      final Rect badgeRect = tester.getRect(badge);
      expect(badgeRect.top, lessThan(chipRect.top));
      expect(badgeRect.right, greaterThan(chipRect.right));
      final Text label = tester.widget<Text>(
        find.descendant(of: chip, matching: find.text('示例源')),
      );
      expect(label.textAlign, TextAlign.center);
      final ListView chipsList = tester.widget<ListView>(
        find.byWidgetPredicate(
          (Widget w) =>
              w is ListView && w.scrollDirection == Axis.horizontal,
        ),
      );
      expect(chipsList.clipBehavior, Clip.none);

      // 2) 页面自绘主题 Surface，结果区与胶囊轨没有黑色底板。
      final Finder view = find.byType(SearchView);
      final Material rootMaterial = tester.widget<Material>(
        find
            .descendant(of: view, matching: find.byType(Material))
            .first,
      );
      expect(rootMaterial.color, SurfaceLevel.card.colorOf(dark));
      bool isBlack(Color? c) => c != null && c.toARGB32() == 0xFF000000;
      expect(isBlack(rootMaterial.color), isFalse);
      for (final ColoredBox box in tester.widgetList<ColoredBox>(
        find.descendant(of: view, matching: find.byType(ColoredBox)),
      )) {
        expect(isBlack(box.color), isFalse);
      }
      for (final DecoratedBox box in tester.widgetList<DecoratedBox>(
        find.descendant(of: view, matching: find.byType(DecoratedBox)),
      )) {
        final Decoration d = box.decoration;
        if (d is BoxDecoration) {
          expect(isBlack(d.color), isFalse);
          final Gradient? g = d.gradient;
          if (g != null) {
            for (final Color c in g.colors) {
              expect(isBlack(c), isFalse);
            }
          }
        } else if (d is ShapeDecoration) {
          expect(isBlack(d.color), isFalse);
        }
      }
      for (final Material m in tester.widgetList<Material>(
        find.descendant(of: view, matching: find.byType(Material)),
      )) {
        expect(isBlack(m.color), isFalse);
      }

      // 3) 0 / 1 / 2 位数量都按原样显示。
      expect(
        find.descendant(of: find.byType(ExpressiveCountBadge), matching: find.text('0')),
        findsWidgets,
      );
      expect(find.widgetWithText(ExpressiveCountBadge, '12'), findsOneWidget);
    });
  });

  group('Mine 页（R4.3）', () {
    testWidgets('真实订阅源数量、无切换点播源入口、三快捷卡等尺寸、直播卡进真实页面', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues(<String, Object>{
        'subscription_urls': <String>[
          'https://a.test/tvbox.json',
          'https://b.test/tvbox.json',
          'https://c.test/tvbox.json',
          'https://d.test/tvbox.json',
          'https://e.test/tvbox.json',
        ],
      });

      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          catVodRepositoryProvider.overrideWithValue(
            _StubRepo(const <Vod>[]),
          ),
          subscriptionProvider.overrideWith((ref) async => config),
          parsedConfigProvider.overrideWith(
            (ref) async => const ParsedConfig(
              config: config,
              sourceUrl: 'https://a.test/tvbox.json',
              elapsedMs: 128,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(subscriptionListProvider.notifier).load();
      expect(container.read(subscriptionListProvider).urls.length, 5);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: <Locale>[Locale('zh'), Locale('en')],
            home: Scaffold(body: MineView()),
          ),
        ),
      );
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);

      // 1) 概览卡主数字是订阅源连通率（测试环境下探测函数返回 null → 未完成 →
      // 显示破折号而不是伪造 100%）；总数 / 未检测数量来自真实 5 个订阅源。
      final Finder bigNumber = find.byWidgetPredicate(
        (Widget w) => w is Text && w.data == '\u2014' && w.style?.fontSize == 88,
      );
      expect(bigNumber, findsOneWidget);
      expect(find.text('订阅源概览'), findsOneWidget);
      expect(find.text('未检测'), findsOneWidget);
      expect(find.text('订阅源总数'), findsOneWidget);
      expect(find.text('正常连通'), findsOneWidget);
      expect(find.text('异常不可用'), findsOneWidget);
      expect(find.text('尚未检测'), findsOneWidget);
      expect(find.text('当前点播源'), findsOneWidget);
      expect(find.text('示例源'), findsOneWidget);
      // 大状态卡是整卡可点进订阅管理的 InkWell，而不是 MotionPressable 快捷入口。
      expect(
        find.ancestor(of: bigNumber, matching: find.byType(MotionPressable)),
        findsNothing,
      );
      expect(find.text('切换站源'), findsNothing);
      expect(
        find.byWidgetPredicate(
          (Widget w) =>
              w is Semantics &&
              (w.properties.label ?? '').contains('切换点播源'),
        ),
        findsNothing,
      );

      // 2) 三张快捷卡等宽等高、同一行。
      final Map<String, Rect> rects = <String, Rect>{};
      for (final String label in <String>['外观', '网盘', '直播']) {
        final Finder pressable = find
            .ancestor(
              of: find.text(label),
              matching: find.byType(MotionPressable),
            )
            .first;
        rects[label] = tester.getRect(pressable);
      }
      expect(
        rects['外观']!.width,
        closeTo(rects['网盘']!.width, 0.01),
      );
      expect(
        rects['外观']!.width,
        closeTo(rects['直播']!.width, 0.01),
      );
      expect(
        rects['外观']!.height,
        closeTo(rects['直播']!.height, 0.01),
      );
      expect(rects['外观']!.top, closeTo(rects['直播']!.top, 0.01));
      expect(rects['外观']!.height, greaterThanOrEqualTo(100));
      // 每张卡撑满所在的三分之一列（视觉上是整张卡片，而不是内容宽的小药丸）。
      expect(rects['外观']!.width, greaterThan(90));
      final ColorScheme scheme = Theme.of(tester.element(bigNumber)).colorScheme;
      final Finder cardSurfaces = find.byWidgetPredicate(
        (Widget w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color == scheme.secondaryContainer,
      );
      expect(cardSurfaces, findsNWidgets(3));
      for (int i = 0; i < 3; i++) {
        expect(tester.getSize(cardSurfaces.at(i)).width, greaterThan(90));
        expect(tester.getSize(cardSurfaces.at(i)).height, greaterThanOrEqualTo(100));
      }

      // 3) 第三张快捷卡进入真实 LiveView（空直播源，不发网络请求）。
      await tester.tap(find.text('直播'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
      expect(find.byType(LiveView), findsOneWidget);

      // 卸载整棵树：取消 LiveView 的 30s ticker 与 Mine 的重复动画。
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });

  group('液态玻璃三档', () {
    testWidgets('三张预览卡可切换、真实写入 appearanceProvider 并持久化到 SharedPreferences', (
      tester,
    ) async {
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      await container.read(appearanceProvider.notifier).load();
      expect(
        container.read(appearanceProvider).liquidGlassMode,
        LiquidGlassMode.standard,
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const <Locale>[Locale('zh'), Locale('en')],
            home: Scaffold(
              body: Consumer(
                builder: (BuildContext context, WidgetRef ref, _) {
                  final AppearanceSettings settings = ref.watch(
                    appearanceProvider,
                  );
                  return SingleChildScrollView(
                    child: LiquidGlassPicker(
                      selected: settings.liquidGlassMode,
                      onChanged: ref
                          .read(appearanceProvider.notifier)
                          .setLiquidGlassMode,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      for (final String mode in <String>['none', 'standard', 'ultra']) {
        expect(find.byKey(Key('liquid-glass-tier-$mode')), findsOneWidget);
      }
      expect(
        find.byKey(const Key('liquid-glass-blur-standard')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('liquid-glass-blur-ultra')), findsOneWidget);
      expect(find.byKey(const Key('liquid-glass-blur-none')), findsNothing);
      // 三张卡等宽并排。
      final Rect noneRect = tester.getRect(
        find.byKey(const Key('liquid-glass-tier-none')),
      );
      final Rect ultraRect = tester.getRect(
        find.byKey(const Key('liquid-glass-tier-ultra')),
      );
      expect(noneRect.width, closeTo(ultraRect.width, 0.01));

      await tester.tap(find.byKey(const Key('liquid-glass-tier-ultra')));
      await tester.pump();
      expect(
        container.read(appearanceProvider).liquidGlassMode,
        LiquidGlassMode.ultra,
      );
      expect(container.read(appearanceProvider).glassEnabled, isTrue);
      expect(container.read(appearanceProvider).glassUltra, isTrue);
      await tester.pump(const Duration(milliseconds: 50));
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString('appearance_settings'),
        contains('"liquidGlass":"ultra"'),
      );

      // 重载（模拟重启）：新 container 读到同一档位。
      final ProviderContainer fresh = ProviderContainer();
      addTearDown(fresh.dispose);
      await fresh.read(appearanceProvider.notifier).load();
      expect(
        fresh.read(appearanceProvider).liquidGlassMode,
        LiquidGlassMode.ultra,
      );

      await tester.tap(find.byKey(const Key('liquid-glass-tier-none')));
      await tester.pump();
      expect(container.read(appearanceProvider).glassEnabled, isFalse);
      expect(container.read(appearanceProvider).glassUltra, isFalse);
    });

    test('AppFrame / theme_preview 真实消费 glassEnabled 与 glassUltra', () {
      final String frame = File('lib/app_frame.dart').readAsStringSync();
      expect(frame.contains('appearance.glassEnabled'), isTrue);
      expect(frame.contains('appearance.glassUltra'), isTrue);
      expect(frame.contains('LiquidGlassScope('), isTrue);
      expect(frame.contains('LiquidGlassHost('), isTrue);
      expect(frame.contains('LiquidGlassQuality.ultra'), isTrue);
      expect(frame.contains('LiquidGlassQuality.standard'), isTrue);
      final String preview = File(
        'lib/ui/theme/theme_preview.dart',
      ).readAsStringSync();
      expect(preview.contains('settings.glassEnabled'), isTrue);
    });
  });

  group('Dock 与底部滚动留白守卫', () {
    test('R4.3 页面不加 DockGutterScope 避让、不叠 contentGap 留白', () {
      const List<String> noDockFiles = <String>[
        'lib/ui/explore/vod_explore.dart',
        'lib/ui/explore/vod_all_view.dart',
        'lib/ui/search/search_view.dart',
        'lib/ui/mine/mine_view.dart',
      ];
      final RegExp contentGap = RegExp(r'shellTailGap\([^)]*contentGap');
      for (final String path in noDockFiles) {
        final String src = File(path).readAsStringSync();
        expect(src.contains('DockGutterScope'), isFalse, reason: path);
        expect(src.contains('NavigationDock'), isFalse, reason: path);
        expect(src.contains('shellBottomInset'), isFalse, reason: path);
        expect(contentGap.hasMatch(src), isFalse, reason: path);
      }
      final String home = File('lib/ui/home/home_view.dart').readAsStringSync();
      // home 中仅剩的两处导航避让是历史遗留（SectionHeader / _NoSubscription）。
      expect('DockGutterScope'.allMatches(home).length, 1);
      expect('NavigationDock'.allMatches(home).length, 1);
      expect(contentGap.hasMatch(home), isFalse);
    });
  });
}

/// 轻量假仓储：分类返回固定真实条目列表。
class _StubRepo extends CatVodRepository {
  _StubRepo(this.vods) : super(api: null);

  final List<Vod> vods;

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
      limit: vods.length,
      total: vods.length,
      list: vods,
    );
  }
}
