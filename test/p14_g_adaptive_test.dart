import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:m3_catvod/catvod/aggregate_search_coordinator.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/l10n/ui_localizations.dart';
import 'package:m3_catvod/metadata/tmdb_card.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/providers/playback_providers.dart';
import 'package:m3_catvod/providers/tmdb_providers.dart';
import 'package:m3_catvod/ui/detail/detail_layout.dart';
import 'package:m3_catvod/ui/discover/immersive_hero.dart';
import 'package:m3_catvod/ui/search/search_view.dart';
import 'package:m3_catvod/ui/widgets/choice_menu.dart';

const TvBoxSite _siteA = TvBoxSite(
  key: 'siteA',
  name: 'Site A',
  type: 3,
  api: 'fixture-a',
  searchable: 1,
);

const TvBoxSite _siteB = TvBoxSite(
  key: 'siteB',
  name: 'Site B',
  type: 3,
  api: 'fixture-b',
  searchable: 1,
);

AggregateHit _hit(
  TvBoxSite site,
  String id,
  String title, {
  required String type,
}) {
  return AggregateHit(
    site: site,
    vod: Vod(vodId: id, vodName: title, vodYear: '2024', typeName: type),
    configVersion: 'test-version',
  );
}

SearchSession _session(String keyword) {
  const List<String> types = <String>['动作片', '动作片', '动作片', '动作片', '国产剧', '国产剧'];
  final List<AggregateHit> hits = <AggregateHit>[];
  for (int i = 0; i < 6; i++) {
    final String label = '${i + 1} · $keyword';
    hits
      ..add(_hit(_siteA, 'a$i', '电影A$label', type: types[i]))
      ..add(_hit(_siteB, 'b$i', '电影B$label', type: types[i]));
  }
  return SearchSession(
    sessionId: 1,
    keyword: keyword,
    configVersion: 'test-version',
    sources: const <SourceSearchState>[
      SourceSearchState(
        sourceKey: 'siteA',
        sourceName: 'Site A',
        status: SourceSearchStatus.hasResults,
        resultCount: 6,
      ),
      SourceSearchState(
        sourceKey: 'siteB',
        sourceName: 'Site B',
        status: SourceSearchStatus.hasResults,
        resultCount: 6,
      ),
    ],
    hits: hits,
    done: true,
    elapsedMs: 12,
  );
}

Widget _localizedApp(
  Widget home, {
  TextScaler textScaler = TextScaler.noScaling,
}) {
  return MaterialApp(
    locale: const Locale('zh', 'CN'),
    supportedLocales: AppStrings.supportedLocales,
    localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
      AppStrings.delegate,
      M3UiLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    builder: (BuildContext context, Widget? child) {
      return MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: textScaler),
        child: child!,
      );
    },
    home: home,
  );
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 30));
  await tester.pump(const Duration(milliseconds: 150));
  await tester.pump(const Duration(milliseconds: 200));
}

Future<ProviderContainer> _pumpSearch(
  WidgetTester tester, {
  Size size = const Size(707, 822.9),
  double bottomInset = 0,
  String? intent,
  bool hostScaffold = true,
  TextScaler textScaler = TextScaler.noScaling,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  tester.view.viewInsets = FakeViewPadding(bottom: bottomInset);
  addTearDown(tester.view.resetViewInsets);
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final ProviderContainer container = ProviderContainer(
    overrides: [
      subscriptionProvider.overrideWith(
        (Ref ref) async =>
            const TvBoxConfig(sites: <TvBoxSite>[_siteA, _siteB]),
      ),
      searchableSitesProvider.overrideWith(
        (Ref ref) => const <TvBoxSite>[_siteA, _siteB],
      ),
      homeContentProvider.overrideWith(
        (Ref ref, String siteKey) async => const HomeContent(),
      ),
      configVersionProvider.overrideWithValue('test-version'),
      searchSessionProvider.overrideWith(
        (Ref ref, String keyword) =>
            Stream<SearchSession>.value(_session(keyword)),
      ),
      detailProvider.overrideWith(
        (Ref ref, DetailQuery query) async =>
            const Vod(vodId: 'probe-1', vodName: 'probe'),
      ),
      tmdbInfoProvider.overrideWith((Ref ref, Object? query) async => null),
      tmdbApiKeyProvider.overrideWith((Ref ref) async => ''),
    ],
  );
  addTearDown(container.dispose);
  await container.read(playbackSettingsProvider.notifier).load();
  if (intent != null && intent.isNotEmpty) {
    container.read(searchIntentProvider.notifier).request(intent);
  }
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: _localizedApp(
        hostScaffold ? const Scaffold(body: SearchView()) : const SearchView(),
        textScaler: textScaler,
      ),
    ),
  );
  await _settle(tester);
  return container;
}

Future<void> _tapScope(WidgetTester tester, String label) async {
  final Finder finder = find.descendant(
    of: find.byKey(const ValueKey('search-scope-filter')),
    matching: find.text(label),
  );
  expect(finder, findsOneWidget);
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
}

Future<void> _tapSource(WidgetTester tester, String label) async {
  final Finder finder = find.descendant(
    of: find.byKey(const ValueKey('search-source-filter')),
    matching: find.text(label),
  );
  expect(finder, findsOneWidget);
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 250));
}

ScrollableState _verticalScrollable(WidgetTester tester, Finder parent) {
  return tester
      .stateList<ScrollableState>(
        find.descendant(of: parent, matching: find.byType(Scrollable)),
      )
      .firstWhere((ScrollableState state) {
        return state.position.axis == Axis.vertical;
      });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('宽矮窗口加键盘时搜索页使用紧凑布局，筛选和结果可滚动', (WidgetTester tester) async {
    await _pumpSearch(
      tester,
      size: const Size(905.1, 368.8),
      bottomInset: 220,
      intent: '矩阵',
    );
    expect(tester.takeException(), isNull);
    final Finder resultScroll = find.byKey(
      const ValueKey<String>('search-results-scroll'),
    );
    expect(resultScroll, findsOneWidget);
    expect(
      tester
          .getSize(find.byKey(const ValueKey<String>('search-input-shell')))
          .height,
      48,
    );
    expect(find.byKey(const ValueKey('search-scope-filter')), findsOneWidget);
    expect(find.byKey(const ValueKey('search-source-filter')), findsOneWidget);

    final ScrollableState scrollable = _verticalScrollable(
      tester,
      resultScroll,
    );
    expect(scrollable.position.maxScrollExtent, greaterThan(0));
    await tester.drag(resultScroll, const Offset(0, -160));
    await tester.pump();
    expect(scrollable.position.pixels, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('内屏横屏加键盘时搜索页同样进入紧凑布局且不溢出', (WidgetTester tester) async {
    await _pumpSearch(
      tester,
      size: const Size(822.9, 707),
      bottomInset: 300,
      intent: '矩阵',
    );
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey<String>('search-results-scroll')),
      findsOneWidget,
    );
    expect(
      tester
          .getSize(find.byKey(const ValueKey<String>('search-input-shell')))
          .height,
      48,
    );
    expect(find.byKey(const ValueKey('search-scope-filter')), findsOneWidget);
    expect(find.byKey(const ValueKey('search-source-filter')), findsOneWidget);
  });

  testWidgets('非紧凑窗口保留搜索标题与 56dp 输入，矮窗空闲隐藏标题', (WidgetTester tester) async {
    await _pumpSearch(tester, size: const Size(707, 822.9));
    final AppStrings strings = AppStrings.of(
      tester.element(find.byType(SearchView)),
    );
    expect(find.text(strings.id('search.title')), findsOneWidget);
    expect(
      tester
          .getSize(find.byKey(const ValueKey<String>('search-input-shell')))
          .height,
      56,
    );
    expect(
      find.byKey(const ValueKey<String>('search-results-scroll')),
      findsNothing,
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await _pumpSearch(tester, size: const Size(905.1, 368.8));
    expect(find.text(strings.id('search.title')), findsNothing);
    expect(
      tester
          .getSize(find.byKey(const ValueKey<String>('search-input-shell')))
          .height,
      48,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('紧凑空筛选使用可滚动空态，清除筛选后可恢复结果', (WidgetTester tester) async {
    await _pumpSearch(
      tester,
      size: const Size(905.1, 368.8),
      bottomInset: 200,
      intent: '矩阵',
    );
    await _tapScope(tester, '综艺');
    expect(
      find.byKey(const ValueKey<String>('search-filtered-scroll')),
      findsOneWidget,
    );
    expect(find.text('当前筛选下没有结果'), findsOneWidget);
    final Finder clearFilter = find.text('清除筛选');
    expect(clearFilter, findsOneWidget);
    await tester.ensureVisible(clearFilter);
    await tester.pump();
    await tester.tap(clearFilter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byKey(const ValueKey<String>('search-results-scroll')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('壳式视口下键盘占用会把内容抬到键盘上方，空态操作仍可达', (WidgetTester tester) async {
    const double height = 368.8;
    const double bottomInset = 200;
    await _pumpSearch(
      tester,
      size: const Size(905.1, height),
      bottomInset: bottomInset,
      intent: '矩阵',
      hostScaffold: false,
    );
    await _tapScope(tester, '综艺');
    expect(
      find.byKey(const ValueKey<String>('search-filtered-scroll')),
      findsOneWidget,
    );
    final Finder clearFilter = find.text('清除筛选');
    expect(clearFilter, findsOneWidget);
    await tester.ensureVisible(clearFilter);
    await tester.pump();
    expect(
      tester.getRect(clearFilter).bottom,
      lessThanOrEqualTo(height - bottomInset + 0.01),
    );
    await tester.tap(clearFilter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.byKey(const ValueKey<String>('search-results-scroll')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('紧凑搜索在 200% 字号下不溢出且筛选仍可操作', (WidgetTester tester) async {
    await _pumpSearch(
      tester,
      size: const Size(905.1, 368.8),
      bottomInset: 200,
      intent: '矩阵',
      hostScaffold: false,
      textScaler: const TextScaler.linear(2),
    );
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey<String>('search-results-scroll')),
      findsOneWidget,
    );
    await _tapScope(tester, '电影');
    expect(
      find.byKey(const ValueKey<String>('search-results-scroll')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('旋转与键盘变化保留搜索草稿、范围和来源筛选', (WidgetTester tester) async {
    await _pumpSearch(tester, size: const Size(368.8, 905.1), intent: '矩阵');
    final State searchState = tester.state(find.byType(SearchView));
    await _tapScope(tester, '电影');
    await _tapSource(tester, 'Site B');
    expect(find.text('电影B1 · 矩阵'), findsOneWidget);
    expect(find.text('电影A1 · 矩阵'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('search-input')));
    await tester.pump();
    TextField field = tester.widget<TextField>(
      find.byKey(const ValueKey('search-input')),
    );
    expect(field.focusNode?.hasFocus, isTrue);

    tester.view.physicalSize = const Size(905.1, 368.8);
    tester.view.viewInsets = const FakeViewPadding(bottom: 160);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.takeException(), isNull);
    expect(
      identical(tester.state(find.byType(SearchView)), searchState),
      isTrue,
    );
    final Finder resultScroll = find.byKey(
      const ValueKey<String>('search-results-scroll'),
    );
    expect(resultScroll, findsOneWidget);
    field = tester.widget<TextField>(
      find.byKey(const ValueKey('search-input')),
    );
    expect(field.controller?.text, '矩阵');
    expect(field.focusNode?.hasFocus, isTrue);

    await tester.drag(resultScroll, const Offset(0, -180));
    await tester.pump();
    expect(find.text('电影B1 · 矩阵'), findsOneWidget);
    expect(find.text('电影A1 · 矩阵'), findsNothing);

    tester.view.physicalSize = const Size(368.8, 905.1);
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.takeException(), isNull);
    expect(
      identical(tester.state(find.byType(SearchView)), searchState),
      isTrue,
    );
    expect(
      find.byKey(const ValueKey<String>('search-results-scroll')),
      findsNothing,
    );
    field = tester.widget<TextField>(
      find.byKey(const ValueKey('search-input')),
    );
    expect(field.controller?.text, '矩阵');
    expect(find.text('电影B1 · 矩阵'), findsOneWidget);
    expect(find.text('电影A1 · 矩阵'), findsNothing);
  });

  testWidgets('ImmersiveHero 在宽矮窗口按 hShort 收缩且内容不溢出', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(905.1, 368.8);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final String overview = List<String>.filled(60, '很长的简介内容').join('，');
    final TmdbHeroItem item = TmdbHeroItem(
      card: TmdbCard(
        id: 1,
        kind: 'movie',
        title: '一个需要换行显示的非常非常长的电影标题',
        overview: overview,
        year: '2026',
      ),
    );
    await tester.pumpWidget(
      _localizedApp(
        Scaffold(
          body: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ImmersiveHero(
                  items: <TmdbHeroItem>[item],
                  onOpen: (TmdbHeroItem _) {},
                  autoAdvance: const Duration(days: 1),
                  idleBeforeTrailer: const Duration(days: 1),
                ),
                const SizedBox(
                  key: ValueKey<String>('below-hero'),
                  height: 48,
                  child: Text('下方内容'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(ImmersiveHero)).height,
      closeTo(368.8 * 0.62, 0.05),
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('below-hero'))).dy,
      lessThan(368.8),
    );
    final Text overviewText = tester.widget<Text>(find.text(overview));
    expect(overviewText.maxLines, 2);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('ImmersiveHero 在常规窗口保留原高度与三行简介', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(707, 822.9);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final String overview = List<String>.filled(60, '很长的简介内容').join('，');
    final TmdbHeroItem item = TmdbHeroItem(
      card: TmdbCard(
        id: 2,
        kind: 'tv',
        title: '常规窗口电影标题',
        overview: overview,
        year: '2025',
      ),
    );
    await tester.pumpWidget(
      _localizedApp(
        Scaffold(
          body: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ImmersiveHero(
                  items: <TmdbHeroItem>[item],
                  onOpen: (TmdbHeroItem _) {},
                  autoAdvance: const Duration(days: 1),
                  idleBeforeTrailer: const Duration(days: 1),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(ImmersiveHero)).height,
      closeTo(822.9 * 0.62, 0.05),
    );
    expect(tester.widget<Text>(find.text(overview)).maxLines, 3);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('ImmersiveHero 在宽矮窗口与 200% 字号下不溢出', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(905.1, 368.8);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final String overview = List<String>.filled(60, '很长的简介内容').join('，');
    final TmdbHeroItem item = TmdbHeroItem(
      card: TmdbCard(
        id: 3,
        kind: 'movie',
        title: '一个需要换行显示的非常非常长的电影标题',
        overview: overview,
        year: '2026',
      ),
    );
    await tester.pumpWidget(
      _localizedApp(
        Scaffold(
          body: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ImmersiveHero(
                  items: <TmdbHeroItem>[item],
                  onOpen: (TmdbHeroItem _) {},
                  autoAdvance: const Duration(days: 1),
                  idleBeforeTrailer: const Duration(days: 1),
                ),
              ],
            ),
          ),
        ),
        textScaler: const TextScaler.linear(2),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(ImmersiveHero)).height,
      closeTo(368.8 * 0.62, 0.05),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('ChoiceMenu 在旋转后保持打开并跟随新锚点，选项仍可选择', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(368.8, 905.1);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_localizedApp(const Scaffold(body: _MenuProbe())));
    await tester.pump();
    const ValueKey<String> anchorKey = ValueKey<String>('choice-menu-anchor');
    const ValueKey<String> cardKey = ValueKey<String>('choice-menu-card');
    await tester.tap(find.byKey(anchorKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 520));
    final Finder card = find.byKey(cardKey);
    expect(card, findsOneWidget);
    final Rect beforeAnchor = tester.getRect(find.byKey(anchorKey));
    final Rect beforeCard = tester.getRect(card);
    expect(beforeCard.right, closeTo(beforeAnchor.right, 1.5));

    tester.view.physicalSize = const Size(905.1, 368.8);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
    expect(card, findsOneWidget);
    final Rect afterAnchor = tester.getRect(find.byKey(anchorKey));
    final Rect afterCard = tester.getRect(card);
    expect(afterCard.right, closeTo(afterAnchor.right, 1.5));
    expect(afterCard.bottom, lessThanOrEqualTo(afterAnchor.top - 5));
    expect(afterCard.top, greaterThanOrEqualTo(15));
    expect(afterCard.bottom, lessThanOrEqualTo(368.8 - 15));
    expect(
      (afterCard.center.dx - beforeCard.center.dx).abs(),
      greaterThan(200),
    );

    await tester.tap(find.text('方案 B'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.byKey(cardKey), findsNothing);
    expect(
      find.descendant(of: find.byKey(anchorKey), matching: find.text('方案 B')),
      findsOneWidget,
    );
  });

  testWidgets('DetailLayout 根据窗口尺寸给出栏数与短高策略', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    DetailLayoutSpec? autoSpec;
    DetailLayoutSpec? expandedSpec;
    Future<void> probe(Size size) async {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) {
              autoSpec = resolveDetailLayout(context);
              expandedSpec = resolveDetailLayout(
                context,
                expandAuxiliary: true,
              );
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pump();
    }

    await probe(const Size(707, 822.9));
    expect(autoSpec!.paneCount, 2);
    expect(autoSpec!.canTogglePanes, isTrue);
    expect(autoSpec!.twoPane, isFalse);
    expect(autoSpec!.shortHeight, isFalse);
    expect(expandedSpec!.twoPane, isTrue);

    await probe(const Size(822.9, 707));
    expect(autoSpec!.paneCount, 2);
    expect(autoSpec!.canTogglePanes, isTrue);
    expect(autoSpec!.twoPane, isFalse);
    expect(autoSpec!.shortHeight, isFalse);
    expect(expandedSpec!.twoPane, isTrue);

    await probe(const Size(905.1, 368.8));
    expect(autoSpec!.paneCount, 2);
    expect(autoSpec!.canTogglePanes, isTrue);
    expect(autoSpec!.twoPane, isTrue);
    expect(autoSpec!.shortHeight, isTrue);
  });
}

class _MenuProbe extends StatefulWidget {
  const _MenuProbe();

  @override
  State<_MenuProbe> createState() => _MenuProbeState();
}

class _MenuProbeState extends State<_MenuProbe> {
  String? _picked;

  String get _pickedLabel {
    return switch (_picked) {
      'a' => '方案 A',
      'b' => '方案 B',
      'c' => '方案 C',
      _ => '打开菜单',
    };
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.bottomRight,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Builder(
          builder: (BuildContext anchorContext) {
            return GestureDetector(
              key: const ValueKey<String>('choice-menu-anchor'),
              behavior: HitTestBehavior.opaque,
              onTap: () async {
                final String? picked = await showChoiceMenu<String>(
                  context: context,
                  anchorContext: anchorContext,
                  title: '选择方案',
                  selected: _picked,
                  options: const <ChoiceMenuOption<String>>[
                    ChoiceMenuOption<String>(value: 'a', label: '方案 A'),
                    ChoiceMenuOption<String>(value: 'b', label: '方案 B'),
                    ChoiceMenuOption<String>(value: 'c', label: '方案 C'),
                  ],
                );
                if (picked != null && mounted) {
                  setState(() => _picked = picked);
                }
              },
              child: ChoiceMenuValueAnchor(
                child: SizedBox(
                  width: 120,
                  height: 48,
                  child: Center(child: Text(_pickedLabel)),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
