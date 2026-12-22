import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';
import 'package:m3_catvod/theme/dynamic_accent.dart';
import 'package:m3_catvod/theme/theme_style.dart';
import 'package:m3_catvod/ui/navigation_dock.dart';
import 'package:m3_catvod/ui/shell/app_shell.dart';

/// P10-R3：交替开关 Fold6 内/外屏时，fold_probe 事件流并不总会再发一帧新的
/// 布局信息。AppShell 在窗口指标变化/回到前台时补查一次 snapshot，Dock 必须
/// 从横栏切到竖挂、再切回横栏，否则内屏会出现外屏形态的底部横栏。
class _GlassOffAppearance extends AppearanceNotifier {
  @override
  AppearanceSettings build() =>
      const AppearanceSettings(liquidGlassMode: LiquidGlassMode.none);
}

void main() {
  const TvBoxSite site = TvBoxSite(
    key: 'csp_Demo',
    name: '示例源',
    type: 3,
    api: 'csp_Demo',
    searchable: 1,
  );
  const MethodChannel foldProbe = MethodChannel('m3catvod/fold_probe');
  String posture = 'UNKNOWN';

  setUp(() {
    posture = 'UNKNOWN';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(foldProbe, (MethodCall call) async {
          if (call.method == 'snapshot') {
            return <String, Object?>{
              'posture': posture,
              'foldCount': posture == 'FLAT' ? 1 : 0,
            };
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(foldProbe, null);
  });

  testWidgets('内/外屏切换后补查 fold_probe snapshot，Dock 形态随之切换', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1856, 2160);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appearanceProvider.overrideWith(_GlassOffAppearance.new),
          systemAccentProvider.overrideWith((Ref ref) async => null),
          subscriptionProvider.overrideWith(
            (Ref ref) async => const TvBoxConfig(sites: <TvBoxSite>[site]),
          ),
          homeContentProvider.overrideWith(
            (Ref ref, String siteKey) async => const HomeContent(
              categories: <VodCategory>[
                VodCategory(typeId: '1', typeName: '电影'),
              ],
              list: <Vod>[
                Vod(vodId: '1', vodName: '测试影片 1'),
                Vod(vodId: '2', vodName: '测试影片 2'),
              ],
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
        ],
        child: const MaterialApp(home: AppShell()),
      ),
    );
    for (int i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    NavigationDock dock() => tester.widget<NavigationDock>(
      find.byType(NavigationDock),
    );
    expect(dock().axis, Axis.horizontal, reason: '外屏（UNKNOWN）必须是底部横栏');

    posture = 'FLAT';
    tester.binding.handleMetricsChanged();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(dock().axis, Axis.vertical, reason: '切到内屏后必须补查快照并切回右侧竖挂');

    posture = 'UNKNOWN';
    tester.binding.handleMetricsChanged();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();
    expect(dock().axis, Axis.horizontal, reason: '切回外屏后必须恢复底部横栏');
  });
}
