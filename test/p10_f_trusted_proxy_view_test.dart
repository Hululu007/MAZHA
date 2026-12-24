import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/l10n/ui_localizations.dart';
import 'package:m3_catvod/tvbox/trusted_proxy_policy.dart';
import 'package:m3_catvod/ui/settings/trusted_proxy_view.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TrustedProxyRuntime.reset();
  });

  Future<void> pumpView(
    WidgetTester tester,
    TrustedProxyPolicyStore store,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          AppStrings.delegate,
          M3UiLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        home: TrustedProxyView(store: store),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> addRule(WidgetTester tester, String host, String cidrs) async {
    await tester.tap(find.text('添加规则'));
    await tester.pumpAndSettle();
    final Finder fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), host);
    await tester.enterText(fields.at(1), cidrs);
    await tester.tap(find.text('添加'));
    await tester.pumpAndSettle();
  }

  testWidgets('defaults off and saves an explicit narrow rule', (
    WidgetTester tester,
  ) async {
    final TrustedProxyPolicyStore store = TrustedProxyPolicyStore();
    await pumpView(tester, store);

    expect(find.text('默认关闭'), findsOneWidget);
    expect(find.text('尚未添加规则'), findsOneWidget);
    expect((await store.load()).enabled, isFalse);

    await addRule(
      tester,
      'Raw.GitHubUserContent.com',
      '198.18.0.6/24,198.18.0.7/32',
    );
    await tester.tap(find.text('启用可信代理'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存并应用'));
    await tester.pumpAndSettle();

    final TrustedProxyPolicy saved = await store.load();
    expect(saved.enabled, isTrue);
    expect(saved.proxyHost, '127.0.0.1');
    expect(saved.proxyPort, 7890);
    expect(saved.rules.single.host, 'raw.githubusercontent.com');
    expect(saved.rules.single.cidrs, <String>[
      '198.18.0.6/24',
      '198.18.0.7/32',
    ]);
    expect(saved.allowsHost('RAW.GITHUBUSERCONTENT.COM'), isTrue);
    expect(
      saved.allowsResolvedAddress(
        'raw.githubusercontent.com',
        InternetAddress('198.18.0.6'),
      ),
      isTrue,
    );
    expect(
      saved.allowsResolvedAddress(
        'raw.githubusercontent.com',
        InternetAddress('198.18.1.6'),
      ),
      isFalse,
    );
  });

  testWidgets('rejects broad fake-IP CIDR without persisting', (
    WidgetTester tester,
  ) async {
    final TrustedProxyPolicyStore store = TrustedProxyPolicyStore();
    await pumpView(tester, store);
    await addRule(tester, 'raw.githubusercontent.com', '198.18.0.0/15');
    await tester.tap(find.text('启用可信代理'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存并应用'));
    await tester.pumpAndSettle();

    expect(find.textContaining('前缀长度 ≥ 24'), findsOneWidget);
    expect((await store.load()).enabled, isFalse);

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(TrustedProxyPolicyStore.prefsKey), isNull);
  });

  testWidgets(
    'disable removes the persisted policy and restores strict default',
    (WidgetTester tester) async {
      final TrustedProxyPolicyStore store = TrustedProxyPolicyStore();
      await pumpView(tester, store);
      await addRule(tester, 'raw.githubusercontent.com', '198.18.0.6/24');
      await tester.tap(find.text('启用可信代理'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存并应用'));
      await tester.pumpAndSettle();
      expect((await store.load()).enabled, isTrue);

      await tester.tap(find.text('关闭并清除配置'));
      await tester.pumpAndSettle();
      expect((await store.load()).enabled, isFalse);
      expect(find.text('默认关闭'), findsWidgets);

      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(TrustedProxyPolicyStore.prefsKey), isNull);
    },
  );
}
