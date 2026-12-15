import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/ui/expressive/expressive_haptics.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/liquid_glass.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_hud_buttons.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_hud_surface.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_hud_tokens.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_level_slider.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_more_sheet.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_progress.dart';

/// P5-4-R6：播放器控件形态重构（M3 连续控制组 / 纯色粗型进度条与 Stops /
/// Inset icon Vertical Size L 亮度音量 / Connected button group /
/// Vertical menu with gap / 按压按轮廓裁剪）。
Widget _host(
  Widget child, {
  bool disableAnimations = false,
  bool glass = false,
  ThemeData? theme,
}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: theme ?? ThemeData(useMaterial3: true, brightness: Brightness.dark),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Material(
        color: Colors.transparent,
        child: LiquidGlassScope(
          enabled: glass,
          quality: LiquidGlassQuality.standard,
          child: Center(child: child),
        ),
      ),
    ),
  );
}

String _src(String path) => File(path).readAsStringSync();

PlayerProgressPainter _progressPainter(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((CustomPaint p) => p.painter)
    .whereType<PlayerProgressPainter>()
    .first;

List<BoxDecoration> _segDecorations(WidgetTester tester) => tester
    .widgetList<DecoratedBox>(
      find.descendant(
        of: find.byType(PlayerPlaybackGroup),
        matching: find.byType(DecoratedBox),
      ),
    )
    .map((DecoratedBox d) => d.decoration)
    .whereType<BoxDecoration>()
    .where((BoxDecoration d) => d.borderRadius != null)
    .toList();

void main() {
  setUp(() {
    ExpressiveHaptics.resetForTest();
  });

  group('A 中央连续三连胶囊控制组', () {
    test('A1 Token：外轮廓 pill 半径 = 高/2，内部连接边界小圆角', () {
      expect(PlayerHudTokens.groupHeight, 56);
      expect(PlayerHudTokens.groupRadius, PlayerHudTokens.groupHeight / 2);
      expect(PlayerHudTokens.groupInnerRadius, 8);
      expect(
        PlayerHudTokens.groupHeroFlexInt,
        greaterThan(PlayerHudTokens.groupSideFlexInt),
      );
    });

    testWidgets('A2 三段各点各的：-10 / 播放暂停 / +10', (WidgetTester tester) async {
      final List<String> events = <String>[];
      await tester.pumpWidget(
        _host(
          PlayerPlaybackGroup(
            playing: true,
            buffering: false,
            onPlayPause: () => events.add('pause'),
            onSeekBy: (int s) => events.add('seek $s'),
          ),
        ),
      );
      await tester.tap(find.byIcon(Icons.replay_10_rounded));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.pause_rounded));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.forward_10_rounded));
      await tester.pump();
      expect(events, <String>['seek -10', 'pause', 'seek 10']);
      expect(find.bySemanticsLabel('后退 10 秒'), findsOneWidget);
      expect(find.bySemanticsLabel('暂停'), findsOneWidget);
      expect(find.bySemanticsLabel('前进 10 秒'), findsOneWidget);
    });

    testWidgets('A3 玻璃关闭：左右深灰次级容器、中间主强调容器', (
      WidgetTester tester,
    ) async {
      final ColorScheme scheme = ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
      ).colorScheme;
      await tester.pumpWidget(
        _host(
          PlayerPlaybackGroup(
            playing: true,
            buffering: false,
            onPlayPause: () {},
            onSeekBy: (_) {},
          ),
        ),
      );
      expect(
        PlayerPlaybackGroup.heroFill(scheme, glass: false),
        scheme.primary,
      );
      expect(
        PlayerPlaybackGroup.heroForeground(scheme, glass: false),
        scheme.onPrimary,
      );
      expect(
        PlayerHudTokens.groupSideFill(scheme, glass: false),
        scheme.surfaceContainerHighest,
      );
      final List<BoxDecoration> decos = _segDecorations(tester);
      expect(decos, hasLength(3));
      expect(decos[0].color, scheme.surfaceContainerHighest);
      expect(decos[1].color, scheme.primary);
      expect(decos[2].color, scheme.surfaceContainerHighest);
    });

    testWidgets('A4 玻璃开启：中央段只用淡薄膜，不用实底盖住玻璃', (
      WidgetTester tester,
    ) async {
      final ColorScheme scheme = ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
      ).colorScheme;
      expect(PlayerPlaybackGroup.heroFilmAlpha, 0.12);
      expect(
        PlayerPlaybackGroup.heroFill(scheme, glass: true).a,
        closeTo(PlayerPlaybackGroup.heroFilmAlpha, 0.001),
      );
      expect(
        PlayerPlaybackGroup.heroForeground(scheme, glass: true),
        scheme.primary,
      );
      expect(
        PlayerHudTokens.groupSideFill(scheme, glass: true).a,
        0,
      );
    });

    testWidgets('A5 连续关系：左右段外侧 pill、内侧与中间段共用小圆角', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(
          PlayerPlaybackGroup(
            playing: true,
            buffering: false,
            onPlayPause: () {},
            onSeekBy: (_) {},
          ),
        ),
      );
      final List<BoxDecoration> decos = _segDecorations(tester);
      final Radius outer = Radius.circular(PlayerHudTokens.groupRadius);
      final Radius inner = Radius.circular(PlayerHudTokens.groupInnerRadius);
      expect(
        decos[0].borderRadius,
        BorderRadius.only(
          topLeft: outer,
          bottomLeft: outer,
          topRight: inner,
          bottomRight: inner,
        ),
      );
      expect(decos[1].borderRadius, BorderRadius.all(inner));
      expect(
        decos[2].borderRadius,
        BorderRadius.only(
          topRight: outer,
          bottomRight: outer,
          topLeft: inner,
          bottomLeft: inner,
        ),
      );
    });

    test('A6 源码守卫：共用一个表面、三块 flex 布局、不复用独立圆形按钮', () {
      final String src = _src(
        'lib/ui/player/stage_v2/ref_hud_buttons.dart',
      );
      expect(src.contains('class PlayerPlaybackGroup'), isTrue);
      expect(src.contains('groupHeroFlexInt'), isTrue);
      expect(src.contains('groupSideFlexInt'), isTrue);
      expect(src.contains('heroRadius'), isTrue);
      expect(src.contains('PlayerHudSurface('), isTrue);
      // 不再出现三个互不相关的圆形按钮
      expect(src.contains('CircleBorder'), isFalse);
      expect(src.contains('shape: BoxShape.circle'), isFalse);
    });
  });

  group('B 进度条：纯色粗型 Slider + Stops', () {
    test('B1 源码守卫：进度条不再有渐变', () {
      final String src = _src('lib/ui/player/stage_v2/ref_progress.dart');
      expect(src.contains('LinearGradient'), isFalse);
      expect(src.contains('SweepGradient'), isFalse);
      expect(src.contains('RadialGradient'), isFalse);
      expect(src.contains('accentEnd'), isFalse);
    });

    testWidgets('B2 已播放/未播放/缓冲都是单一纯色，且来自全局 ColorScheme', (
      WidgetTester tester,
    ) async {
      final ColorScheme scheme = ColorScheme.dark(
        primary: const Color(0xFF0A84FF),
        onPrimary: const Color(0xFFFFFFFF),
        onSurface: const Color(0xFF101010),
      );
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 320,
            child: RefProgressBar(
              position: const Duration(seconds: 30),
              duration: const Duration(seconds: 90),
              buffered: const Duration(seconds: 60),
              onSeek: (_) {},
            ),
          ),
          theme: ThemeData(useMaterial3: true, colorScheme: scheme),
        ),
      );
      final PlayerProgressPainter painter = _progressPainter(tester);
      expect(painter.accent, scheme.primary);
      expect(painter.accent, PlayerHudTokens.played(scheme));
      expect(painter.trackColor, PlayerHudTokens.track(scheme));
      expect(painter.bufferedColor, PlayerHudTokens.buffered(scheme));
    });

    testWidgets('B3 Stops 接口：真实传参被映射到正确比例', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 320,
            child: RefProgressBar(
              position: const Duration(seconds: 10),
              duration: const Duration(seconds: 100),
              stops: const <Duration>[
                Duration(seconds: 25),
                Duration(seconds: 60),
              ],
              onSeek: (_) {},
            ),
          ),
        ),
      );
      final PlayerProgressPainter painter = _progressPainter(tester);
      expect(painter.stops, <double>[0.25, 0.60]);
      expect(painter.stopColor, PlayerHudTokens.stopMark(
        ThemeData(useMaterial3: true, brightness: Brightness.dark).colorScheme,
      ));
    });

    testWidgets('B4 Stops 边界：0 与时长本身不画，越界不编造', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 320,
            child: RefProgressBar(
              position: const Duration(seconds: 10),
              duration: const Duration(seconds: 100),
              stops: const <Duration>[
                Duration.zero,
                Duration(seconds: 100),
                Duration(seconds: 200),
                Duration(seconds: 40),
              ],
              onSeek: (_) {},
            ),
          ),
        ),
      );
      expect(_progressPainter(tester).stops, <double>[0.40]);
    });

    testWidgets('B5 无真实数据时 Stops 为空（不编造刻度）', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 320,
            child: RefProgressBar(
              position: const Duration(seconds: 10),
              duration: const Duration(seconds: 100),
              onSeek: (_) {},
            ),
          ),
        ),
      );
      expect(_progressPainter(tester).stops, isEmpty);
    });

    testWidgets('B6 M3 Tick 粗型轨道与 48dp 热区', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 320,
            child: RefProgressBar(
              position: const Duration(seconds: 10),
              duration: const Duration(seconds: 100),
              onSeek: (_) {},
            ),
          ),
        ),
      );
      expect(PlayerHudTokens.progressTrackHeight, 20);
      expect(PlayerHudTokens.progressStopRadius, 2.2);
      expect(PlayerHudTokens.progressStopInset, 6);
      expect(
        tester.getSize(find.byType(RefProgressBar)).height,
        greaterThanOrEqualTo(PlayerHudTokens.minTapTarget),
      );
      expect(
        tester.getSize(find.byType(RefProgressBar)).height,
        PlayerHudTokens.progressHitHeight,
      );
      expect(_progressPainter(tester).trackHeight, PlayerHudTokens.progressTrackHeight);
    });
  });

  group('C 亮度/音量 Slider：Inset icon / Vertical / Size L', () {
    testWidgets('C1 竖向 Gapped 滑块：56×196 与手柄尺寸 token', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(
          const PlayerLevelSlider(
            kind: PlayerLevelKind.brightness,
            value: 0.5,
          ),
        ),
      );
      expect(
        tester.getSize(find.byType(PlayerLevelSlider)),
        const Size(
          PlayerHudTokens.levelWidth,
          PlayerHudTokens.levelSliderHeight,
        ),
      );
      expect(PlayerHudTokens.levelWidth, 56);
      expect(PlayerHudTokens.levelSliderHeight, 196);
      expect(PlayerHudTokens.levelTrackWidth, 16);
      expect(PlayerHudTokens.levelHandleWidthFactor, 0.40);
      expect(PlayerHudTokens.levelHandleWidthFactorDragging, 0.52);
      expect(PlayerHudTokens.levelHandleHeight, 4);
    });

    testWidgets('C2 图标嵌入轨道内（底部圆形 well）', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(
          const PlayerLevelSlider(
            kind: PlayerLevelKind.volume,
            value: 0.3,
          ),
        ),
      );
      final Iterable<Container> wells = tester
          .widgetList<Container>(find.byType(Container))
          .where((Container c) {
            final Decoration? d = c.decoration;
            return d is BoxDecoration && d.shape == BoxShape.circle;
          });
      expect(wells, isNotEmpty);
      final Container well = wells.first;
      expect(well.constraints?.maxWidth, PlayerHudTokens.levelInsetWell);
      expect(well.constraints?.maxHeight, PlayerHudTokens.levelInsetWell);
      expect(tester.getSize(find.byType(PlayerLevelSlider)), isNotNull);
      final Icon icon = tester.widget<Icon>(
        find.descendant(
          of: find.byType(PlayerLevelSlider),
          matching: find.byType(Icon),
        ),
      );
      expect(icon.size, PlayerHudTokens.levelInsetIcon);
    });

    test('C3 图标随真实数值变化（亮度/音量/静音）', () {
      expect(
        PlayerLevelSlider.iconFor(PlayerLevelKind.brightness, 0.0),
        Icons.brightness_low_rounded,
      );
      expect(
        PlayerLevelSlider.iconFor(PlayerLevelKind.brightness, 0.5),
        Icons.brightness_medium_rounded,
      );
      expect(
        PlayerLevelSlider.iconFor(PlayerLevelKind.brightness, 1.0),
        Icons.light_mode_rounded,
      );
      expect(
        PlayerLevelSlider.iconFor(PlayerLevelKind.volume, 0.0),
        Icons.volume_off_rounded,
      );
      expect(
        PlayerLevelSlider.iconFor(PlayerLevelKind.volume, 0.3),
        Icons.volume_down_rounded,
      );
      expect(
        PlayerLevelSlider.iconFor(PlayerLevelKind.volume, 0.8),
        Icons.volume_up_rounded,
      );
    });

    testWidgets('C4 百分比与语义来自真实值', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(
          const PlayerLevelSlider(
            kind: PlayerLevelKind.brightness,
            value: 0.42,
          ),
        ),
      );
      expect(find.text('42%'), findsOneWidget);
      expect(find.bySemanticsLabel('屏幕亮度 42%'), findsOneWidget);
      final PlayerLevelSliderPainter p = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((CustomPaint c) => c.painter)
          .whereType<PlayerLevelSliderPainter>()
          .first;
      expect(p.value, closeTo(0.42, 0.001));
      expect(p.dragging, isFalse);
      expect(p.overscroll, 0);
      expect(p.accent, isNotNull);
      expect(p.trackColor, isNotNull);
    });
  });

  group('D 右上 Connected button group（四入口）', () {
    testWidgets('D1 四段各点各的，图标语义齐全', (WidgetTester tester) async {
      final List<String> events = <String>[];
      await tester.pumpWidget(
        _host(
          PlayerHudToolbar(
            onSubtitle: () => events.add('sub'),
            onAudio: () => events.add('audio'),
            onAspect: () => events.add('aspect'),
            onMore: () => events.add('more'),
            aspectLabel: '自适应',
          ),
        ),
      );
      await tester.tap(find.byIcon(Icons.subtitles_rounded));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.queue_music_rounded));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.fit_screen_rounded));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.more_horiz_rounded));
      await tester.pump();
      expect(events, <String>['sub', 'audio', 'aspect', 'more']);
      expect(find.bySemanticsLabel('字幕'), findsOneWidget);
      expect(find.bySemanticsLabel('音轨'), findsOneWidget);
      expect(find.byType(PlayerHudToolbar), findsOneWidget);
    });

    testWidgets('D2 四段在同一个表面里：一个 PlayerHudSurface，四个独立 InkWell 且按分区裁剪', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(
          PlayerHudToolbar(
            onSubtitle: () {},
            onAudio: () {},
            onAspect: () {},
            onMore: () {},
            aspectLabel: '16:9',
          ),
        ),
      );
      expect(
        find.descendant(
          of: find.byType(PlayerHudToolbar),
          matching: find.byType(PlayerHudSurface),
        ),
        findsOneWidget,
      );
      final List<InkWell> wells = tester
          .widgetList<InkWell>(
            find.descendant(
              of: find.byType(PlayerHudToolbar),
              matching: find.byType(InkWell),
            ),
          )
          .toList();
      expect(wells, hasLength(4));
      final Radius outer = Radius.circular(PlayerHudTokens.toolbarRadius);
      final Radius inner = Radius.circular(PlayerHudTokens.toolbarInnerRadius);
      expect(
        wells[0].borderRadius,
        BorderRadius.only(
          topLeft: outer,
          bottomLeft: outer,
          topRight: inner,
          bottomRight: inner,
        ),
      );
      expect(wells[1].borderRadius, BorderRadius.all(inner));
      expect(wells[2].borderRadius, BorderRadius.all(inner));
      expect(
        wells[3].borderRadius,
        BorderRadius.only(
          topRight: outer,
          bottomRight: outer,
          topLeft: inner,
          bottomLeft: inner,
        ),
      );
    });

    test('D3 源码守卫：分区之间没有圆形悬浮按钮，并且四段共用一个表面', () {
      final String src = _src(
        'lib/ui/player/stage_v2/ref_hud_buttons.dart',
      );
      expect(src.contains('_ToolbarSegment'), isTrue);
      expect(src.contains('toolbarInnerRadius'), isTrue);
      expect(src.contains('CircleBorder'), isFalse);
      expect(src.contains('CircleAvatar'), isFalse);
    });
  });

  group('E 更多：Vertical menu with gap', () {
    testWidgets('E1 条目竖直排列、块间留 gap、各自独立轮廓', (
      WidgetTester tester,
    ) async {
      final List<RefMoreAction> actions = <RefMoreAction>[];
      await tester.pumpWidget(
        _host(
          SingleChildScrollView(
            child: RefMoreSheet(
              speedLabel: '1.00x',
              qualitySummary: '1080p',
              hasLines: true,
              onAction: actions.add,
            ),
          ),
        ),
      );
      expect(kMoreMenuItemGap, 12);
      expect(find.text('清晰度'), findsOneWidget);
      expect(find.text('播放速度'), findsOneWidget);
      expect(find.text('切换线路'), findsOneWidget);
      await tester.tap(find.text('播放速度'));
      await tester.pump();
      expect(actions, <RefMoreAction>[RefMoreAction.speed]);
      await tester.tap(find.text('清晰度'));
      await tester.pump();
      expect(actions.last, RefMoreAction.quality);

      // 每一项外层都有 bottom = gap 的 Padding（不是紧挨的整块列表）
      final Iterable<Padding> gaps = tester
          .widgetList<Padding>(find.byType(Padding))
          .where(
            (Padding p) =>
                p.padding == const EdgeInsets.only(bottom: kMoreMenuItemGap),
          );
      expect(gaps.length, greaterThanOrEqualTo(4));
    });

    test('E2 源码守卫：更多项用独立圆角表面（cornerLg）+ MotionPressable，不复刻 Connected group', () {
      final String src = _src(
        'lib/ui/player/stage_v2/ref_more_sheet.dart',
      );
      expect(src.contains('kMoreMenuItemGap = 12'), isTrue);
      expect(src.contains('MotionPressable('), isTrue);
      expect(src.contains('ExpressiveTokens.cornerLg'), isTrue);
      expect(src.contains('ExpressivePressGeometry.pressedFrom'), isTrue);
    });

    testWidgets('E3 更多不重复提供字幕/音轨/比例/选集入口', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(
          SingleChildScrollView(
            child: RefMoreSheet(
              speedLabel: '1.00x',
              qualitySummary: 'HD',
              hasLines: false,
              onAction: (_) {},
            ),
          ),
        ),
      );
      expect(find.text('选集'), findsNothing);
      expect(find.text('字幕'), findsNothing);
      expect(find.text('音轨'), findsNothing);
      expect(find.text('画面比例'), findsNothing);
    });
  });

  group('G 按压反馈：按控件轮廓裁剪，不再有四方块阴影', () {
    testWidgets('G1 InkWell 带各自圆角，Material 把 ink 裁到形状里', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(
          PlayerHudToolbar(
            onSubtitle: () {},
            onAudio: () {},
            onAspect: () {},
            onMore: () {},
            aspectLabel: '自适应',
          ),
        ),
      );
      final Finder ink = find
          .descendant(
            of: find.byType(PlayerHudToolbar),
            matching: find.byType(InkWell),
          )
          .first;
      final Material material = tester.widget<Material>(
        find.ancestor(of: ink, matching: find.byType(Material)).first,
      );
      expect(material.clipBehavior, Clip.antiAlias);
      final ShapeBorder? shape = material.shape;
      expect(shape, isA<RoundedRectangleBorder>());
      final InkWell well = tester.widget<InkWell>(ink);
      expect(well.borderRadius, isNotNull);
    });

    testWidgets('G2 按下→抬起不改变外层热区尺寸；取消也恢复', (
      WidgetTester tester,
    ) async {
      int taps = 0;
      await tester.pumpWidget(
        _host(PlayerEpisodesCapsule(onTap: () => taps++)),
      );
      final Size before = tester.getSize(find.byType(PlayerEpisodesCapsule));
      final TestGesture g = await tester.startGesture(
        tester.getCenter(find.byType(PlayerEpisodesCapsule)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getSize(find.byType(PlayerEpisodesCapsule)), before);
      await g.cancel();
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.getSize(find.byType(PlayerEpisodesCapsule)), before);
      expect(taps, 0);
    });

    test('G3 源码守卫：_PressScale 自带 Material 裁剪 + InkWell 圆角 + 焦点轮廓线', () {
      final String src = _src(
        'lib/ui/player/stage_v2/ref_hud_buttons.dart',
      );
      expect(src.contains('clipBehavior: Clip.antiAlias'), isTrue);
      expect(src.contains('borderRadius: widget.borderRadius'), isTrue);
      expect(src.contains('onFocusChange'), isTrue);
      expect(src.contains('BorderSide(color: scheme.primary, width: 2)'), isTrue);
      expect(src.contains('hoverColor:'), isTrue);
      expect(src.contains('splashColor:'), isTrue);
    });
  });

  group('H 回归守卫：R4/R5 约定保持', () {
    test('H1 Token 颜色一律来自 ColorScheme（无裸 Material 色）', () {
      final String src = _src(
        'lib/ui/player/stage_v2/ref_hud_tokens.dart',
      );
      expect(src.contains('ColorScheme'), isTrue);
      expect(src.contains('Colors.'), isFalse);
    });

    test('H2 面板皮肤仍从 Theme.colorScheme 派生（R5 改动未被回退）', () {
      final String src = _src('lib/ui/player/panels/player_panel.dart');
      expect(src.contains('class PlayerPanelSkin'), isTrue);
      expect(src.contains('fromScheme(ColorScheme'), isTrue);
    });

    test('H3 亮度/音量 Size L 仍读全局 Token，不写死尺寸', () {
      final String src = _src(
        'lib/ui/player/stage_v2/ref_level_slider.dart',
      );
      expect(src.contains('levelTrackWidth'), isTrue);
      expect(src.contains('levelHandleWidthFactor'), isTrue);
      expect(src.contains('levelHandleHeight'), isTrue);
      expect(src.contains('levelInsetWell'), isTrue);
      expect(src.contains('levelInsetPad'), isTrue);
      expect(src.contains('ExpressiveTokens') || src.contains('level'), isTrue);
    });
  });
}
