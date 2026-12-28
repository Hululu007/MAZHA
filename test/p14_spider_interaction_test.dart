import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/l10n/ui_localizations.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/ui/expressive/expressive_buttons.dart';
import 'package:m3_catvod/ui/interaction/site_interaction_controller.dart';
import 'package:m3_catvod/ui/interaction/site_interaction_host.dart';
import 'package:m3_catvod/ui/interaction/spider_interaction_controller.dart';

const String _qr =
    'https://b.quark.cn/apps/test?ssb=weblogin&token=spider-secret';

Map<String, Object?> _input({
  required String name,
  required String type,
  required String label,
  String value = '',
  List<String>? values,
  bool required = false,
  bool enabled = true,
  bool multiple = false,
  String helperText = '',
  List<Map<String, Object?>> choices = const <Map<String, Object?>>[],
  Map<String, Object?>? error,
}) => <String, Object?>{
  'name': name,
  'type': type,
  'label': label,
  'helperText': helperText,
  'required': required,
  'min': 0,
  'max': 200,
  'enabled': enabled,
  'multiple': multiple,
  'value': values ?? value,
  'choices': choices,
  if (error != null) 'error': error,
};

Map<String, Object?> _snapshot({
  String id = 'dialog-1',
  String title = '站源登录',
  String message = '请输入站源账号信息',
  String? qrcode,
  String? image,
  bool copyable = false,
  bool cancelable = true,
  bool defaultButtons = false,
  bool busy = false,
  String? activeButton,
  List<Map<String, Object?>>? inputs,
  List<Map<String, Object?>>? buttons,
}) => <String, Object?>{
  'id': id,
  'title': title,
  'message': message,
  'copyable': copyable,
  'cancelable': cancelable,
  'defaultButtons': defaultButtons,
  'qrcodeSize': 220,
  if (qrcode != null) 'qrcode': qrcode,
  if (image != null) 'image': image,
  'busy': busy,
  if (activeButton != null) 'activeButton': activeButton,
  'inputs':
      inputs ??
      <Map<String, Object?>>[
        _input(
          name: 'username',
          type: 'text',
          label: '用户名',
          value: 'alice',
          required: true,
        ),
      ],
  'buttons':
      buttons ??
      <Map<String, Object?>>[
        <String, Object?>{'id': 'cancel', 'label': '取消', 'enabled': true},
        <String, Object?>{'id': 'ok', 'label': '提交', 'enabled': true},
      ],
};

Map<String, Object?> _event(
  String action,
  String id,
  Map<String, Object?> snapshot,
) => <String, Object?>{
  'action': action,
  'id': id,
  'snapshot': jsonEncode(snapshot),
};

Widget _app(
  SpiderInteractionController spider, {
  SiteInteractionController? site,
}) => MaterialApp(
  navigatorKey: appNavigatorKey,
  theme: ThemeData(useMaterial3: true),
  localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
    AppStrings.delegate,
    M3UiLocalizations.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: AppStrings.supportedLocales,
  builder: (context, child) => SiteInteractionHost(
    controller: site,
    spiderController: spider,
    child: child ?? const SizedBox.shrink(),
  ),
  home: const Scaffold(body: Center(child: Text('首页'))),
);

void main() {
  test('控制器解析快照并按 shown/refreshed/dismissed 排队', () async {
    final controller = SpiderInteractionController(
      submit: (id, buttonId, values) async => true,
      dismiss: (id) async => true,
    );
    controller.handleEvent(_event('shown', 'dialog-1', _snapshot()));
    controller.handleEvent(
      _event('shown', 'dialog-2', _snapshot(id: 'dialog-2', title: '第二个请求')),
    );
    expect(controller.active?.id, 'dialog-1');
    expect(controller.active?.inputs.single.value, 'alice');

    final refresh = _snapshot(
      inputs: <Map<String, Object?>>[
        _input(
          name: 'username',
          type: 'text',
          label: '用户名',
          value: 'alice',
          required: true,
          error: <String, Object?>{
            'code': 'required',
            'count': 1,
            'message': '请填写用户名',
          },
        ),
      ],
    );
    controller.handleEvent(_event('refreshed', 'dialog-1', refresh));
    expect(controller.active?.inputs.single.errorText, '请填写用户名 [required]');

    controller.handleEvent(<String, Object?>{
      'action': 'dismissed',
      'id': 'dialog-1',
      'snapshot': '{}',
    });
    expect(controller.active?.id, 'dialog-2');
    expect(controller.active?.title, '第二个请求');
  });

  test('排队中的新 shown 不会清掉当前 active 的提交等待态', () async {
    final Completer<bool> pending = Completer<bool>();
    final controller = SpiderInteractionController(
      submit: (id, buttonId, values) => pending.future,
      dismiss: (id) async => true,
    );
    controller.handleEvent(_event('shown', 'dialog-1', _snapshot()));
    controller.handleEvent(
      _event('shown', 'dialog-2', _snapshot(id: 'dialog-2', title: '第二个请求')),
    );
    unawaited(controller.submit('ok', <String, Object?>{'username': 'alice'}));
    await Future<void>.delayed(Duration.zero);
    expect(controller.sending, isTrue);

    controller.handleEvent(
      _event('shown', 'dialog-3', _snapshot(id: 'dialog-3', title: '第三个请求')),
    );
    expect(controller.active?.id, 'dialog-1');
    expect(controller.sending, isTrue);

    controller.handleEvent(<String, Object?>{
      'action': 'dismissed',
      'id': 'dialog-1',
      'snapshot': '{}',
    });
    expect(controller.active?.id, 'dialog-2');
    expect(controller.sending, isFalse);
    pending.complete(true);
    await Future<void>.delayed(Duration.zero);
  });

  testWidgets('Spider 表单支持输入、单选/多选并提交完整 values', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(707, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final List<Map<String, Object?>> submitted = <Map<String, Object?>>[];
    String? submittedButton;
    final SpiderInteractionController controller = SpiderInteractionController(
      submit: (id, buttonId, values) async {
        submittedButton = buttonId;
        submitted.add(values);
        return true;
      },
      dismiss: (id) async => true,
    );
    controller.handleEvent(
      _event(
        'shown',
        'dialog-1',
        _snapshot(
          inputs: <Map<String, Object?>>[
            _input(
              name: 'username',
              type: 'text',
              label: '用户名',
              value: 'alice',
              required: true,
            ),
            _input(name: 'password', type: 'password', label: '口令'),
            _input(
              name: 'quality',
              type: 'select',
              label: '清晰度',
              value: '1080',
              choices: <Map<String, Object?>>[
                <String, Object?>{'value': '720', 'label': '720P'},
                <String, Object?>{'value': '1080', 'label': '1080P'},
              ],
            ),
            _input(
              name: 'langs',
              type: 'multiselect',
              label: '语言',
              values: <String>['zh'],
              multiple: true,
              choices: <Map<String, Object?>>[
                <String, Object?>{'value': 'zh', 'label': '中文'},
                <String, Object?>{'value': 'en', 'label': '英文'},
              ],
            ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    expect(find.text('站源登录'), findsOneWidget);
    expect(find.text('请输入站源账号信息'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey<String>('spider-input-username')),
      'bob',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('spider-input-password')),
      'pw',
    );
    await tester.tap(find.text('720P'));
    await tester.pump();
    await tester.tap(find.text('英文'));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey<String>('spider-button-ok')));
    await tester.pump();
    expect(submittedButton, 'ok');
    expect(submitted, hasLength(1));
    expect(submitted.single['username'], 'bob');
    expect(submitted.single['password'], 'pw');
    expect(submitted.single['quality'], '720');
    expect(submitted.single['langs'], containsAll(<String>['zh', 'en']));
    expect(
      controller.sending,
      isTrue,
    ); // 回调已返回 true，仍等原生 refreshed/dismissed 收尾。

    controller.handleEvent(
      _event(
        'refreshed',
        'dialog-1',
        _snapshot(
          inputs: <Map<String, Object?>>[
            _input(
              name: 'username',
              type: 'text',
              label: '用户名',
              value: 'alice',
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(controller.sending, isFalse);
    controller.handleEvent(_event('dismissed', 'dialog-1', _snapshot()));
    await tester.pumpAndSettle();
    expect(find.text('首页'), findsOneWidget);
  });

  testWidgets('二维码语义不泄露载荷，关闭按钮走 Spider dismiss 回调', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(707, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final SemanticsHandle semantics = tester.ensureSemantics();
    var dismissCalls = 0;
    final SpiderInteractionController controller = SpiderInteractionController(
      dismiss: (id) async {
        dismissCalls++;
        return true;
      },
    );
    controller.handleEvent(
      _event('shown', 'dialog-1', _snapshot(qrcode: _qr, cancelable: true)),
    );
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    expect(find.textContaining('spider-secret'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('spider-secret')), findsNothing);
    expect(find.bySemanticsLabel('站源对话框二维码，请使用对应 APP 扫描'), findsOneWidget);
    await tester.tap(find.byTooltip('关闭站源请求'));
    await tester.pumpAndSettle();
    expect(dismissCalls, 1);
    expect(find.text('站源登录'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('复制消息使用剪贴板并显示已复制反馈', (WidgetTester tester) async {
    String? copied;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (
          MethodCall call,
        ) async {
          if (call.method == 'Clipboard.setData') {
            copied =
                (call.arguments as Map<Object?, Object?>)['text'] as String?;
          }
          return null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });
    final SpiderInteractionController controller = SpiderInteractionController(
      dismiss: (id) async => true,
    );
    controller.handleEvent(
      _event('shown', 'dialog-1', _snapshot(message: '复制这段文本', copyable: true)),
    );
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();
    await tester.tap(find.text('复制'));
    await tester.pump();
    expect(copied, '复制这段文本');
    expect(find.text('已复制'), findsOneWidget);
  });

  testWidgets('站源扫码与 Spider 表单按优先级共用同一宿主路由', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(707, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late final SiteInteractionController site;
    site = SiteInteractionController(
      dismissGuard: (provider) async {
        site.handleEvent(<String, Object?>{'type': 'closed', 'id': 'guard-1'});
        return true;
      },
    );
    final spider = SpiderInteractionController(dismiss: (id) async => true);
    site.handleEvent(<String, Object?>{
      'type': 'shown',
      'id': 'guard-1',
      'provider': 'quark',
      'siteName': '测试站源',
      'mode': 'login',
      'qrData': _qr,
    });
    spider.handleEvent(
      _event(
        'shown',
        'dialog-1',
        _snapshot(
          title: '站源表单',
          inputs: <Map<String, Object?>>[
            _input(name: 'token', type: 'text', label: 'Token', value: ''),
          ],
        ),
      ),
    );
    await tester.pumpWidget(_app(spider, site: site));
    await tester.pumpAndSettle();

    expect(find.text('站源验证'), findsOneWidget);
    expect(find.text('站源表单'), findsNothing);
    await tester.tap(find.text('关闭'));
    await tester.pumpAndSettle();
    expect(find.text('站源表单'), findsOneWidget);
    expect(find.text('站源验证'), findsNothing);

    await tester.enterText(find.byType(TextField).first, 'draft-token');
    await tester.pump();
    site.handleEvent(<String, Object?>{
      'type': 'shown',
      'id': 'guard-2',
      'provider': 'quark',
      'siteName': '测试站源',
      'mode': 'login',
      'qrData': _qr,
    });
    await tester.pumpAndSettle();
    expect(find.text('站源验证'), findsOneWidget);
    site.handleEvent(<String, Object?>{'type': 'closed', 'id': 'guard-2'});
    await tester.pumpAndSettle();
    expect(find.text('站源表单'), findsOneWidget);
    expect(find.text('draft-token'), findsOneWidget);

    spider.handleEvent(_event('dismissed', 'dialog-1', _snapshot()));
    await tester.pumpAndSettle();
    expect(find.text('首页'), findsOneWidget);
  });

  testWidgets('Spider 面板在低高度窗口可滚动且不溢出', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(823, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final SpiderInteractionController controller = SpiderInteractionController(
      dismiss: (id) async => true,
    );
    controller.handleEvent(
      _event(
        'shown',
        'dialog-1',
        _snapshot(
          qrcode: _qr,
          inputs: <Map<String, Object?>>[
            _input(
              name: 'username',
              type: 'text',
              label: '用户名',
              value: 'alice',
            ),
            _input(name: 'note', type: 'textarea', label: '备注', value: 'note'),
          ],
        ),
      ),
    );
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('标题'), findsNothing);
    expect(find.text('站源登录'), findsOneWidget);
  });

  testWidgets('busy 快照禁用按钮并保留已排队内容', (WidgetTester tester) async {
    final SpiderInteractionController controller =
        SpiderInteractionController();
    controller.handleEvent(
      _event(
        'shown',
        'dialog-1',
        _snapshot(
          busy: true,
          activeButton: 'ok',
          inputs: <Map<String, Object?>>[],
        ),
      ),
    );
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();
    final Finder ok = find.byKey(const ValueKey<String>('spider-button-ok'));
    expect(ok, findsOneWidget);
    expect(tester.widget<ExpressiveButton>(ok).onPressed, isNull);
    expect(find.text('处理中'), findsOneWidget);
  });
}
