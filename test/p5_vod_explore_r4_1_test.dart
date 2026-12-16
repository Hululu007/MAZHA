import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/catvod/catvod_repository.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/ui/explore/vod_explore.dart';
import 'package:m3_catvod/ui/expressive/expressive_haptics.dart';
import 'package:m3_catvod/ui/home/home_view.dart';
import 'package:m3_catvod/ui/inherited.dart';
import 'package:m3_catvod/ui/shell/shell_inset.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// P5-VOD-EXPLORE-R4.1：Dock 约束（不参与避让）+ 站源名原样展示。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ExpressiveHaptics.resetForTest();
  });

  testWidgets('DockGutterScope 不影响页面尾部留白（仅系统手势区 + 内容间隙）', (tester) async {
    double? withGutter;
    double? withoutGutter;

    Future<void> measure({required bool gutter, required void Function(double) capture}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                padding: EdgeInsets.only(bottom: 12),
                size: Size(390, 844),
              ),
              child: Builder(
                builder: (BuildContext context) {
                  Widget child = Builder(
                    builder: (BuildContext inner) {
                      capture(shellTailGap(inner, contentGap: 24));
                      return const SizedBox.shrink();
                    },
                  );
                  if (gutter) {
                    child = DockGutterScope(right: 96, child: child);
                  }
                  return child;
                },
              ),
            ),
          ),
        ),
      );
    }

    await measure(gutter: false, capture: (double v) => withoutGutter = v);
    await measure(gutter: true, capture: (double v) => withGutter = v);

    expect(withoutGutter, 36);
    expect(withGutter, 36);
  });

  testWidgets('VodExploreHero 原样展示含尾部 ┃ 与 <…> 的站源名，按钮不因 Dock 避让缩小', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DockGutterScope(
            right: 96,
            child: MediaQuery(
              data: const MediaQueryData(
                padding: EdgeInsets.only(top: 64),
                size: Size(390, 844),
              ),
              child: Align(
                alignment: Alignment.topCenter,
                child: SizedBox(
                  width: 390,
                  child: VodExploreHero(
                    siteName: '片单┃<修复所有>',
                    posters: const <Vod>[],
                    onChangeSource: () {},
                    onSeeAll: () {},
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // 站源名逐字保留：不剥离 <…>、不归一化 ┃、不截断。
    expect(find.text('片单┃<修复所有>'), findsOneWidget);
    expect(find.text('片单┃'), findsNothing);
    expect(tester.takeException(), isNull);

    // 顶部区域不给 Dock 让位：390 - 左右各 24 = 342。
    final Size buttonSize = tester.getSize(find.byType(VodExploreSeeAllButton));
    expect(buttonSize.width, 342);
    expect(buttonSize.height, 56);
  });

  testWidgets('主页顶部标题使用原始完整站源名（与换源列表一致，不做 _plainName 清洗）', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    const String rawName = '片单┃<修复所有>';
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          catVodRepositoryProvider.overrideWithValue(_EmptyCategoryRepo()),
          subscriptionProvider.overrideWith(
            (ref) async => const TvBoxConfig(
              sites: <TvBoxSite>[
                TvBoxSite(
                  key: 'csp_Demo',
                  name: rawName,
                  type: 3,
                  api: 'csp_Demo',
                  searchable: 1,
                ),
              ],
            ),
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

    expect(find.byType(VodExploreHeaderSliver), findsOneWidget);
    expect(find.text(rawName), findsWidgets);
    expect(find.text('片单┃'), findsNothing);
    expect(tester.takeException(), isNull);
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
