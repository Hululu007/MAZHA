import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/theme/app_theme.dart';
import 'package:m3_catvod/theme/appearance_scheme.dart';
import 'package:m3_catvod/theme/theme_style.dart';
import 'package:m3_catvod/ui/brand/mazha_brand_mark.dart';
import 'package:m3_catvod/ui/expressive/expressive_motion.dart';
import 'package:m3_catvod/ui/theme/color_style_variants.dart';
import 'package:m3_catvod/ui/widgets/choice_menu.dart';
import 'package:m3_catvod/ui/widgets/liquid_card_flow.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// MAZHA R1.3 交互与视觉整改：吸附式菜单锚点、ImageToolbox 简单变体条、
/// 品牌色标几何。真机双屏证据另行归档于 docs/evidence/r1_3/。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('吸附式菜单从 ChoiceMenuValueAnchor（值控件）展开，而不是整行', (
    WidgetTester tester,
  ) async {
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              height: 56,
              child: Builder(
                builder: (BuildContext anchorContext) {
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () async {
                      picked = await showChoiceMenu<String>(
                        context: anchorContext,
                        anchorContext: anchorContext,
                        title: '选择',
                        selected: 'a',
                        options: const <ChoiceMenuOption<String>>[
                          ChoiceMenuOption<String>(value: 'a', label: '选项 A'),
                          ChoiceMenuOption<String>(value: 'b', label: '选项 B'),
                        ],
                      );
                    },
                    child: const Row(
                      children: <Widget>[
                        Expanded(child: Text('整行很长很长的标签')),
                        ChoiceMenuValueAnchor(
                          key: ValueKey<String>('value-anchor'),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              SizedBox(width: 56, child: Text('默认')),
                              SizedBox(width: 4),
                              SizedBox(width: 18),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );

    final Rect anchorRect = tester.getRect(
      find.byKey(const ValueKey<String>('value-anchor')),
    );
    expect(anchorRect.width, lessThan(120));

    await tester.tap(find.text('整行很长很长的标签'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    // 菜单以值控件的右缘对齐展开。
    final Rect rowRect = tester.getRect(
      find.ancestor(of: find.text('选项 A'), matching: find.byType(MotionPressable)),
    );
    expect(rowRect.right, lessThanOrEqualTo(anchorRect.right + 1.0));
    expect(rowRect.left, greaterThan(anchorRect.right - 290.0));

    // 选中后菜单收回，showChoiceMenu 才返回结果。
    await tester.tap(find.text('选项 B'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('选项 B'), findsNothing);
    expect(picked, 'b');
  });

  testWidgets('简单变体选择条：9 个 60dp 三色拼块，点按即切换配色方案', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);
    await container.read(appearanceProvider.notifier).load();
    final AppearanceSettings settings = container.read(appearanceProvider);
    final ThemeData theme = buildAppTheme(
      colorScheme: resolveAppearanceScheme(
        settings,
        brightness: Brightness.light,
      ),
      brightness: Brightness.light,
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: ColorStyleVariants(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('简单变体'), findsOneWidget);
    expect(find.byType(ColorStylePreview), findsNWidgets(9));
    expect(
      tester.getSize(find.byType(ColorStylePreview).first),
      const Size(60, 60),
    );

    final Finder expressive = find.byKey(
      const ValueKey<String>('color-style-variant-expressive'),
    );
    await tester.ensureVisible(expressive);
    await tester.tap(expressive);
    await tester.pump();
    expect(
      container.read(appearanceProvider).colorStyle,
      ColorStyle.expressive,
    );
  });

  test('品牌色标几何：M 与星形同源偏移/比例', () {
    final Path m = MazhaBrandMark.strokePath(center: Offset.zero, unit: 100);
    final Rect mRect = m.getBounds();
    expect(mRect.center.dx, closeTo(0, 0.01));
    expect(mRect.center.dy, closeTo(0, 0.01));
    expect(mRect.width, closeTo(60, 0.01));
    expect(mRect.height, closeTo(48, 0.01));

    final Path star = MazhaBrandMark.sparklePath(
      center: Offset.zero,
      unit: 100,
    );
    final Rect starRect = star.getBounds();
    expect(starRect.center.dx, closeTo(MazhaBrandMark.sparkleOffset.dx * 100, 0.5));
    expect(starRect.center.dy, closeTo(MazhaBrandMark.sparkleOffset.dy * 100, 0.5));
  });

  testWidgets('LiquidCardFlow：注入倾斜超过死区改变渲染，死区内噪声不驱动流向', (
    WidgetTester tester,
  ) async {
    Future<Uint8List> renderOnce({({double dx, double dy})? event}) async {
      final StreamController<({double dx, double dy})> controller =
          StreamController<({double dx, double dy})>.broadcast(sync: true);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            backgroundColor: const Color(0xFF000000),
            body: Center(
              child: RepaintBoundary(
                key: const ValueKey<String>('liquid-shot'),
                child: SizedBox(
                  width: 220,
                  height: 140,
                  child: LiquidCardFlow(
                    colors: const <Color>[Color(0xFF3D6BFF), Color(0xFF00A98F)],
                    base: const Color(0xFF10141C),
                    sheen: const Color(0xFFFFFFFF),
                    dark: true,
                    tiltSource: () => controller.stream,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      if (event != null) controller.add(event);
      for (int i = 0; i < 120; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final RenderRepaintBoundary boundary = tester.renderObject(
        find.byKey(const ValueKey<String>('liquid-shot')),
      );
      late Uint8List bytes;
      await tester.runAsync(() async {
        final ui.Image image = await boundary.toImage(pixelRatio: 1);
        final ByteData? data = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        bytes = data!.buffer.asUint8List();
        image.dispose();
      });
      await tester.pumpWidget(const SizedBox.shrink());
      await controller.close();
      return bytes;
    }

    int differingPixels(Uint8List a, Uint8List b) {
      final int n = a.length < b.length ? a.length : b.length;
      int count = 0;
      for (int i = 0; i + 3 < n; i += 4) {
        if (a[i] != b[i] ||
            a[i + 1] != b[i + 1] ||
            a[i + 2] != b[i + 2] ||
            a[i + 3] != b[i + 3]) {
          count++;
        }
      }
      return count;
    }

    final Uint8List baseline = await renderOnce();
    final Uint8List deadzone = await renderOnce(event: (dx: 0.02, dy: 0.02));
    final Uint8List tilted = await renderOnce(event: (dx: 1.0, dy: 0.0));

    // 死区以内（0.02 < 0.035）的噪声与静止基线逐像素一致。
    expect(differingPixels(baseline, deadzone), 0);
    // 有效倾斜改变基渐变/流向：大范围像素发生变化。
    expect(differingPixels(baseline, tilted), greaterThan(500));
  });

  testWidgets('ColorStylePreview：三色拼块逐色实际渲染（防零尺寸回归）', (
    WidgetTester tester,
  ) async {
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFFF8130D),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: const Color(0xFFFFFFFF),
          body: Center(
            child: RepaintBoundary(
              key: const ValueKey<String>('variant-shot'),
              child: ColorStylePreview(
                style: ColorStyle.tonalSpot,
                scheme: scheme,
                selected: false,
                onTap: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final RenderRepaintBoundary boundary = tester.renderObject(
      find.byKey(const ValueKey<String>('variant-shot')),
    );
    late Uint8List raw;
    await tester.runAsync(() async {
      final ui.Image image = await boundary.toImage(pixelRatio: 2);
      final ByteData? data = await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      raw = data!.buffer.asUint8List();
      image.dispose();
    });

    int near(Color target, {int tolerance = 6}) {
      final int tr = (target.r * 255).round();
      final int tg = (target.g * 255).round();
      final int tb = (target.b * 255).round();
      int count = 0;
      for (int i = 0; i + 3 < raw.length; i += 4) {
        if ((raw[i] - tr).abs() <= tolerance &&
            (raw[i + 1] - tg).abs() <= tolerance &&
            (raw[i + 2] - tb).abs() <= tolerance) {
          count++;
        }
      }
      return count;
    }

    expect(near(scheme.primary), greaterThan(100));
    expect(near(scheme.tertiary), greaterThan(100));
    expect(near(scheme.secondary), greaterThan(100));
  });
}
