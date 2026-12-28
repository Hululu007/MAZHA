import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/ui/interaction/site_interaction_controller.dart';
import 'package:m3_catvod/ui/interaction/site_interaction_host.dart';

const String _qr =
    'https://b.quark.cn/apps/test?ssb=weblogin&token=secret-token';

Map<String, Object?> _shown({
  String id = 'guard-1',
  String mode = 'login',
  String qrData = _qr,
}) => <String, Object?>{
  'type': 'shown',
  'id': id,
  'provider': 'quark',
  'siteKey': 'WoGG',
  'siteName': '玩偶哥哥 | 4K弹幕',
  'mode': mode,
  'qrData': qrData,
};

Widget _app(SiteInteractionController controller) => MaterialApp(
  navigatorKey: appNavigatorKey,
  theme: ThemeData(useMaterial3: true),
  builder: (context, child) => SiteInteractionHost(
    controller: controller,
    child: child ?? const SizedBox.shrink(),
  ),
  home: const Scaffold(body: Center(child: Text('首页'))),
);

void main() {
  test('控制器接收站源扫码事件，并保留来源、模式和二维码内容', () async {
    String? dismissedProvider;
    final controller = SiteInteractionController(
      dismissGuard: (provider) async {
        dismissedProvider = provider;
        return true;
      },
    );

    controller.handleEvent(_shown(mode: 'accelerate'));
    expect(controller.active, isNotNull);
    expect(controller.active!.mode, SiteQrMode.accelerate);
    expect(controller.active!.providerLabel, '夸克网盘');
    expect(controller.active!.siteLabel, '玩偶哥哥 | 4K弹幕');
    expect(controller.active!.qrData, _qr);

    // 空二维码与不匹配的关闭事件不能影响当前交互。
    controller.handleEvent(_shown(id: 'other', qrData: ''));
    controller.handleEvent(<String, Object?>{'type': 'closed', 'id': 'other'});
    expect(controller.active?.id, 'guard-1');

    await controller.dismiss();
    expect(dismissedProvider, 'quark');
    expect(controller.active, isNull);
    expect(controller.busy, isFalse);
  });

  test('原生关闭失败时保留面板并给出就近错误', () async {
    final controller = SiteInteractionController(
      dismissGuard: (provider) async => false,
    );
    controller.handleEvent(_shown());
    await controller.dismiss();
    expect(controller.active?.id, 'guard-1');
    expect(controller.errorMessage, '站源验证尚未关闭，请再试一次');
  });

  testWidgets('站源二维码面板区分官方授权，且不把二维码内容读给读屏', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(707, 823);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final SemanticsHandle semantics = tester.ensureSemantics();

    final controller = SiteInteractionController(
      dismissGuard: (provider) async => true,
    );
    controller.handleEvent(_shown(mode: 'login'));
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    expect(find.text('站源验证'), findsOneWidget);
    expect(find.text('玩偶哥哥 | 4K弹幕 · 夸克网盘'), findsOneWidget);
    expect(find.text('使用夸克 APP 扫码登录当前站源。'), findsOneWidget);
    expect(find.textContaining('不是 MAZHA 的网盘账号授权'), findsOneWidget);
    expect(find.textContaining('DoH 或 DNS'), findsOneWidget);
    expect(find.textContaining('secret-token'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('secret-token')), findsNothing);
    expect(find.bySemanticsLabel('夸克网盘站源登录二维码，请使用对应 APP 扫描'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('加速模式使用「再扫一次」，关闭按钮调用站源关闭回调', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(368, 905);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var calls = 0;
    var allowed = false;
    final controller = SiteInteractionController(
      dismissGuard: (provider) async {
        calls++;
        return allowed;
      },
    );
    controller.handleEvent(_shown(mode: 'accelerate'));
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();
    expect(find.text('使用夸克 APP 再扫一次，为当前站源加速。'), findsOneWidget);

    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('站源验证尚未关闭，请再试一次'), findsOneWidget);
    expect(find.text('站源验证'), findsOneWidget);

    allowed = true;
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(controller.active, isNull);
    expect(find.text('站源验证'), findsNothing);
  });

  testWidgets('原生关闭事件移除面板并恢复宿主页面', (WidgetTester tester) async {
    final controller = SiteInteractionController(
      dismissGuard: (provider) async => true,
    );
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();
    expect(find.text('首页'), findsOneWidget);

    controller.handleEvent(_shown());
    await tester.pumpAndSettle();
    expect(find.text('站源验证'), findsOneWidget);

    controller.handleEvent(<String, Object?>{
      'type': 'closed',
      'id': 'guard-1',
    });
    await tester.pumpAndSettle();
    expect(find.text('站源验证'), findsNothing);
    expect(find.text('首页'), findsOneWidget);
  });

  testWidgets('低高度窗口下面板可滚动且不溢出', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(823, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = SiteInteractionController(
      dismissGuard: (provider) async => true,
    );
    controller.handleEvent(_shown());
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('站源验证'), findsOneWidget);
  });
}
