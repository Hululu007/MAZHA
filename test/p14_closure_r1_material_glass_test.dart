import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/theme/color_scheme.dart';
import 'package:m3_catvod/theme/theme_style.dart';
import 'package:m3_catvod/ui/liquid_glass.dart';
import 'package:m3_catvod/ui/material_glass.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_hud_surface.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_hud_tokens.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:material_ui/material_ui.dart';

ColorScheme _scheme() {
  return resolveColorScheme(
    brightness: Brightness.dark,
    seed: const Color(kDefaultPrimaryColor),
    style: ColorStyle.vivid,
    pureBlack: true,
  );
}

double _contrast(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  final double lighter = la > lb ? la : lb;
  final double darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

Widget _host({
  required Widget child,
  required bool glass,
  ColorScheme? scheme,
}) {
  return MaterialApp(
    theme: ThemeData(useMaterial3: true, colorScheme: scheme ?? _scheme()),
    home: LiquidGlassScope(
      enabled: glass,
      quality: LiquidGlassQuality.standard,
      child: Material(
        color: Colors.transparent,
        child: Center(child: child),
      ),
    ),
  );
}

void main() {
  group('P14-CLOSURE-R1 C 生产 MaterialGlass', () {
    testWidgets('关闭全局玻璃时回退不透明 SurfaceLevel.block，不产生 LiquidGlass', (
      WidgetTester tester,
    ) async {
      final ColorScheme scheme = _scheme();
      await tester.pumpWidget(
        _host(
          glass: false,
          scheme: scheme,
          child: const MaterialGlass(child: Text('player-hud')),
        ),
      );
      expect(find.byType(LiquidGlass), findsNothing);
      final Material fallback = tester.widget<Material>(
        find
            .ancestor(
              of: find.text('player-hud'),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(fallback.color, SurfaceLevel.block.colorOf(scheme));
    });

    testWidgets('forceFallback 即使开启 scope 也不保留半透明', (
      WidgetTester tester,
    ) async {
      final ColorScheme scheme = _scheme();
      await tester.pumpWidget(
        _host(
          glass: true,
          scheme: scheme,
          child: const MaterialGlass(
            forceFallback: true,
            child: Text('player-hud'),
          ),
        ),
      );
      expect(find.byType(LiquidGlass), findsNothing);
      final Material fallback = tester.widget<Material>(
        find
            .ancestor(
              of: find.text('player-hud'),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(fallback.color, SurfaceLevel.block.colorOf(scheme));
    });

    testWidgets('开启时使用既有 tinted 82% 单材质并透传形状/按压状态', (
      WidgetTester tester,
    ) async {
      final ColorScheme scheme = _scheme();
      final BorderRadius shape = BorderRadius.circular(24);
      await tester.pumpWidget(
        _host(
          glass: true,
          scheme: scheme,
          child: MaterialGlass(
            borderRadius: shape,
            pressed: true,
            child: const Text('player-hud'),
          ),
        ),
      );
      final LiquidGlass glass = tester.widget<LiquidGlass>(
        find.byType(LiquidGlass),
      );
      final LiquidGlassStyle expected = LiquidGlassStyle.tinted(
        scheme,
        scheme.surfaceContainerHigh,
      );
      expect(glass.style.tint, expected.tint);
      expect(glass.style.tint.a, closeTo(0.82, 0.0001));
      expect(glass.borderRadius, shape);
      expect(glass.pressed, isTrue);
    });

    testWidgets('PlayerHudSurface 正常玻璃走 MaterialGlass，关闭仍走 M3 实色', (
      WidgetTester tester,
    ) async {
      final ColorScheme scheme = _scheme();
      await tester.pumpWidget(
        _host(
          glass: true,
          scheme: scheme,
          child: const PlayerHudSurface(
            borderRadius: BorderRadius.all(Radius.circular(24)),
            child: SizedBox(width: 96, height: 48),
          ),
        ),
      );
      expect(find.byType(MaterialGlass), findsOneWidget);
      expect(find.byType(LiquidGlass), findsOneWidget);

      await tester.pumpWidget(
        _host(
          glass: false,
          scheme: scheme,
          child: const PlayerHudSurface(
            borderRadius: BorderRadius.all(Radius.circular(24)),
            child: SizedBox(width: 96, height: 48),
          ),
        ),
      );
      expect(find.byType(LiquidGlass), findsNothing);
      final Iterable<DecoratedBox> boxes = tester
          .widgetList<DecoratedBox>(find.byType(DecoratedBox))
          .where((DecoratedBox box) {
            final Decoration decoration = box.decoration;
            return decoration is ShapeDecoration &&
                decoration.color == PlayerHudTokens.containerFill(scheme);
          });
      expect(boxes, isNotEmpty);
    });

    test('tinted 82% 表面在亮场背景上仍满足主文字 4.5:1 可读对比', () {
      final ColorScheme scheme = _scheme();
      final Color tinted = LiquidGlassStyle.tinted(
        scheme,
        scheme.surfaceContainerHigh,
      ).tint;
      for (final Color backdrop in <Color>[Colors.white, Colors.black]) {
        final Color surface = Color.alphaBlend(tinted, backdrop);
        final double ratio = _contrast(scheme.onSurface, surface);
        expect(
          ratio,
          greaterThanOrEqualTo(4.5),
          reason: 'backdrop $backdrop 上主文字对比 $ratio',
        );
      }
    });
  });
}
