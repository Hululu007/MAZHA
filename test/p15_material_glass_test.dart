import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/ui/liquid_glass.dart';
import 'package:m3_catvod/ui/material_glass_components.dart';
import 'package:m3_catvod/ui/material_glass_motion.dart';
import 'package:material_ui/material_ui.dart';

Widget _host({
  required Widget child,
  bool glass = false,
  bool disableAnimations = false,
  TextScaler textScaler = TextScaler.noScaling,
}) {
  return MaterialApp(
    theme: ThemeData(useMaterial3: true),
    builder: (BuildContext context, Widget? app) {
      final MediaQueryData data = MediaQuery.of(context);
      return MediaQuery(
        data: data.copyWith(
          disableAnimations: disableAnimations,
          textScaler: textScaler,
        ),
        child: app ?? const SizedBox.shrink(),
      );
    },
    home: LiquidGlassScope(
      enabled: glass,
      quality: LiquidGlassQuality.standard,
      child: Scaffold(body: Center(child: child)),
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Material Glass motion', () {
    test('PressShape corner stops and scale math', () {
      expect(MaterialGlassMotion.pressCorner(24), 8);
      expect(MaterialGlassMotion.pressCorner(32), 8);
      expect(MaterialGlassMotion.pressCorner(40), 12);
      expect(MaterialGlassMotion.pressCorner(48), closeTo(14, 0.001));
      expect(MaterialGlassMotion.pressCorner(56), 16);
      expect(MaterialGlassMotion.pressCorner(64), 16);
      expect(MaterialGlassMotion.pressCorner(96), 20);
      expect(MaterialGlassMotion.pressCorner(136), 24);
      expect(MaterialGlassMotion.pressCorner(180), 24);
      expect(MaterialGlassMotion.pressScale(0), 1);
      expect(MaterialGlassMotion.pressScale(-0.4), 1);
      expect(MaterialGlassMotion.pressScale(1), closeTo(1.12, 0.0001));
      expect(MaterialGlassMotion.pressScale(1.2), closeTo(1.144, 0.0001));
      expect(MaterialGlassMotion.growth(56), closeTo(6.72, 0.0001));
      expect(MaterialGlassMotion.travelBell(0), 0);
      expect(MaterialGlassMotion.travelBell(0.5), 1);
      expect(MaterialGlassMotion.travelBell(1), 0);
    });
  });

  group('Material Glass components', () {
    testWidgets('IconButton has semantics, hit target and selected fill', (
      WidgetTester tester,
    ) async {
      int taps = 0;
      final SemanticsHandle semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          disableAnimations: true,
          child: MaterialGlassIconButton(
            icon: Icons.play_arrow_rounded,
            semanticLabel: '播放',
            selected: true,
            size: MaterialGlassButtonSize.small,
            onTap: () => taps++,
          ),
        ),
      );
      expect(find.bySemanticsLabel('播放'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('播放')),
        isSemantics(
          label: '播放',
          isButton: true,
          hasTapAction: true,
          isEnabled: true,
        ),
      );
      expect(tester.getSize(find.byType(MaterialGlassIconButton)).height, 48);
      await tester.tap(find.byType(MaterialGlassIconButton));
      await tester.pump();
      expect(taps, 1);
      expect(find.byType(LiquidGlass), findsNothing);
      semantics.dispose();
    });

    testWidgets('Press surface animates scale and keeps hit box stable', (
      WidgetTester tester,
    ) async {
      int taps = 0;
      await tester.pumpWidget(
        _host(
          child: MaterialGlassPress(
            onTap: () => taps++,
            builder: (BuildContext context, double press, bool focused) {
              return Transform.scale(
                key: const ValueKey<String>('press-scale'),
                scale: MaterialGlassMotion.pressScale(press),
                child: const SizedBox(width: 56, height: 56),
              );
            },
          ),
        ),
      );
      final Size before = tester.getSize(
        find.byKey(const ValueKey<String>('press-scale')),
      );
      final TestGesture gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey<String>('press-scale'))),
      );
      await tester.pump(const Duration(milliseconds: 150));
      for (int i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 60));
      }
      final Transform transform = tester.widget<Transform>(
        find.byKey(const ValueKey<String>('press-scale')),
      );
      expect(transform.transform.entry(0, 0), greaterThan(1.02));
      expect(taps, 0);
      await gesture.cancel();
      await tester.pump(const Duration(milliseconds: 500));
      expect(taps, 0);
      expect(
        tester.getSize(find.byKey(const ValueKey<String>('press-scale'))),
        before,
      );
    });

    testWidgets('Quick release still reaches the press release threshold', (
      WidgetTester tester,
    ) async {
      int taps = 0;
      await tester.pumpWidget(
        _host(
          child: MaterialGlassPress(
            onTap: () => taps++,
            builder: (BuildContext context, double press, bool focused) {
              return Transform.scale(
                key: const ValueKey<String>('quick-press-scale'),
                scale: MaterialGlassMotion.pressScale(press),
                child: const SizedBox(width: 56, height: 56),
              );
            },
          ),
        ),
      );
      final TestGesture gesture = await tester.startGesture(
        tester.getCenter(
          find.byKey(const ValueKey<String>('quick-press-scale')),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 120));
      final Transform transform = tester.widget<Transform>(
        find.byKey(const ValueKey<String>('quick-press-scale')),
      );
      expect(transform.transform.entry(0, 0), greaterThan(1.02));
      expect(taps, 1);
      await tester.pump(const Duration(seconds: 2));
      final Transform settled = tester.widget<Transform>(
        find.byKey(const ValueKey<String>('quick-press-scale')),
      );
      expect(settled.transform.entry(0, 0), closeTo(1, 0.01));
    });

    testWidgets('Reduced motion snap and tap still works', (
      WidgetTester tester,
    ) async {
      int taps = 0;
      await tester.pumpWidget(
        _host(
          disableAnimations: true,
          child: MaterialGlassPress(
            onTap: () => taps++,
            builder: (BuildContext context, double press, bool focused) {
              return Transform.scale(
                key: const ValueKey<String>('reduced-scale'),
                scale: MaterialGlassMotion.pressScale(press),
                child: const SizedBox(width: 48, height: 48),
              );
            },
          ),
        ),
      );
      final TestGesture gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey<String>('reduced-scale'))),
      );
      await tester.pump(const Duration(milliseconds: 150));
      final Transform held = tester.widget<Transform>(
        find.byKey(const ValueKey<String>('reduced-scale')),
      );
      expect(held.transform.entry(0, 0), closeTo(1.12, 0.0001));
      await gesture.up();
      await tester.pump();
      expect(taps, 1);
    });

    testWidgets('Toolbar and button group expose selection callbacks', (
      WidgetTester tester,
    ) async {
      final List<String> calls = <String>[];
      await tester.pumpWidget(
        _host(
          disableAnimations: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              MaterialGlassFloatingToolbar(
                items: <MaterialGlassToolbarItem>[
                  MaterialGlassToolbarItem(
                    id: 'subtitle',
                    icon: Icons.subtitles_rounded,
                    label: '字幕',
                    selected: true,
                    onTap: () => calls.add('subtitle'),
                  ),
                  MaterialGlassToolbarItem(
                    id: 'audio',
                    icon: Icons.graphic_eq_rounded,
                    label: '音轨',
                    onTap: () => calls.add('audio'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              MaterialGlassButtonGroup(
                selectedId: 'a',
                onSelected: calls.add,
                items: <MaterialGlassButtonGroupItem>[
                  MaterialGlassButtonGroupItem(
                    id: 'a',
                    icon: Icons.grid_view_rounded,
                    label: '网格',
                    onTap: () => calls.add('a-tap'),
                  ),
                  MaterialGlassButtonGroupItem(
                    id: 'b',
                    icon: Icons.view_list_rounded,
                    label: '列表',
                    onTap: () => calls.add('b-tap'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey<String>('mg-toolbar-audio')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey<String>('mg-group-b')));
      await tester.pump();
      expect(calls, contains('audio'));
      expect(calls, contains('b-tap'));
      expect(calls, contains('b'));
    });

    testWidgets('FAB menu expands, selects item and closes', (
      WidgetTester tester,
    ) async {
      bool expanded = false;
      String? selected;
      int action = 0;
      await tester.pumpWidget(
        _host(
          glass: false,
          child: StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) {
              return MaterialGlassFabMenu(
                expanded: expanded,
                onExpandedChanged: (bool value) {
                  setState(() => expanded = value);
                },
                onSelected: (String id) => selected = id,
                items: <MaterialGlassFabMenuItem>[
                  MaterialGlassFabMenuItem(
                    id: 'share',
                    icon: Icons.share_rounded,
                    label: '分享',
                    onTap: () => action++,
                  ),
                  MaterialGlassFabMenuItem(
                    id: 'download',
                    icon: Icons.download_rounded,
                    label: '下载',
                    onTap: () => action++,
                  ),
                ],
              );
            },
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey<String>('mg-fab')));
      await _settle(tester);
      expect(expanded, isTrue);
      await tester.tap(find.byKey(const ValueKey<String>('mg-fab-item-share')));
      await _settle(tester);
      expect(selected, 'share');
      expect(action, 1);
      expect(expanded, isFalse);
    });

    testWidgets('Split button keeps primary and menu actions independent', (
      WidgetTester tester,
    ) async {
      int primary = 0;
      int menu = 0;
      await tester.pumpWidget(
        _host(
          disableAnimations: true,
          child: MaterialGlassSplitButton(
            label: '立即播放',
            icon: Icons.play_arrow_rounded,
            onPressed: () => primary++,
            onMenuPressed: () => menu++,
            forceFallback: true,
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey<String>('mg-split-main')));
      await tester.pump();
      expect(primary, 1);
      expect(menu, 0);
      await tester.tap(find.byKey(const ValueKey<String>('mg-split-menu')));
      await tester.pump();
      expect(primary, 1);
      expect(menu, 1);
      expect(find.bySemanticsLabel('立即播放'), findsOneWidget);
      expect(find.bySemanticsLabel('更多选项'), findsOneWidget);
    });

    testWidgets('Radial menu returns the nearest enabled item', (
      WidgetTester tester,
    ) async {
      String? result;
      await tester.pumpWidget(
        _host(
          disableAnimations: true,
          child: Builder(
            builder: (BuildContext context) {
              return TextButton(
                onPressed: () {
                  unawaited(
                    showMaterialGlassRadialMenu(
                      context: context,
                      anchor: const Offset(400, 300),
                      radius: 80,
                      itemExtent: 56,
                      items: const <MaterialGlassRadialMenuItem>[
                        MaterialGlassRadialMenuItem(
                          id: 'left',
                          icon: Icons.arrow_back_rounded,
                          label: '左侧',
                        ),
                        MaterialGlassRadialMenuItem(
                          id: 'up',
                          icon: Icons.arrow_upward_rounded,
                          label: '上方',
                        ),
                        MaterialGlassRadialMenuItem(
                          id: 'right',
                          icon: Icons.arrow_forward_rounded,
                          label: '右侧',
                        ),
                        MaterialGlassRadialMenuItem(
                          id: 'down',
                          icon: Icons.arrow_downward_rounded,
                          label: '下方',
                        ),
                      ],
                    ).then((String? value) => result = value),
                  );
                },
                child: const Text('打开径向菜单'),
              );
            },
          ),
        ),
      );
      await tester.tap(find.text('打开径向菜单'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final TestGesture gesture = await tester.startGesture(
        const Offset(400, 220),
      );
      await tester.pump();
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(result, 'up');
    });

    testWidgets('Radial menu cancels a pointer outside the ring', (
      WidgetTester tester,
    ) async {
      String? result = 'not-yet-closed';
      await tester.pumpWidget(
        _host(
          disableAnimations: true,
          child: Builder(
            builder: (BuildContext context) {
              return TextButton(
                onPressed: () {
                  unawaited(
                    showMaterialGlassRadialMenu(
                      context: context,
                      anchor: const Offset(400, 300),
                      radius: 80,
                      itemExtent: 56,
                      items: const <MaterialGlassRadialMenuItem>[
                        MaterialGlassRadialMenuItem(
                          id: 'up',
                          icon: Icons.arrow_upward_rounded,
                          label: '上方',
                        ),
                        MaterialGlassRadialMenuItem(
                          id: 'right',
                          icon: Icons.arrow_forward_rounded,
                          label: '右侧',
                        ),
                      ],
                    ).then((String? value) => result = value),
                  );
                },
                child: const Text('打开径向菜单'),
              );
            },
          ),
        ),
      );
      await tester.tap(find.text('打开径向菜单'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final TestGesture gesture = await tester.startGesture(const Offset(8, 8));
      await tester.pump();
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(result, isNull);
    });

    testWidgets(
      'Glass icon button uses tinted LiquidGlass and keeps tap semantics',
      (WidgetTester tester) async {
        int taps = 0;
        final SemanticsHandle semantics = tester.ensureSemantics();
        await tester.pumpWidget(
          _host(
            glass: true,
            disableAnimations: true,
            child: MaterialGlassIconButton(
              icon: Icons.more_horiz_rounded,
              semanticLabel: '更多操作',
              onTap: () => taps++,
            ),
          ),
        );
        expect(find.byType(LiquidGlass), findsOneWidget);
        final LiquidGlass glass = tester.widget<LiquidGlass>(
          find.byType(LiquidGlass),
        );
        final ColorScheme scheme = Theme.of(
          tester.element(find.byType(MaterialGlassIconButton)),
        ).colorScheme;
        expect(glass.style.tint.a, closeTo(0.82, 0.0001));
        expect(
          glass.style.tint,
          LiquidGlassStyle.tinted(scheme, scheme.surfaceContainerHigh).tint,
        );
        expect(
          tester.getSemantics(find.bySemanticsLabel('更多操作')),
          isSemantics(
            label: '更多操作',
            isButton: true,
            hasTapAction: true,
            isEnabled: true,
          ),
        );
        await tester.tap(find.bySemanticsLabel('更多操作'));
        await tester.pump();
        expect(taps, 1);
        semantics.dispose();
      },
    );

    testWidgets('Glass controls fit at 200% text scale', (
      WidgetTester tester,
    ) async {
      int primary = 0;
      int item = 0;
      await tester.pumpWidget(
        _host(
          disableAnimations: true,
          textScaler: const TextScaler.linear(2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              MaterialGlassSplitButton(
                label: '立即播放这部影片',
                icon: Icons.play_arrow_rounded,
                onPressed: () => primary++,
              ),
              const SizedBox(height: 12),
              MaterialGlassFabMenu(
                expanded: true,
                onExpandedChanged: (_) {},
                items: <MaterialGlassFabMenuItem>[
                  MaterialGlassFabMenuItem(
                    id: 'share',
                    icon: Icons.share_rounded,
                    label: '分享这部影片',
                    onTap: () => item++,
                  ),
                ],
              ),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey<String>('mg-split-main')));
      await tester.tap(find.byKey(const ValueKey<String>('mg-fab-item-share')));
      await tester.pump();
      expect(primary, 1);
      expect(item, 1);
    });

    testWidgets(
      'Media controls tuck sides while paused and expand while playing',
      (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        bool playing = false;
        int replay = 0;
        int forward = 0;
        await tester.pumpWidget(
          _host(
            disableAnimations: true,
            child: StatefulBuilder(
              builder: (BuildContext context, StateSetter setState) {
                return MaterialGlassMediaControls(
                  playing: playing,
                  onPlayingChanged: (bool value) {
                    setState(() => playing = value);
                  },
                  onReplay: () => replay++,
                  onForward: () => forward++,
                );
              },
            ),
          ),
        );
        expect(
          tester.getSize(find.byType(MaterialGlassMediaControls)).width,
          MaterialGlassMediaControls.playWidth,
        );
        expect(find.bySemanticsLabel('前进 10 秒'), findsNothing);
        expect(
          tester.getSize(find.bySemanticsLabel('播放')).height,
          MaterialGlassMediaControls.height,
        );
        await tester.tap(find.bySemanticsLabel('播放'));
        await tester.pumpAndSettle();
        expect(playing, isTrue);
        expect(
          tester.getSize(find.byType(MaterialGlassMediaControls)).width,
          272,
        );
        expect(find.bySemanticsLabel('暂停'), findsOneWidget);
        await tester.tap(find.bySemanticsLabel('前进 10 秒'));
        await tester.tap(find.bySemanticsLabel('后退 10 秒'));
        await tester.tap(find.bySemanticsLabel('暂停'));
        await tester.pumpAndSettle();
        expect(forward, 1);
        expect(replay, 1);
        expect(playing, isFalse);
        semantics.dispose();
      },
    );
  });
}
