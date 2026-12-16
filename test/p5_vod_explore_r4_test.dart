import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/catvod/catvod_repository.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/ui/explore/vod_explore.dart';
import 'package:m3_catvod/ui/explore/vod_poster_fan.dart';
import 'package:m3_catvod/ui/expressive/expressive_haptics.dart';
import 'package:m3_catvod/ui/home/home_view.dart';
import 'package:m3_catvod/ui/widgets/vod_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// P5-VOD-EXPLORE-R4：真实海报叠压扇组 + 沉浸式顶部的纯逻辑 / widget 回归。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ExpressiveHaptics.resetForTest();
  });

  Vod vod(String id, {String? name, String pic = ''}) {
    return Vod(vodId: id, vodName: name ?? '片$id', vodPic: pic);
  }

  Widget host(
    Widget child, {
    List<Override> overrides = const <Override>[],
  }) {
    return ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const <Locale>[Locale('zh'), Locale('en')],
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(width: 420, height: 560, child: child),
          ),
        ),
      ),
    );
  }

  group('fanVodPosters', () {
    test('只保留真实非空海报，并按 vodId / 图片地址去重', () {
      final List<Vod> out = fanVodPosters(<Vod>[
        vod('a'),
        vod('b', pic: 'https://img.test/b.jpg'),
        vod('b', pic: 'https://img.test/b2.jpg'),
        vod('c', pic: ' https://img.test/b.jpg '),
        vod('d', pic: 'https://img.test/d.jpg'),
        vod('e', pic: 'https://img.test/e.jpg'),
      ]);
      expect(
        out.map((Vod v) => v.vodId).toList(),
        <String>['b', 'd', 'e'],
      );
    });

    test('数量不足时不重复凑数，max 生效', () {
      final List<Vod> one = fanVodPosters(<Vod>[
        vod('a', pic: 'https://img.test/a.jpg'),
        vod('a', pic: 'https://img.test/a.jpg'),
      ]);
      expect(one.length, 1);

      final List<Vod> five = fanVodPosters(<Vod>[
        for (int i = 0; i < 8; i++)
          vod('v$i', pic: 'https://img.test/$i.jpg'),
      ], max: 5);
      expect(five.length, 5);
      expect(five.first.vodId, 'v0');
      expect(five.last.vodId, 'v4');
    });
  });

  group('VodPosterFan', () {
    testWidgets('没有真实海报时只显示统一 Expressive 占位', (tester) async {
      await tester.pumpWidget(
        host(
          VodPosterFan(
            vods: <Vod>[vod('a'), vod('b')],
            animate: false,
          ),
        ),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('vod-fan-placeholder')),
        findsOneWidget,
      );
      expect(find.byType(VodImage), findsNothing);
    });

    testWidgets('按真实数据张数渲染海报，点击中央主海报回调对应 Vod', (tester) async {
      tester.view.physicalSize = const Size(1080, 2160);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final List<String> opened = <String>[];
      await tester.pumpWidget(
        host(
          VodPosterFan(
            animate: false,
            onOpen: (Vod v) => opened.add(v.vodId),
            vods: <Vod>[
              vod('a', name: '主海报', pic: 'https://img.test/a.jpg'),
              vod('b', pic: 'https://img.test/b.jpg'),
              vod('c', pic: 'https://img.test/c.jpg'),
              // 重复项不能多画一张。
              vod('b', pic: 'https://img.test/b2.jpg'),
            ],
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(VodImage), findsNWidgets(3));
      expect(
        find.byKey(const ValueKey<String>('vod-fan-a-0')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey<String>('vod-fan-a-0')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(opened, <String>['a']);
    });
  });

  group('VodExploreHero 沉浸顶部', () {
    testWidgets('容器从 y=0 起画，安全区只影响内容内边距', (tester) async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        host(
          MediaQuery(
            data: const MediaQueryData(
              padding: EdgeInsets.only(top: 64),
              size: Size(390, 844),
            ),
            child: VodExploreHero(
              siteName: '示例源',
              posters: <Vod>[
                vod('a', name: '主海报', pic: 'https://img.test/a.jpg'),
              ],
              onChangeSource: () {},
              onSeeAll: () {},
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.getTopLeft(find.byType(VodExploreHero)).dy, 0);
      expect(
        tester.getTopLeft(find.text('当前点播源')).dy,
        greaterThanOrEqualTo(64),
      );
      expect(find.byType(VodPosterFan), findsOneWidget);
      expect(find.text('查看全部'), findsOneWidget);
    });

    testWidgets('没有任何海报时不伪造图片', (tester) async {
      await tester.pumpWidget(
        host(
          VodExploreHero(
            siteName: '示例源',
            posters: const <Vod>[],
            onChangeSource: () {},
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(VodImage), findsNothing);
      expect(
        find.byKey(const ValueKey<String>('vod-fan-placeholder')),
        findsOneWidget,
      );
      // onSeeAll 为空时按钮禁用，但仍可读。
      expect(find.text('查看全部'), findsOneWidget);
    });

    testWidgets('窄视口（外屏尺寸）与宽且矮的横屏下首页不溢出', (tester) async {
      for (final Size logical in <Size>[
        const Size(368.8, 905.1),
        const Size(822.9, 707.0),
      ]) {
        tester.view.physicalSize = logical * 2.625;
        tester.view.devicePixelRatio = 2.625;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              catVodRepositoryProvider.overrideWithValue(_EmptyCategoryRepo()),
              subscriptionProvider.overrideWith(
                (ref) async => const TvBoxConfig(
                  sites: <TvBoxSite>[
                    TvBoxSite(
                      key: 'csp_Demo',
                      name: '示例源',
                      type: 3,
                      api: 'csp_Demo',
                      searchable: 1,
                    ),
                  ],
                ),
              ),
              homeContentProvider.overrideWith(
                (ref, siteKey) async => HomeContent(
                  categories: const <VodCategory>[
                    VodCategory(typeId: '1', typeName: '电影'),
                    VodCategory(typeId: '2', typeName: '剧集'),
                    VodCategory(typeId: '3', typeName: '综艺'),
                    VodCategory(typeId: '4', typeName: '动漫'),
                  ],
                  list: <Vod>[
                    for (int i = 0; i < 5; i++)
                      vod('v$i', pic: 'https://img.test/$i.jpg'),
                  ],
                ),
              ),
            ],
            child: const MaterialApp(
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              supportedLocales: <Locale>[Locale('zh'), Locale('en')],
              home: Scaffold(body: HomeView()),
            ),
          ),
        );
        for (int i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(tester.takeException(), isNull);
        expect(find.byType(VodExploreHeaderSliver), findsOneWidget);
        expect(find.text('查看全部'), findsOneWidget);
        expect(find.text('电影'), findsWidgets);
      }
    });
  });
}

class _EmptyCategoryRepo extends CatVodRepository {
  _EmptyCategoryRepo() : super(api: null);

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
      limit: 0,
      total: 0,
      list: const <Vod>[],
    );
  }
}
