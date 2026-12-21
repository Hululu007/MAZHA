import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/catvod_repository.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/providers/mine_connectivity_providers.dart';
import 'package:m3_catvod/providers/subscription_providers.dart';
import 'package:m3_catvod/theme/app_theme.dart';
import 'package:m3_catvod/theme/color_tuple.dart';
import 'package:m3_catvod/ui/expressive/expressive_motion.dart';
import 'package:m3_catvod/ui/inherited.dart';
import 'package:m3_catvod/ui/mine/mine_view.dart';
import 'package:m3_catvod/ui/subscription/subscription_view.dart';
import 'package:m3_catvod/ui/widgets/dot_matrix_progress.dart';
import 'package:m3_catvod/ui/widgets/liquid_backdrop.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// R1.1「我的」页重设计：连通率真实检测口径、大状态卡可点进订阅管理、
/// 三张快捷卡、浅/深/AMOLED 渲染。
class _StubRepo extends CatVodRepository {
  _StubRepo() : super(api: null);
}

const TvBoxSite site = TvBoxSite(
  key: 's1',
  name: '示例源',
  type: 3,
  api: 's1',
  searchable: 1,
);
const TvBoxConfig config = TvBoxConfig(sites: <TvBoxSite>[site]);

ConnectivityProbeResult _okResult() =>
    ConnectivityProbeResult(ok: true, at: DateTime.now());

ConnectivityProbeResult _failResult() => ConnectivityProbeResult(
  ok: false,
  at: DateTime.now(),
  error: 'HTTP 500',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ExpressiveHaptics.resetForTest();
  });

  group('连通率统计口径', () {
    test('未检测完成时不出百分比（绝不用 100 顶替）', () {
      const List<String> urls = <String>[
        'https://a.test/tvbox.json',
        'https://b.test/tvbox.json',
        'https://c.test/tvbox.json',
      ];
      final ConnectivityState state = ConnectivityState(
        results: <String, ConnectivityProbeResult>{
          'https://a.test/tvbox.json': _okResult(),
          'https://b.test/tvbox.json': _failResult(),
        },
      );
      final ConnectivitySummary summary = summarizeConnectivity(urls, state);
      expect(summary.total, 3);
      expect(summary.tested, 2);
      expect(summary.pending, 1);
      expect(summary.complete, isFalse);
      expect(summary.percent, isNull);
    });

    test('全部有结果才出百分比', () {
      const List<String> urls = <String>[
        'https://a.test/tvbox.json',
        'https://b.test/tvbox.json',
        'https://c.test/tvbox.json',
      ];
      final ConnectivityState state = ConnectivityState(
        results: <String, ConnectivityProbeResult>{
          'https://a.test/tvbox.json': _okResult(),
          'https://b.test/tvbox.json': _okResult(),
          'https://c.test/tvbox.json': _failResult(),
        },
      );
      final ConnectivitySummary summary = summarizeConnectivity(urls, state);
      expect(summary.complete, isTrue);
      expect(summary.percent, 67);
    });

    test('重复地址去重、非 HTTP 地址不参与统计', () {
      const List<String> urls = <String>[
        'https://a.test/tvbox.json',
        '  https://a.test/tvbox.json  ',
        'file:///tmp/tvbox.json',
        '',
      ];
      final ConnectivityState state = ConnectivityState(
        results: <String, ConnectivityProbeResult>{
          'https://a.test/tvbox.json': _okResult(),
        },
      );
      final ConnectivitySummary summary = summarizeConnectivity(urls, state);
      expect(summary.total, 1);
      expect(summary.ok, 1);
      expect(summary.failed, 0);
      expect(summary.pending, 0);
      expect(summary.percent, 100);
    });

    test('探测函数返回 null 时保持未检测（不计入失败）', () async {
      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          connectivityProbeProvider.overrideWithValue(
            (String url) async => null,
          ),
        ],
      );
      addTearDown(container.dispose);
      await container
          .read(mineConnectivityProvider.notifier)
          .probe(const <String>['https://a.test/tvbox.json']);
      final ConnectivityState state = container.read(mineConnectivityProvider);
      expect(state.results, isEmpty);
      expect(state.probing, isEmpty);
      final ConnectivitySummary summary = summarizeConnectivity(
        const <String>['https://a.test/tvbox.json'],
        state,
      );
      expect(summary.pending, 1);
      expect(summary.percent, isNull);
    });
  });

  group('点阵进度（DotMatrixProgress）', () {
    test('点距 / 终点下标：0 在最左、1 在最右、非法值钳制', () {
      expect(DotMatrixPainter.countFor(60), 10);
      expect(DotMatrixPainter.countFor(0), 0);
      expect(DotMatrixPainter.countFor(-5), 0);
      expect(DotMatrixPainter.markerIndexFor(10, 0), 0);
      expect(DotMatrixPainter.markerIndexFor(10, 1), 9);
      expect(DotMatrixPainter.markerIndexFor(10, 0.5), 5);
      expect(DotMatrixPainter.markerIndexFor(10, 2), 9);
      expect(DotMatrixPainter.markerIndexFor(10, -1), 0);
      expect(DotMatrixPainter.markerIndexFor(10, double.nan), 0);
      expect(DotMatrixPainter.countFor(1e6), 200);
    });
  });

  group('MineView R1.1 布局', () {
    Widget host(
      ProviderContainer container, {
      ThemeData? theme,
      double gutter = 0,
    }) {
      final Widget mine = gutter > 0
          ? DockGutterScope(right: gutter, child: const MineView())
          : const MineView();
      return UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: theme,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const <Locale>[Locale('zh'), Locale('en')],
          home: Scaffold(body: mine),
        ),
      );
    }

    ProviderContainer makeContainer(ConnectivityProbe probe) {
      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          catVodRepositoryProvider.overrideWithValue(_StubRepo()),
          subscriptionProvider.overrideWith((ref) async => config),
          parsedConfigProvider.overrideWith(
            (ref) async => const ParsedConfig(
              config: config,
              sourceUrl: 'https://a.test/tvbox.json',
              elapsedMs: 128,
            ),
          ),
          connectivityProbeProvider.overrideWithValue(probe),
        ],
      );
      return container;
    }

    testWidgets('连通率来自真实探测结果（50%），大卡整卡点击进订阅管理', (tester) async {
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues(<String, Object>{
        'subscription_urls': <String>[
          'https://a.test/tvbox.json',
          'https://b.test/tvbox.json',
        ],
      });
      final ProviderContainer container = makeContainer((String url) async {
        return url.contains('a.test') ? _okResult() : _failResult();
      });
      addTearDown(container.dispose);
      await container.read(subscriptionListProvider.notifier).load();

      await tester.pumpWidget(host(container));
      for (int i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);

      expect(find.byType(LiquidBackdrop), findsOneWidget);
      final Finder bigNumber = find.byWidgetPredicate(
        (Widget w) => w is Text && w.data == '50' && w.style?.fontSize == 88,
      );
      expect(bigNumber, findsOneWidget);
      expect(find.text('订阅源概览'), findsOneWidget);
      expect(find.text('一般'), findsOneWidget);
      expect(find.text('%'), findsOneWidget);
      expect(find.text('连通率'), findsOneWidget);
      expect(find.text('50%'), findsNothing);
      expect(find.text('未检测'), findsNothing);
      // 2×2 真实数据指标 + 各自点阵进度条。
      expect(find.text('订阅源总数'), findsOneWidget);
      expect(find.text('正常连通'), findsOneWidget);
      expect(find.text('异常不可用'), findsOneWidget);
      expect(find.text('尚未检测'), findsOneWidget);
      expect(find.byType(DotMatrixProgress), findsNWidgets(4));
      // 当前点播源与解析耗时/内核状态整合进同一张大卡，不再有独立卡片。
      expect(find.text('当前点播源'), findsOneWidget);
      expect(find.text('示例源'), findsOneWidget);
      expect(find.text('解析耗时'), findsOneWidget);
      expect(find.text('内核'), findsOneWidget);
      expect(find.text('已就绪'), findsOneWidget);
      // 大数字在整卡 InkWell 内（不再是不可点的纯展示面板）。
      expect(
        find.ancestor(of: bigNumber, matching: find.byType(InkWell)),
        findsWidgets,
      );

      // 整卡点击（点标签区域也在 InkWell 里）→ 订阅源管理页。
      await tester.tap(find.text('连通率'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(SubscriptionView), findsOneWidget);
    });

    testWidgets('探测返回 null 时显示「未检测」，不显示 100%', (tester) async {
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues(<String, Object>{
        'subscription_urls': <String>['https://a.test/tvbox.json'],
      });
      final ProviderContainer container = makeContainer(
        (String url) async => null,
      );
      addTearDown(container.dispose);
      await container.read(subscriptionListProvider.notifier).load();

      await tester.pumpWidget(host(container));
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);
      expect(find.text('未检测'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (Widget w) =>
              w is Text && w.data == '\u2014' && w.style?.fontSize == 88,
        ),
        findsOneWidget,
      );
      expect(
        find.byWidgetPredicate(
          (Widget w) =>
              w is Text &&
              w.style?.fontSize == 88 &&
              (w.data == '100' || w.data == '0'),
        ),
        findsNothing,
      );
    });

    testWidgets('全部不连通显示 0%', (tester) async {
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues(<String, Object>{
        'subscription_urls': <String>[
          'https://a.test/tvbox.json',
          'https://b.test/tvbox.json',
        ],
      });
      final ProviderContainer container = makeContainer(
        (String url) async => _failResult(),
      );
      addTearDown(container.dispose);
      await container.read(subscriptionListProvider.notifier).load();

      await tester.pumpWidget(host(container));
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);
      expect(
        find.byWidgetPredicate(
          (Widget w) =>
              w is Text && w.data == '0' && w.style?.fontSize == 88,
        ),
        findsOneWidget,
      );
      expect(find.text('不可用'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (Widget w) => w is Text && w.data == '100' && w.style?.fontSize == 88,
        ),
        findsNothing,
      );
    });

    testWidgets('探测中显示「检测中」，3 源 2 通 1 断显示 67% 与「一般」', (tester) async {
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues(<String, Object>{
        'subscription_urls': <String>[
          'https://a.test/tvbox.json',
          'https://b.test/tvbox.json',
          'https://c.test/tvbox.json',
        ],
      });
      final Completer<ConnectivityProbeResult?> gate =
          Completer<ConnectivityProbeResult?>();
      final ProviderContainer container = makeContainer((String url) async {
        if (url.contains('c.test')) {
          return gate.future;
        }
        return _okResult();
      });
      addTearDown(container.dispose);
      await container.read(subscriptionListProvider.notifier).load();

      await tester.pumpWidget(host(container));
      for (int i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);
      expect(find.text('检测中'), findsOneWidget);

      gate.complete(_failResult());
      for (int i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);
      expect(find.text('检测中'), findsNothing);
      expect(find.text('一般'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (Widget w) =>
              w is Text && w.data == '67' && w.style?.fontSize == 88,
        ),
        findsOneWidget,
      );
      // 点阵进度条数量恒为 4（四个指标各一条）。
      expect(find.byType(DotMatrixProgress), findsNWidgets(4));
    });

    testWidgets('浅色 / 深色 / AMOLED 主题都能渲染，三张快捷卡仍是 secondaryContainer', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ColorScheme seedLight = ColorScheme.fromSeed(
        seedColor: const Color(0xFF2E7D32),
      );
      final ColorScheme seedDark = ColorScheme.fromSeed(
        seedColor: const Color(0xFF2E7D32),
        brightness: Brightness.dark,
      );
      final ColorScheme amoled = toAmoledScheme(seedDark);
      final List<ThemeData> themes = <ThemeData>[
        buildAppTheme(colorScheme: seedLight, brightness: Brightness.light),
        buildAppTheme(colorScheme: seedDark, brightness: Brightness.dark),
        buildAppTheme(colorScheme: amoled, brightness: Brightness.dark),
      ];

      for (final ThemeData theme in themes) {
        SharedPreferences.setMockInitialValues(<String, Object>{
          'subscription_urls': <String>['https://a.test/tvbox.json'],
        });
        final ProviderContainer container = makeContainer(
          (String url) async => _okResult(),
        );
        addTearDown(container.dispose);
        await container.read(subscriptionListProvider.notifier).load();

        await tester.pumpWidget(host(container, theme: theme));
        for (int i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(tester.takeException(), isNull);
        expect(find.byType(LiquidBackdrop), findsOneWidget);
        final Color quickColor = theme.colorScheme.secondaryContainer;
        expect(
          find.byWidgetPredicate(
            (Widget w) =>
                w is DecoratedBox &&
                w.decoration is BoxDecoration &&
                (w.decoration as BoxDecoration).color == quickColor,
          ),
          findsNWidgets(3),
        );
        // 卸载，释放背景动画，避免测试结束仍挂着 ticker。
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    });

    testWidgets('竖挂浮条占位时，大状态卡数据 / 第三张快捷卡让开浮条', (tester) async {
      tester.view.physicalSize = const Size(640, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues(<String, Object>{
        'subscription_urls': <String>['https://a.test/tvbox.json'],
      });
      final ProviderContainer container = makeContainer(
        (String url) async => _okResult(),
      );
      addTearDown(container.dispose);
      await container.read(subscriptionListProvider.notifier).load();

      const double gutter = 96;
      await tester.pumpWidget(host(container, gutter: gutter));
      for (int i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(tester.takeException(), isNull);

      // Hero 内边距 18 + 大卡内边距 22 + 浮条 96。
      const double cardRight = 640 - 18 - 22 - gutter + 0.5;
      final Rect source = tester.getRect(find.text('示例源'));
      expect(source.right, lessThanOrEqualTo(cardRight));
      final Rect kernel = tester.getRect(find.text('已就绪'));
      expect(kernel.right, lessThanOrEqualTo(cardRight));

      // 快捷区外层 Padding 16 + 浮条 96。
      final Rect liveCard = tester.getRect(
        find
            .ancestor(
              of: find.text('直播'),
              matching: find.byType(MotionPressable),
            )
            .first,
      );
      expect(liveCard.right, lessThanOrEqualTo(640 - 16 - gutter + 0.5));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
}
