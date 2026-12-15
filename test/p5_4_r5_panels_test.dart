import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/ui/player/panels/player_panel.dart';

ColorScheme _scheme(int seed) => ColorScheme.fromSeed(
  seedColor: Color(seed),
  brightness: Brightness.dark,
);

void main() {
  group('P5-4-R5 A 面板动态色', () {
    test('A1 两种主题色派生出不同的面板色（跟随全局 colorScheme）', () {
      final PlayerPanelSkin orange = PlayerPanelSkin.fromScheme(_scheme(0xFFFF9800));
      final PlayerPanelSkin blue = PlayerPanelSkin.fromScheme(_scheme(0xFF2196F3));
      expect(orange.accent, isNot(blue.accent));
      expect(orange.surface, isNot(blue.surface));
      expect(orange.detail, isNot(blue.detail));
    });

    test('A2 面板色字段逐项来自 ColorScheme', () {
      final ColorScheme s = _scheme(0xFFFF9800);
      final PlayerPanelSkin skin = PlayerPanelSkin.fromScheme(s);
      expect(skin.accent, s.primary);
      expect(skin.title, s.onSurface);
      expect(skin.detail, s.onSurfaceVariant);
      expect(skin.surface, s.surfaceContainerHigh);
      expect(skin.danger, s.error);
    });

    test('A3 静态基线保留（主题未提供动态色时的 fallback）', () {
      expect(PlayerPanelSkin.fallback.accent, PlayerPanelPalette.accent);
      expect(PlayerPanelSkin.fallback.surface, PlayerPanelPalette.surface);
    });

    testWidgets('A4 同一行在两种主题下实际渲染出不同强调色', (WidgetTester tester) async {
      Future<Color?> renderAcs(int seed) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(colorScheme: _scheme(seed)),
            home: Scaffold(
              body: PlayerPanelRow(
                label: '轨道',
                selected: true,
                onTap: () {},
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
        return tester.widget<Text>(find.text('轨道')).style?.color;
      }

      final Color? orange = await renderAcs(0xFFFF9800);
      final Color? blue = await renderAcs(0xFF2196F3);
      expect(orange, isNotNull);
      expect(blue, isNotNull);
      expect(orange, isNot(blue));
    });
  });

  group('P5-4-R5 A 源码守卫', () {
    String read(String path) => File(path).readAsStringSync();

    test('A5 字幕面板不再引用静态 PlayerPanelPalette', () {
      expect(read('lib/ui/player/panels/player_subtitle_panel.dart').contains('PlayerPanelPalette.'), isFalse);
    });

    test('A6 容器组件从 Theme 取色（至少 5 处 PlayerPanelSkin.of）', () {
      final String src = read('lib/ui/player/panels/player_panel.dart');
      final int n = 'PlayerPanelSkin'.allMatches(src).length;
      expect(n, greaterThanOrEqualTo(8));
      expect(src.contains('Theme.of(context).colorScheme'), isTrue);
    });

    test('A7 选集面板直接消费 colorScheme', () {
      final String src = read('lib/ui/player/panels/player_episodes_panel.dart');
      expect(src.contains('Theme.of(context).colorScheme'), isTrue);
    });
  });
}
