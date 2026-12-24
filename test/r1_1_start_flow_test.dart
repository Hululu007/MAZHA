import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/catvod/catvod_repository.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/providers/subscription_providers.dart';
import 'package:m3_catvod/theme/dynamic_accent.dart';
import 'package:m3_catvod/theme/theme_style.dart';
import 'package:m3_catvod/ui/expressive/expressive_haptics.dart';
import 'package:m3_catvod/ui/navigation_dock.dart';
import 'package:m3_catvod/ui/onboarding/start_view.dart';
import 'package:m3_catvod/ui/shell/app_shell.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// R1.1 首次启动「开始使用」流程。
///
/// 门禁口径：没有任何订阅地址、没有可用站点配置、也没有本地单文件站源时
/// 显示 [StartView]；老用户（已保存订阅或已有站点配置）直接进主界面。
/// 引导页走真实流程：落盘 → switchTo 解析 → parsedConfigProvider 校验；
/// 只有解析出至少一个站点才放行，失败留在页内并撤销刚添加的地址。
class _GlassOffAppearance extends AppearanceNotifier {
  @override
  AppearanceSettings build() =>
      const AppearanceSettings(liquidGlassMode: LiquidGlassMode.none);
}

const TvBoxSite _site = TvBoxSite(
  key: 's1',
  name: '示例源',
  type: 3,
  api: 's1',
  searchable: 1,
);
const TvBoxConfig _config = TvBoxConfig(sites: <TvBoxSite>[_site]);

class _FakeRepo extends CatVodRepository {
  _FakeRepo({this.error});

  Object? error;
  final List<String> parsedUrls = <String>[];

  @override
  Future<ParsedConfig> parse(
    String input, {
    bool force = false,
    String? expectedSha256,
    bool verifyDependencies = false,
  }) async {
    parsedUrls.add(input);
    if (error != null) {
      throw error!;
    }
    return ParsedConfig(config: _config, sourceUrl: input, elapsedMs: 5);
  }

  @override
  Future<int> applyConfig(TvBoxConfig config) async => config.sites.length;
}

class _RecordingHapticsPlatform implements ExpressiveHapticsPlatform {
  final List<ExpressiveHapticLevel> levels = <ExpressiveHapticLevel>[];

  @override
  Future<HapticsCapability> capability() async => const HapticsCapability(
    hasVibrator: true,
    systemHapticsEnabled: true,
    amplitudeControl: true,
    apiLevel: 35,
    source: 'test',
  );

  @override
  Future<bool> perform(ExpressiveHapticLevel level) async {
    levels.add(level);
    return true;
  }
}

List<Override> _baseOverrides(_FakeRepo repo) => <Override>[
  appearanceProvider.overrideWith(_GlassOffAppearance.new),
  systemAccentProvider.overrideWith((Ref ref) async => null),
  catVodRepositoryProvider.overrideWithValue(repo),
  homeContentProvider.overrideWith(
    (Ref ref, String siteKey) async => const HomeContent(
      categories: <VodCategory>[VodCategory(typeId: '1', typeName: '电影')],
      list: <Vod>[],
    ),
  ),
  categoryProvider.overrideWith(
    (Ref ref, query) async => const CategoryContent(
      page: 1,
      pageCount: 1,
      limit: 0,
      total: 0,
      list: <Vod>[],
    ),
  ),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<ProviderContainer> pumpShell(
    WidgetTester tester,
    _FakeRepo repo, {
    Map<String, Object> prefs = const <String, Object>{},
    Size size = const Size(390, 1000),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(prefs);
    final ProviderContainer container = ProviderContainer(
      overrides: _baseOverrides(repo),
    );
    addTearDown(container.dispose);
    await container.read(subscriptionListProvider.notifier).load();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: <Locale>[Locale('zh'), Locale('en')],
          home: AppShell(),
        ),
      ),
    );
    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return container;
  }

  Future<void> goToAddStep(WidgetTester tester) async {
    expect(find.text('欢迎使用 MAZHA'), findsOneWidget);
    await tester.tap(find.text('开始使用'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('添加订阅源'), findsOneWidget);
  }

  testWidgets('全新用户先看到欢迎屏「开始使用」，不显示导航栏', (tester) async {
    final _FakeRepo repo = _FakeRepo();
    final ProviderContainer container = await pumpShell(tester, repo);
    expect(tester.takeException(), isNull);
    expect(find.byType(StartView), findsOneWidget);
    expect(find.text('欢迎使用 MAZHA'), findsOneWidget);
    expect(find.text('开始使用'), findsOneWidget);
    expect(find.text('添加并开始'), findsNothing);
    expect(find.byType(NavigationDock), findsNothing);
    // 还没提交任何东西，不应触发解析。
    expect(repo.parsedUrls, isEmpty);
    expect(container.read(subscriptionListProvider).urls, isEmpty);

    await goToAddStep(tester);
    expect(find.text('添加并开始'), findsOneWidget);
    expect(find.byType(NavigationDock), findsNothing);
  });

  testWidgets('空输入点「添加并开始」给出提示，不触发解析', (tester) async {
    final _FakeRepo repo = _FakeRepo();
    await pumpShell(tester, repo);
    await goToAddStep(tester);
    await tester.tap(find.text('添加并开始'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('先填一个订阅地址'), findsOneWidget);
    expect(find.byType(StartView), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    expect(repo.parsedUrls, isEmpty);
  });

  testWidgets('无效订阅：留在引导页并提示，订阅地址被撤销', (tester) async {
    final _FakeRepo repo = _FakeRepo(error: StateError('bad subscription'));
    final ProviderContainer container = await pumpShell(tester, repo);
    const String url = 'https://bad.test/tvbox.json';
    await goToAddStep(tester);
    await tester.enterText(find.byType(TextField), url);
    await tester.tap(find.text('添加并开始'));
    for (int i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
    expect(find.byType(StartView), findsOneWidget);
    expect(find.byType(NavigationDock), findsNothing);
    expect(repo.parsedUrls, contains(url));
    expect(find.text('没有解析到可用内容，请检查订阅地址'), findsOneWidget);
    expect(find.text('重试'), findsOneWidget);
    expect(find.text('添加订阅源'), findsOneWidget);
    expect(container.read(subscriptionListProvider).urls, isEmpty);
  });

  testWidgets('无效后点重试解析成功 → 进入主界面', (tester) async {
    final _FakeRepo repo = _FakeRepo(error: StateError('bad subscription'));
    final ProviderContainer container = await pumpShell(tester, repo);
    const String url = 'https://retry.test/tvbox.json';
    await goToAddStep(tester);
    await tester.enterText(find.byType(TextField), url);
    await tester.tap(find.text('添加并开始'));
    for (int i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('没有解析到可用内容，请检查订阅地址'), findsOneWidget);
    // 修正后端后点「重试」。
    repo.error = null;
    await tester.tap(find.text('重试'));
    for (int i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
    expect(repo.parsedUrls.where((String u) => u == url).length, 2);
    expect(find.byType(StartView), findsNothing);
    expect(find.byType(NavigationDock), findsOneWidget);
    expect(container.read(subscriptionListProvider).urls, contains(url));
  });

  testWidgets('有效订阅：解析出站点后自动进入主界面，地址留在订阅列表', (tester) async {
    final _FakeRepo repo = _FakeRepo();
    final ProviderContainer container = await pumpShell(tester, repo);
    const String url = 'https://good.test/tvbox.json';
    await goToAddStep(tester);
    await tester.enterText(find.byType(TextField), url);
    await tester.tap(find.text('添加并开始'));
    for (int i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
    expect(repo.parsedUrls, contains(url));
    expect(find.byType(StartView), findsNothing);
    expect(find.byType(NavigationDock), findsOneWidget);
    expect(container.read(subscriptionListProvider).urls, contains(url));
    expect(container.read(activeSourceProvider).value?.ready, isTrue);
    // AppShell 成功进入时切回首页 tab。
    expect(container.read(shellProvider).index, kHomeTabIndex);
  });

  testWidgets('老用户（已保存订阅地址）直接进主界面，不显示引导页', (tester) async {
    final _FakeRepo repo = _FakeRepo();
    await pumpShell(
      tester,
      repo,
      prefs: <String, Object>{
        'subscription_urls': <String>['https://old.test/tvbox.json'],
      },
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(StartView), findsNothing);
    expect(find.byType(NavigationDock), findsOneWidget);
  });

  testWidgets('欢迎动画关键节点按序触发触觉（进入/演化/收束），关闭后不再触发', (tester) async {
    final _RecordingHapticsPlatform platform = _RecordingHapticsPlatform();
    DateTime now = DateTime(2026, 1, 1);
    ExpressiveHaptics.configure(
      enabled: true,
      platform: platform,
      clock: () => now,
    );
    addTearDown(() {
      ExpressiveHaptics.configure(
        enabled: true,
        platform: null,
        clock: DateTime.now,
      );
      ExpressiveHaptics.resetForTest();
    });

    final _FakeRepo repo = _FakeRepo();
    await pumpShell(tester, repo);
    // pumpShell 已推进 800ms；继续推进到动画结束，同时让虚拟时钟前进。
    for (int i = 0; i < 30; i++) {
      now = now.add(const Duration(milliseconds: 80));
      await tester.pump(const Duration(milliseconds: 80));
    }
    expect(tester.takeException(), isNull);
    expect(platform.levels, contains(ExpressiveHapticLevel.selection));
    expect(platform.levels, contains(ExpressiveHapticLevel.expand));
    expect(platform.levels, contains(ExpressiveHapticLevel.snap));
    // 不出现高频连续震动：关键节点各一次。
    final int selectionCount = platform.levels
        .where(
          (ExpressiveHapticLevel l) => l == ExpressiveHapticLevel.selection,
        )
        .length;
    final int expandCount = platform.levels
        .where((ExpressiveHapticLevel l) => l == ExpressiveHapticLevel.expand)
        .length;
    final int snapCount = platform.levels
        .where((ExpressiveHapticLevel l) => l == ExpressiveHapticLevel.snap)
        .length;
    expect(selectionCount, 1);
    expect(expandCount, 1);
    expect(snapCount, 1);

    // 关掉 MAZHA 触觉后，新的一次欢迎动画不再触发任何触觉。
    platform.levels.clear();
    ExpressiveHaptics.setEnabled(false);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await pumpShell(tester, _FakeRepo());
    for (int i = 0; i < 30; i++) {
      now = now.add(const Duration(milliseconds: 80));
      await tester.pump(const Duration(milliseconds: 80));
    }
    expect(platform.levels, isEmpty);
  });
}
