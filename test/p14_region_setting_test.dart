import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/l10n/ui_localizations.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/ui/mine/mine_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('我的页可覆盖地区并恢复跟随语言', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(500, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);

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
          theme: ThemeData(
            useMaterial3: true,
            colorSchemeSeed: const Color(0xFF006A6A),
          ),
          home: const Scaffold(body: MineView()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(container.read(appearanceProvider).region, 'CN');
    expect(find.text('地区'), findsOneWidget);
    expect(find.text('跟随语言'), findsOneWidget);

    await tester.tap(find.text('地区'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('美国 (US)'), findsOneWidget);

    await tester.tap(find.text('美国 (US)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(container.read(appearanceProvider).region, 'US');
    expect(find.text('美国 (US)'), findsOneWidget);

    await tester.tap(find.text('地区'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('跟随语言 (CN)'), findsOneWidget);

    await tester.tap(find.text('跟随语言 (CN)'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(container.read(appearanceProvider).regionCode, isNull);
    expect(container.read(appearanceProvider).region, 'CN');
    expect(find.text('跟随语言'), findsOneWidget);
  });
}
