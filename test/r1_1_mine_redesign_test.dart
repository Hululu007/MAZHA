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
import 'package:m3_catvod/ui/widgets/liquid_card_flow.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// R1.2「我的」页重设计后的兼容测试：连通率真实检测口径、紧凑状态卡
/// （参考 Body Report 排版）整卡可点进订阅管理、浅/深/AMOLED 渲染、
/// 浮条留白。状态卡内部是 [LiquidCardFlow]，Mine 整页不再有液态底层背景。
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

  group('MineView R1.2 布局', () {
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

    Finder bigNumber(String text) => find.byWidgetPredicate(
      (Widget w) => w is Text && w.data == text && w.style?.fontSize == 40,
    );

    testWidgets('紧凑状态卡：50% 真实数据、Body Report 排版结构、整卡点击进订阅管理', (
      tester,
    ) async {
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

      // 整页不再有液态底层背景；液态流动只在状态卡内部。
      expect(find.byType(LiquidCardFlow), findsOneWidget);
      expect(find.byType(DotMatrixProgress), findsNothing);

      // 参考红色 Body Report 卡片：标题行 / 大号连通率（+ 独立 %）/ 状态 /
      // Low–Normal–High 刻度尺 / 底部三组统计。
      expect(bigNumber('50'), findsOneWidget);
      expect(find.text('订阅源概览'), findsOneWidget);
      expect(find.text('2 个'), findsOneWidget);
      expect(find.text('一般'), findsNWidgets(2)); // 状态分级 + 刻度中段标签
      expect(find.text('较差'), findsOneWidget);
      expect(find.text('优秀'), findsOneWidget);
      expect(find.text('%'), findsOneWidget);
      expect(find.text('连通率'), findsOneWidget);
      expect(find.text('50%'), findsNothing);
      expect(find.text('未检测'), findsNothing);

      expect(find.text('正常连通'), findsOneWidget);
      expect(find.text('异常不可用'), findsOneWidget);
      expect(find.text('尚未检测'), findsOneWidget);
      expect(find.text('订阅源总数'), findsNothing);

      // 旧的「当前点播源」「运行概览」数据卡与独立指标卡不得重现。
      expect(find.text('当前点播源'), findsNothing);
      expect(find.text('示例源'), findsNothing);
      expect(find.text('解析耗时'), findsNothing);
      expect(find.text('内核'), findsNothing);
      expect(find.text('已就绪'), findsNothing);
      // 直播与下方重复的外观入口已移除。
      expect(find.text('直播'), findsNothing);
      expect(find.text('外观'), findsNothing);

      // 整卡是一个 MotionPressable（大数字在它内部）。
      final Finder card = find
          .ancestor(
            of: bigNumber('50'),
            matching: find.byType(MotionPressable),
          )
          .first;
      expect(card, findsOneWidget);
      // 紧凑：状态卡高度明显小于 R1.1 的超大卡（旧卡约 330+）。
      expect(tester.getRect(card).height, lessThan(230));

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
      expect(bigNumber('\u2014'), findsOneWidget);
      expect(bigNumber('100'), findsNothing);
      expect(bigNumber('0'), findsNothing);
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
      expect(bigNumber('0'), findsOneWidget);
      expect(find.text('不可用'), findsOneWidget);
      expect(bigNumber('100'), findsNothing);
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
      expect(find.text('一般'), findsNWidgets(2));
      expect(bigNumber('67'), findsOneWidget);
      expect(find.text('3 个'), findsOneWidget);
      expect(find.byType(DotMatrixProgress), findsNothing);
    });

    testWidgets('浅色 / 深色 / AMOLED：卡内液态色随主题，状态卡以下不再有整页液态', (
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
        final LiquidCardFlow flow = tester.widget<LiquidCardFlow>(
          find.byType(LiquidCardFlow),
        );
        expect(flow.colors, <Color>[
          theme.colorScheme.primary,
          theme.colorScheme.tertiary,
          theme.colorScheme.secondary,
        ]);
        expect(flow.base, isNot(equals(0)));
        // 卸载，释放背景动画，避免测试结束仍挂着 ticker。
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    });

    testWidgets('竖挂浮条占位时，状态卡内容与设置行让开浮条', (tester) async {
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

      // 外层 Padding 16 + 卡内 Padding 16 + 浮条 96。
      const double cardContentRight = 640 - 16 - 16 - gutter + 0.5;
      for (final String label in <String>['正常连通', '异常不可用', '尚未检测']) {
        expect(
          tester.getRect(find.text(label)).right,
          lessThanOrEqualTo(cardContentRight),
        );
      }
      // 设置行：外层 16 + 行右内边距 12 + 浮条 96。
      expect(
        tester.getRect(find.text('数据与同步')).right,
        lessThanOrEqualTo(640 - 16 - 12 - gutter + 0.5),
      );

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
}
