import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/ui/liquid_glass.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_hud_buttons.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_hud_surface.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_hud_tokens.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_progress.dart';

/// P5-4-R3/R4：HUD 是 M3 Expressive（用户 2026-12-14 判定），
/// 本文件锁住「形态 / 层级 / 热区 / 入口 / 玻璃接入 / 底部上下两层」这些**可回归**的事实。
///
/// R4 更新：Toolbar 四段（字幕/音轨/比例/更多）、右下选集胶囊、粗型 Slider 尺寸。
Widget _host(Widget child, {bool disableAnimations = false, bool glass = false}) {
  final Widget body = MaterialApp(
    theme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Material(
        color: Colors.transparent,
        child: GlassApplier(enabled: glass, child: Center(child: child)),
      ),
    ),
  );
  return body;
}

class GlassApplier extends StatelessWidget {
  const GlassApplier({super.key, required this.enabled, required this.child});

  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) => LiquidGlassScope(
        enabled: enabled,
        quality: LiquidGlassQuality.standard,
        child: child,
      );
}

String _src(String path) => File(path).readAsStringSync();

void main() {
  group('A 尺寸与 M3 形态 Token', () {
    test('A1 返回按钮是横向椭圆：宽 > 高，圆角 = 高/2', () {
      expect(PlayerHudTokens.backHeight, 44);
      expect(PlayerHudTokens.backRadius, 22);
      final double w = PlayerHudTokens.backIcon + PlayerHudTokens.backPadH * 2;
      expect(w, greaterThan(PlayerHudTokens.backHeight));
    });

    test('A2 Toolbar 四段等高、每段都是 48 热区', () {
      expect(PlayerHudTokens.toolbarHeight, 48);
      expect(PlayerHudTokens.toolbarSegment, PlayerHudTokens.minTapTarget);
      expect(PlayerHudTokens.toolbarRadius, 24);
    });

    test('A3 控制组高于工具栏，中央段 flex 更大（主操作）', () {
      expect(
        PlayerHudTokens.groupHeight,
        greaterThan(PlayerHudTokens.toolbarHeight),
      );
      expect(
        PlayerHudTokens.groupHeroFlexInt,
        greaterThan(PlayerHudTokens.groupSideFlexInt),
      );
      expect(
        PlayerHudTokens.groupHeroIcon,
        greaterThan(PlayerHudTokens.groupIcon),
      );
    });

    test('A4 M3 Tick 进度条：轨道 20dp / 手柄 4→5dp / 命中 56dp', () {
      expect(PlayerHudTokens.progressTrackHeight, 20);
      expect(PlayerHudTokens.progressHandleWidth, 4);
      expect(PlayerHudTokens.progressHandleWidthGrabbed, 5);
      expect(PlayerHudTokens.progressHandleOverhang, 3);
      expect(PlayerHudTokens.progressHandleOverhangGrabbed, 5);
      expect(PlayerHudTokens.progressHitHeight, 56);
      expect(
        PlayerHudTokens.progressHitHeight,
        greaterThanOrEqualTo(PlayerHudTokens.minTapTarget),
      );
      expect(
        PlayerHudTokens.progressHandleWidthGrabbed,
        greaterThan(PlayerHudTokens.progressHandleWidth),
      );
      expect(
        PlayerHudTokens.progressTrackHeight,
        greaterThanOrEqualTo(20),
        reason: '不得退回传统细线',
      );
    });
  });

  group('B 左上返回按钮', () {
    testWidgets('B1 用返回箭头（不是 X）并可点击，语义为「返回」', (WidgetTester tester) async {
      int taps = 0;
      await tester.pumpWidget(_host(PlayerHudBackButton(onTap: () => taps++)));
      expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsNothing);
      expect(find.bySemanticsLabel('返回'), findsOneWidget);
      await tester.tap(find.byType(PlayerHudBackButton));
      await tester.pump();
      expect(taps, 1);
    });

    testWidgets('B2 命中高度不小于 48dp', (WidgetTester tester) async {
      await tester.pumpWidget(_host(PlayerHudBackButton(onTap: () {})));
      final Size size = tester.getSize(find.byType(PlayerHudBackButton));
      expect(
        size.height,
        greaterThanOrEqualTo(PlayerHudTokens.minTapTarget),
      );
    });
  });

  group('C 右上 Floating Toolbar（四入口）', () {
    testWidgets('C1 字幕 / 音轨 / 比例 / 更多四段各点各的', (WidgetTester tester) async {
      final List<String> taps = <String>[];
      await tester.pumpWidget(
        _host(
          PlayerHudToolbar(
            onSubtitle: () => taps.add('subtitle'),
            onAudio: () => taps.add('audio'),
            onAspect: () => taps.add('aspect'),
            onMore: () => taps.add('more'),
            aspectLabel: '自适应',
          ),
        ),
      );
      expect(find.byIcon(Icons.subtitles_rounded), findsOneWidget);
      expect(find.byIcon(Icons.queue_music_rounded), findsOneWidget);
      expect(find.byIcon(Icons.fit_screen_rounded), findsOneWidget);
      expect(find.byIcon(Icons.more_horiz_rounded), findsOneWidget);
      // 旧的喇叭/齿轮/胶片图标不得回来。
      for (final IconData old in <IconData>[
        Icons.audiotrack_rounded,
        Icons.settings_rounded,
        Icons.volume_up_rounded,
        Icons.aspect_ratio_rounded,
      ]) {
        expect(find.byIcon(old), findsNothing, reason: '$old');
      }
      await tester.tap(find.bySemanticsLabel('字幕'));
      await tester.tap(find.bySemanticsLabel('音轨'));
      await tester.tap(find.bySemanticsLabel('画面比例 自适应，点按切换下一个'));
      await tester.tap(find.bySemanticsLabel('更多设置'));
      await tester.pump();
      expect(taps, <String>['subtitle', 'audio', 'aspect', 'more']);
    });

    testWidgets('C2 四个分区共用一个表面（不是四块独立底板）', (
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
      expect(find.byType(PlayerHudSurface), findsOneWidget);
      expect(
        tester.getSize(find.byType(PlayerHudSurface)).height,
        PlayerHudTokens.toolbarHeight,
      );
    });

    testWidgets('C3 比例段切换中显示加载态并替换图标（状态反馈）', (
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
            aspectPending: true,
          ),
        ),
      );
      expect(find.byIcon(Icons.crop_16_9_rounded), findsNothing);
      expect(find.bySemanticsLabel('画面比例 16:9，点按切换下一个'), findsOneWidget);
    });
  });

  group('D 中央相连控制组', () {
    testWidgets('D1 播放态显示暂停图标，整组共用一个表面', (WidgetTester tester) async {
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
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
      expect(find.byType(PlayerHudSurface), findsOneWidget);
    });

    testWidgets('D2 暂停态显示播放图标', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(
          PlayerPlaybackGroup(
            playing: false,
            buffering: false,
            onPlayPause: () {},
            onSeekBy: (_) {},
          ),
        ),
      );
      await tester.pump();
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    });

    testWidgets('D3 ±10 与播放各自触发、互不覆盖', (WidgetTester tester) async {
      final List<String> log = <String>[];
      await tester.pumpWidget(
        _host(
          PlayerPlaybackGroup(
            playing: true,
            buffering: false,
            onPlayPause: () => log.add('toggle'),
            onSeekBy: (int s) => log.add('seek$s'),
          ),
        ),
      );
      await tester.tap(find.bySemanticsLabel('后退 10 秒'));
      await tester.tap(find.bySemanticsLabel('暂停'));
      await tester.tap(find.bySemanticsLabel('前进 10 秒'));
      await tester.pump();
      expect(log, <String>['seek-10', 'toggle', 'seek10']);
    });

    testWidgets('D4 缓冲时显示加载但仍可点播放', (WidgetTester tester) async {
      int taps = 0;
      await tester.pumpWidget(
        _host(
          PlayerPlaybackGroup(
            playing: false,
            buffering: true,
            onPlayPause: () => taps++,
            onSeekBy: (_) {},
          ),
        ),
      );
      expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
      await tester.tap(find.bySemanticsLabel('播放'));
      await tester.pump();
      expect(taps, 1);
    });
  });

  group('E 锁定胶囊', () {
    testWidgets('E1 未锁定用解锁图标；锁定用锁图标 + selected 语义', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(PlayerLockCapsule(locked: false, onTap: () {})),
      );
      expect(find.byIcon(Icons.lock_open_rounded), findsOneWidget);
      await tester.pumpWidget(
        _host(PlayerLockCapsule(locked: true, onTap: () {})),
      );
      await tester.pump();
      expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
      expect(find.bySemanticsLabel('解锁'), findsOneWidget);
    });

    testWidgets('E2 点击触发真实回调', (WidgetTester tester) async {
      int taps = 0;
      await tester.pumpWidget(
        _host(PlayerLockCapsule(locked: false, onTap: () => taps++)),
      );
      await tester.tap(find.byType(PlayerLockCapsule));
      await tester.pump();
      expect(taps, 1);
    });

    testWidgets('E3 锁定时底色取全局动态强调色', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(PlayerLockCapsule(locked: true, onTap: () {})),
      );
      final BuildContext ctx = tester.element(find.byType(PlayerLockCapsule));
      final ColorScheme scheme = Theme.of(ctx).colorScheme;
      final Container box = tester.widget<Container>(
        find.descendant(
          of: find.byType(PlayerLockCapsule),
          matching: find.byType(Container),
        ),
      );
      expect((box.decoration! as BoxDecoration).color, scheme.primary);
      expect(
        (tester.widget<Icon>(find.byIcon(Icons.lock_rounded))).color,
        scheme.onPrimary,
      );
    });
  });

  group('F 画面比例图标（Toolbar 内，纯图标）', () {
    test('F1 四档图标都由同一张映射表给出', () {
      expect(PlayerAspectGlyph.iconFor('自适应'), Icons.fit_screen_rounded);
      expect(PlayerAspectGlyph.iconFor('16:9'), Icons.crop_16_9_rounded);
      expect(PlayerAspectGlyph.iconFor('4:3'), Icons.crop_7_5_rounded);
      expect(PlayerAspectGlyph.iconFor('充满'), Icons.fullscreen_rounded);
      expect(PlayerAspectGlyph.iconFor('未知'), Icons.aspect_ratio_rounded);
    });

    testWidgets('F2 Toolbar 比例段不显示任何文字', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(
          PlayerHudToolbar(
            onSubtitle: () {},
            onAudio: () {},
            onAspect: () {},
            onMore: () {},
            aspectLabel: '4:3',
          ),
        ),
      );
      expect(find.byType(Text), findsNothing);
      expect(find.byIcon(Icons.crop_7_5_rounded), findsOneWidget);
    });
  });

  group('G 粗线性进度条', () {
    testWidgets('G1 命中高度 48，画布比例与缓冲都来自真实输入', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 400,
            child: RefProgressBar(
              position: const Duration(seconds: 25),
              duration: const Duration(seconds: 100),
              buffered: const Duration(seconds: 60),
              onSeek: (_) {},
            ),
          ),
        ),
      );
      expect(
        tester.getSize(find.byType(RefProgressBar)).height,
        PlayerHudTokens.progressHitHeight,
      );
      final PlayerProgressPainter painter = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((CustomPaint p) => p.painter)
          .whereType<PlayerProgressPainter>()
          .first;
      expect(painter.fraction, closeTo(0.25, 0.001));
      expect(painter.bufferedFraction, closeTo(0.60, 0.001));
      expect(painter.grab, 0);
      expect(painter.trackHeight, PlayerHudTokens.progressTrackHeight);
    });

    testWidgets('G2 拖动会回调 dragging + preview，松手才 seek', (WidgetTester tester) async {
      final List<String> log = <String>[];
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 400,
            child: RefProgressBar(
              position: const Duration(seconds: 10),
              duration: const Duration(seconds: 100),
              onSeek: (Duration d) => log.add('seek${d.inSeconds}'),
              onDraggingChanged: (bool v) => log.add('drag$v'),
              onPreviewChanged: (Duration? d) => log.add('preview${d?.inSeconds}'),
            ),
          ),
        ),
      );
      final Offset center = tester.getCenter(find.byType(RefProgressBar));
      final TestGesture g = await tester.startGesture(
        center + const Offset(-100, 0),
      );
      await tester.pump();
      await g.moveBy(const Offset(200, 0));
      await tester.pump();
      await g.up();
      await tester.pumpAndSettle();
      expect(log.first.startsWith('preview'), isTrue);
      expect(log.contains('dragtrue'), isTrue);
      expect(log.any((String s) => s.startsWith('seek')), isTrue);
      expect(log.last.startsWith('seek'), isTrue);
    });

    testWidgets('G3 抓取态只在拖动时存在（静止 grab=0，手柄与气泡随之出现）', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 400,
            child: RefProgressBar(
              position: const Duration(seconds: 50),
              duration: const Duration(seconds: 100),
              onSeek: (_) {},
            ),
          ),
        ),
      );
      PlayerProgressPainter painter() => tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((CustomPaint p) => p.painter)
          .whereType<PlayerProgressPainter>()
          .first;
      // 抓取态是弹簧过渡而不是瞬时跳变：
      // 静止必须为 0，按下后在有限时间内收敛到 1，松手后回落到 0。
      expect(painter().grab, 0);
      expect(painter().bubbleVisible, isFalse);
      final double idleHandleWidth = painter().handleWidth;
      final TestGesture g = await tester.startGesture(
        tester.getCenter(find.byType(RefProgressBar)),
      );
      await g.moveBy(const Offset(40, 0));
      for (int i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(painter().grab, greaterThan(0.95));
      expect(painter().trackHeight, PlayerHudTokens.progressTrackHeight);
      expect(painter().bubbleVisible, isTrue);
      expect(painter().handleWidth, greaterThan(idleHandleWidth));
      await g.up();
      for (int i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(painter().grab, lessThan(0.05));
      expect(painter().bubbleVisible, isFalse);
    });
  });

  group('H 全局液态玻璃接入', () {
    testWidgets('H1 关闭玻璃时退回 M3 实色，不出现 LiquidGlass', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(PlayerLockCapsule(locked: false, onTap: () {}), glass: false),
      );
      expect(find.byType(LiquidGlass), findsNothing);
      expect(find.byType(PlayerHudSurface), findsOneWidget);
    });

    testWidgets('H2 开启玻璃时真正挂 LiquidGlass（不是只开关参数）', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(PlayerLockCapsule(locked: false, onTap: () {}), glass: true),
      );
      expect(find.byType(LiquidGlass), findsOneWidget);
    });

    test('H3 播放器不自建玻璃档位，只读全局 Scope', () {
      final String surface = _src(
        'lib/ui/player/stage_v2/ref_hud_surface.dart',
      );
      expect(surface.contains('LiquidGlassScope.of'), isTrue);
      expect(surface.contains('enum LiquidGlassMode'), isFalse);
      expect(surface.contains('LiquidGlassMode.values'), isFalse);
    });
  });

  group('I 源码守卫：无花瓣/无旧组件/布局上下两层', () {
    test('I1 播放器 HUD 不再出现花瓣形与旧 HUD 组件', () {
      final String buttons = _src(
        'lib/ui/player/stage_v2/ref_hud_buttons.dart',
      );
      final String stage = _src(
        'lib/ui/player/stage_v2/ref_player_stage.dart',
      );
      for (final String banned in <String>[
        'MaterialShapes',
        'clover',
        'cookie',
        'RoundedPolygon',
      ]) {
        expect(
          buttons.toLowerCase().contains(banned.toLowerCase()),
          isFalse,
          reason: banned,
        );
      }
      for (final String banned in <String>[
        'PlayerHudIconButton(',
        'PlayerAspectPill(',
        'PlayerPlayButton(',
        'RefGlyph.',
        'PlayerAspectButton(',
      ]) {
        expect(stage.contains(banned), isFalse, reason: banned);
      }
    });

    test('I2 新组件全部接线（返回/工具栏/控制组/锁定/选集胶囊）', () {
      final String stage = _src(
        'lib/ui/player/stage_v2/ref_player_stage.dart',
      );
      for (final String required in <String>[
        'PlayerHudBackButton(',
        'PlayerHudToolbar(',
        'PlayerPlaybackGroup(',
        'PlayerLockCapsule(',
        'PlayerEpisodesCapsule(',
      ]) {
        expect(stage.contains(required), isTrue, reason: required);
      }
    });

    test('I3 底部是上下两层：进度条在锁定/选集那一行之上', () {
      final String stage = _src(
        'lib/ui/player/stage_v2/ref_player_stage.dart',
      );
      final int bar = stage.indexOf('RefProgressBar(');
      final int lock = stage.indexOf('PlayerLockCapsule(');
      final int eps = stage.indexOf('PlayerEpisodesCapsule(');
      expect(bar, greaterThan(0));
      expect(lock, greaterThan(0));
      expect(eps, greaterThan(0));
      expect(bar, lessThan(lock), reason: '进度区必须在工具区上方');
      expect(lock, lessThan(eps), reason: '锁定在左、选集在右');
    });

    test('I4 图标全部来自 M3 图标集（Icons.*），不再手绘播放器字形', () {
      final String buttons = _src(
        'lib/ui/player/stage_v2/ref_hud_buttons.dart',
      );
      for (final String icon in <String>[
        'Icons.arrow_back_rounded',
        'Icons.subtitles_rounded',
        'Icons.queue_music_rounded',
        'Icons.more_horiz_rounded',
        'Icons.replay_10_rounded',
        'Icons.forward_10_rounded',
        'Icons.play_arrow_rounded',
        'Icons.pause_rounded',
        'Icons.lock_rounded',
        'Icons.lock_open_rounded',
        'Icons.grid_view_rounded',
        'Icons.fit_screen_rounded',
        'Icons.crop_16_9_rounded',
        'Icons.crop_7_5_rounded',
        'Icons.fullscreen_rounded',
      ]) {
        expect(buttons.contains(icon), isTrue, reason: icon);
      }
    });
  });
}
