import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/l10n/ui_localizations.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/providers/playback_providers.dart';
import 'package:m3_catvod/providers/tmdb_providers.dart';
import 'package:m3_catvod/ui/detail/detail_version_bar.dart';
import 'package:m3_catvod/ui/detail/line_chips.dart';
import 'package:m3_catvod/ui/detail/unified_detail_view.dart';
import 'package:m3_catvod/ui/expressive/expressive_chips.dart';

EpisodeGroup _line(String label, {String sampleUrl = ''}) {
  return EpisodeGroup(
    flag: label,
    label: label,
    lineName: label,
    sourceName: label,
    sampleUrl: sampleUrl,
    episodes: const <Episode>[
      Episode(name: '第1集', url: 'https://cdn.example.com/1.m3u8'),
    ],
  );
}

Widget _barHost(Widget child, {TextScaler textScaler = TextScaler.noScaling}) {
  return MaterialApp(
    locale: const Locale('zh', 'CN'),
    supportedLocales: AppStrings.supportedLocales,
    localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
      AppStrings.delegate,
      M3UiLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    home: Builder(
      builder: (BuildContext context) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: textScaler),
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: Center(child: child),
            ),
          ),
        );
      },
    ),
  );
}

Vod _probeVod({bool twoLines = true}) {
  const String oneLine =
      r'第1集$https://cdn.invalid/a1.m3u8#第2集$https://cdn.invalid/a2.m3u8';
  const String twoLinesPlayUrl =
      r'第1集$https://cdn.invalid/a1.m3u8#第2集$https://cdn.invalid/a2.m3u8'
      r'$$$'
      r'第1集$https://cdn.invalid/b1.m3u8#第2集$https://cdn.invalid/b2.m3u8';
  return Vod(
    vodId: 'probe-1',
    vodName: 'P14-D 详情页测试作品',
    vodYear: '2026',
    vodPlayFrom: twoLines ? r'线路A$$$线路B' : '线路A',
    vodPlayUrl: twoLines ? twoLinesPlayUrl : oneLine,
  );
}

/// 用真实的统一详情页渲染，隔离 TMDB/网络；播放设置只读测试内存。
Future<ProviderContainer> _pumpDetail(
  WidgetTester tester, {
  required List<AggregateHit> hits,
}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final ProviderContainer container = ProviderContainer(
    overrides: [
      detailProvider.overrideWith(
        (Ref ref, Object? query) async => _probeVod(),
      ),
      tmdbInfoProvider.overrideWith((Ref ref, Object? query) async => null),
      tmdbApiKeyProvider.overrideWith((Ref ref) async => ''),
    ],
  );
  addTearDown(container.dispose);
  await container.read(playbackSettingsProvider.notifier).load();
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: const Locale('zh', 'CN'),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          AppStrings.delegate,
          M3UiLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: UnifiedDetailView(
          title: 'P14-D 详情页测试作品',
          year: '2026',
          hits: hits,
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return container;
}

AggregateHit _hit(TvBoxSite site, {bool twoLines = true}) {
  return AggregateHit(
    site: site,
    vod: _probeVod(twoLines: twoLines),
    configVersion: 'test',
  );
}

void main() {
  const TvBoxSite siteA = TvBoxSite(
    key: 'site-a',
    name: 'Site A',
    type: 1,
    api: 'https://a.invalid/api',
  );
  const TvBoxSite siteB = TvBoxSite(
    key: 'site-b',
    name: 'Site B',
    type: 1,
    api: 'https://b.invalid/api',
  );

  testWidgets('单站源单线路时不渲染片源与线路区', (WidgetTester tester) async {
    await tester.pumpWidget(
      _barHost(
        DetailVersionBar(
          sourceCount: 1,
          currentSourceName: 'Site A',
          onPickSource: () {},
          groups: <EpisodeGroup>[_line('线路A')],
          selectedLineIndex: 0,
          onSelectLine: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('片源与线路'), findsNothing);
    expect(
      find.byKey(const ValueKey<String>('detail-source-picker')),
      findsNothing,
    );
    expect(find.byType(LineChips), findsNothing);
  });

  testWidgets('多站源与多线路集中显示，选择会交回外层', (WidgetTester tester) async {
    int sourcePicks = 0;
    final List<int> linePicks = <int>[];
    await tester.pumpWidget(
      _barHost(
        DetailVersionBar(
          sourceCount: 3,
          currentSourceName: 'Site A',
          onPickSource: () => sourcePicks++,
          groups: <EpisodeGroup>[_line('线路A'), _line('线路B')],
          selectedLineIndex: 0,
          onSelectLine: linePicks.add,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('片源与线路'), findsOneWidget);
    expect(find.text('换源（3）'), findsOneWidget);
    expect(find.text('线路A'), findsOneWidget);
    expect(find.text('线路B'), findsOneWidget);

    final ExpressiveChip picker = tester.widget<ExpressiveChip>(
      find.byKey(const ValueKey<String>('detail-source-picker')),
    );
    expect(picker.role, ExpressiveChipRole.assist);
    expect(picker.semanticLabel, contains('当前：Site A'));
    expect(picker.semanticLabel, contains('共 3 个来源'));

    await tester.tap(find.text('换源（3）'));
    await tester.pump();
    expect(sourcePicks, 1);

    await tester.tap(find.text('线路B'));
    await tester.pump();
    expect(linePicks, <int>[1]);
  });

  testWidgets('只有一个站源但有多线路时只显示线路选择', (WidgetTester tester) async {
    await tester.pumpWidget(
      _barHost(
        DetailVersionBar(
          sourceCount: 1,
          currentSourceName: 'Site A',
          onPickSource: () {},
          groups: <EpisodeGroup>[_line('线路A'), _line('线路B')],
          selectedLineIndex: 1,
          onSelectLine: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('片源与线路'), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('detail-source-picker')),
      findsNothing,
    );
    expect(find.byType(LineChips), findsOneWidget);
    expect(find.text('线路B'), findsOneWidget);
  });

  testWidgets('多站源但只有一条线路时只显示来源选择', (WidgetTester tester) async {
    await tester.pumpWidget(
      _barHost(
        DetailVersionBar(
          sourceCount: 2,
          currentSourceName: 'Site A',
          onPickSource: () {},
          groups: <EpisodeGroup>[_line('线路A')],
          selectedLineIndex: 0,
          onSelectLine: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('片源与线路'), findsOneWidget);
    expect(find.text('换源（2）'), findsOneWidget);
    expect(find.byType(LineChips), findsNothing);
  });

  testWidgets('320dp 与 2 倍字号下片源线路区不溢出', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _barHost(
        DetailVersionBar(
          sourceCount: 4,
          currentSourceName: '一个特别长的站源名字用来检查无障碍字号',
          onPickSource: () {},
          groups: <EpisodeGroup>[_line('一个特别长的线路名称甲'), _line('一个特别长的线路名称乙')],
          selectedLineIndex: 0,
          onSelectLine: (_) {},
        ),
        textScaler: const TextScaler.linear(2.0),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('统一详情页单站源单线路时不出现空切换条', (WidgetTester tester) async {
    await _pumpDetail(
      tester,
      hits: <AggregateHit>[_hit(siteA, twoLines: false)],
    );

    expect(
      find.byKey(const ValueKey<String>('detail-source-picker')),
      findsNothing,
    );
    expect(find.text('片源与线路'), findsNothing);
    expect(find.byIcon(Icons.swap_horiz_rounded), findsNothing);
    expect(find.text('播放'), findsOneWidget);
    expect(find.text('查看集数'), findsOneWidget);
  });

  testWidgets('统一详情页多站源多线路时换源与线路入口集中且可切换', (WidgetTester tester) async {
    await _pumpDetail(tester, hits: <AggregateHit>[_hit(siteA), _hit(siteB)]);

    expect(
      find.byKey(const ValueKey<String>('detail-source-picker')),
      findsOneWidget,
    );
    expect(find.text('换源（2）'), findsOneWidget);
    expect(find.text('片源与线路'), findsOneWidget);
    expect(find.text('线路A'), findsOneWidget);
    expect(find.text('线路B'), findsOneWidget);
    expect(find.byIcon(Icons.swap_horiz_rounded), findsNothing);
    expect(find.text('查看集数'), findsOneWidget);

    final Finder sourcePicker = find.byKey(
      const ValueKey<String>('detail-source-picker'),
    );
    await tester.ensureVisible(sourcePicker);
    await tester.pumpAndSettle();
    await tester.tap(sourcePicker);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.widgetWithText(ListTile, 'Site B'), findsOneWidget);

    await tester.tap(find.widgetWithText(ListTile, 'Site B'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    final ExpressiveChip picker = tester.widget<ExpressiveChip>(
      find.byKey(const ValueKey<String>('detail-source-picker')),
    );
    expect(picker.semanticLabel, contains('当前：Site B'));
  });
}
