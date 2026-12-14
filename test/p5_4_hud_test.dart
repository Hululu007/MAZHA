import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dart:ui' show PathMetric;

import 'package:m3_catvod/ui/expressive/expressive_haptics.dart';
import 'package:m3_catvod/ui/expressive/expressive_icon_button.dart';
import 'package:m3_catvod/ui/expressive/expressive_loading.dart';
import 'package:m3_catvod/ui/expressive/expressive_shape.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_glyph.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_hud_buttons.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_hud_shapes.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_hud_tokens.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_palette.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_progress.dart';

/// P5-4：播放器 HUD 统一视觉体系的组件级行为测试。
///
/// 覆盖任务书 §5 的「每个常驻控件状态 / 形状 / 层级 / 加载 / 进度三段 /
/// 抓取 / 时间层级 / 触觉 / 独立守卫」。布局级回归由既有
/// `test/ref_player_ui_test.dart` 与真机证据负责。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('A Token', () {
    test('A1 层级尺寸单调：主 > 辅 > 工具，命中区恒 48', () {
      expect(
        PlayerHudTokens.primaryVisualSize,
        greaterThan(PlayerHudTokens.assistVisualSize),
      );
      expect(
        PlayerHudTokens.assistVisualSize,
        greaterThan(PlayerHudTokens.toolVisualSize),
      );
      expect(PlayerHudTokens.minHit, 48);
      expect(PlayerHudTokens.progressHitHeight, PlayerHudTokens.minHit);
    });

    test('A2 形状：播放圆、暂停收窄、按压更小且不为负', () {
      expect(PlayerHudTokens.primaryRestCorner, greaterThan(1000 - 1));
      expect(
        PlayerHudTokens.primaryPausedCorner,
        lessThan(PlayerHudTokens.primaryRestCorner),
      );
      final double native = PlayerHudTokens.pressedCornerOf(
        PlayerHudTokens.assistRestCorner,
      );
      expect(native, greaterThan(0));
      expect(native, lessThan(PlayerHudTokens.assistRestCorner));
    });

    test('A3 进度三段高度关系：轨道 < 抓取轨道，画布容纳拇指', () {
      expect(
        PlayerHudTokens.progressTrackHeight,
        lessThan(PlayerHudTokens.progressGrabTrackHeight),
      );
      expect(
        PlayerHudTokens.progressCanvasHeight,
        greaterThan(PlayerHudTokens.progressGrabTrackHeight),
      );
      expect(PlayerHudTokens.loadingFade, const Duration(milliseconds: 200));
    });

    test('A4 材质层级：主表面 > 辅助 > 工具（透明度递减）', () {
      expect(
        PlayerHudTokens.primarySurface.a,
        greaterThan(PlayerHudTokens.assistSurface.a),
      );
      expect(
        PlayerHudTokens.assistSurface.a,
        greaterThan(PlayerHudTokens.toolSurface.a),
      );
    });
  });

  group('B PlayerHudIconButton', () {
    testWidgets('B1 主层级：尺寸/图标/表面来自 Token', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(
          PlayerHudIconButton(
            glyph: RefGlyph.play,
            label: '播放',
            level: PlayerHudLevel.primary,
            onTap: () {},
          ),
        ),
      );
      final ExpressiveIconButton btn = tester.widget<ExpressiveIconButton>(
        find.byType(ExpressiveIconButton),
      );
      expect(btn.visualSize, PlayerHudTokens.primaryVisualSize);
      expect(btn.iconSize, PlayerHudTokens.primaryIconSize);
      expect(btn.containerColor, PlayerHudTokens.primarySurface);
      expect(btn.foreground, PlayerHudTokens.hudForeground);
    });

    testWidgets('B2 辅助层级：有表面（不再是裸图标）', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(
          PlayerHudIconButton(
            glyph: RefGlyph.replay10,
            label: '后退 10 秒',
            level: PlayerHudLevel.assist,
            onTap: () {},
          ),
        ),
      );
      final ExpressiveIconButton btn = tester.widget<ExpressiveIconButton>(
        find.byType(ExpressiveIconButton),
      );
      expect(btn.containerColor, PlayerHudTokens.assistSurface);
      expect(btn.iconSize, PlayerHudTokens.assistIconSize);
      expect(btn.visualSize, PlayerHudTokens.assistVisualSize);
    });

    testWidgets('B3 工具层级：视觉 40/48 与命中 48', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(
          Column(
            children: <Widget>[
              PlayerHudIconButton(
                glyph: RefGlyph.settings,
                label: '更多设置',
                onTap: () {},
              ),
              PlayerHudIconButton(
                glyph: RefGlyph.subtitle,
                label: '字幕',
                compact: true,
                onTap: () {},
              ),
            ],
          ),
        ),
      );
      final List<ExpressiveIconButton> buttons = tester
          .widgetList<ExpressiveIconButton>(find.byType(ExpressiveIconButton))
          .toList();
      expect(buttons[0].visualSize, PlayerHudTokens.toolVisualSizeRegular);
      expect(buttons[1].visualSize, PlayerHudTokens.toolVisualSize);
      for (final ExpressiveIconButton b in buttons) {
        expect(b.containerColor, PlayerHudTokens.toolSurface);
      }
      expect(tester.getSize(find.byType(ExpressiveIconButton).first).width,
          greaterThanOrEqualTo(PlayerHudTokens.minHit));
    });

    testWidgets('B4 点击与禁用：onTap 为 null 时不触发', (WidgetTester tester) async {
      int taps = 0;
      await tester.pumpWidget(
        _host(
          PlayerHudIconButton(
            glyph: RefGlyph.settings,
            label: '更多设置',
            onTap: () => taps++,
          ),
        ),
      );
      await tester.tap(find.byType(ExpressiveIconButton));
      await tester.pump(const Duration(milliseconds: 300));
      expect(taps, 1);

      await tester.pumpWidget(
        _host(
          const PlayerHudIconButton(
            glyph: RefGlyph.settings,
            label: '更多设置',
            onTap: null,
          ),
        ),
      );
      await tester.tap(find.byType(ExpressiveIconButton));
      await tester.pump(const Duration(milliseconds: 300));
      expect(taps, 1);
    });
  });

  group('C PlayerPlayButton', () {
    testWidgets('C1 播放态=家族根形状、暂停态=激活形状（弹簧终态）',
        (WidgetTester tester) async {
      // 形状真值表来自 Shape Family（不再用半径表达）。
      expect(PlayerHudShapes.primaryRest(true), same(ExpressiveShapes.cookie4Sided));
      expect(PlayerHudShapes.primaryRest(false), same(ExpressiveShapes.cookie7Sided));
      final double restPerimeter = _shapePerimeter(ExpressiveShapes.cookie4Sided);
      final double activePerimeter = _shapePerimeter(ExpressiveShapes.cookie7Sided);
      expect((restPerimeter - activePerimeter).abs(), greaterThan(1));

      await tester.pumpWidget(
        _host(PlayerPlayButton(playing: false, onTap: () {})),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(_clipPerimeter(tester), closeTo(activePerimeter, 0.8));

      await tester.pumpWidget(
        _host(PlayerPlayButton(playing: true, onTap: () {})),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(_clipPerimeter(tester), closeTo(restPerimeter, 0.8));
    });

    testWidgets('C2 Reduced Motion：不做形状动画，直接落终态', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(
          PlayerPlayButton(playing: true, onTap: () {}),
          disableAnimations: true,
        ),
      );
      await tester.pump();
      expect(
        _clipPerimeter(tester),
        closeTo(_shapePerimeter(ExpressiveShapes.cookie4Sided), 0.8),
      );
    });

    testWidgets('C3 缓冲态：加载指示器出现、字形淡出、仍可暂停', (WidgetTester tester) async {
      int taps = 0;
      await tester.pumpWidget(
        _host(
          PlayerPlayButton(
            playing: true,
            buffering: true,
            onTap: () => taps++,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ExpressiveLoadingIndicator), findsOneWidget);

      final List<AnimatedOpacity> fades = tester
          .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
          .toList();
      // 第一个是字形、第二个是指示器。
      expect(fades.first.opacity, 0);
      expect(fades.last.opacity, 1);

      await tester.tap(find.byType(ExpressiveIconButton));
      await tester.pump(const Duration(milliseconds: 300));
      expect(taps, 1);
    });

    testWidgets('C4 非缓冲态：指示器透明、字形可见', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(PlayerPlayButton(playing: false, onTap: () {})),
      );
      await tester.pump(const Duration(milliseconds: 300));
      final List<AnimatedOpacity> fades = tester
          .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
          .toList();
      expect(fades.first.opacity, 1);
      expect(fades.last.opacity, 0);
    });
  });

  group('D PlayerAspectPill', () {
    testWidgets('D1 空标签不占位；有标签用 Token 表面与长条圆角（家族一致）',
        (WidgetTester tester) async {
      await tester.pumpWidget(_host(const PlayerAspectPill(label: '')));
      expect(find.byType(Container), findsNothing);

      await tester.pumpWidget(_host(const PlayerAspectPill(label: '16:9')));
      expect(find.text('16:9'), findsOneWidget);
      final Container box = tester.widget<Container>(find.byType(Container));
      final BoxDecoration deco = box.decoration! as BoxDecoration;
      expect(deco.color, PlayerHudTokens.pillSurface);
      // P5-4-R1：胶囊不再用「小圆角矩形」，改为半高圆角的长条成员，
      // 与家族里的曲边形状放到一起不打架。
      expect(
        (deco.borderRadius! as BorderRadius).topLeft.x,
        PlayerHudTokens.pillHeight / 2,
      );
    });

    testWidgets('D2 有 onTap 时可点并带语义；无 onTap 时是只读标签',
        (WidgetTester tester) async {
      int taps = 0;
      await tester.pumpWidget(
        _host(
          PlayerAspectPill(
            label: '16:9',
            onTap: () => taps++,
            semanticLabel: '画面比例 16:9，点按切换下一个',
          ),
        ),
      );
      await tester.tap(find.text('16:9'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(taps, 1);
      expect(
        find.bySemanticsLabel('画面比例 16:9，点按切换下一个'),
        findsOneWidget,
      );

      await tester.pumpWidget(_host(const PlayerAspectPill(label: '4:3')));
      await tester.tap(find.text('4:3'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(taps, 1, reason: '只读标签不应吃掉点击');
    });
  });

  group('E RefProgressBar', () {
    testWidgets('E1 命中高度 48dp、视觉不变', (WidgetTester tester) async {
      await tester.pumpWidget(_host(_bar()));
      final SizedBox hit = tester.widget<SizedBox>(
        find.descendant(
          of: find.byType(RefProgressBar),
          matching: find.byType(SizedBox),
        ).first,
      );
      expect(hit.height, PlayerHudTokens.progressHitHeight);
      expect(tester.getSize(find.byType(RefProgressBar)).height,
          PlayerHudTokens.progressHitHeight);
    });

    testWidgets('E2 三段时间：位置/缓冲/时长独立传入画笔', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(
          _bar(
            position: const Duration(seconds: 25),
            buffered: const Duration(seconds: 60),
            duration: const Duration(seconds: 100),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      final CustomPaint paint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(RefProgressBar),
          matching: find.byType(CustomPaint),
        ).first,
      );
      final PlayerProgressPainter painter =
          paint.painter! as PlayerProgressPainter;
      expect(painter.fraction, closeTo(0.25, 0.001));
      expect(painter.bufferedFraction, closeTo(0.6, 0.001));
    });

    testWidgets('E3 点按定位：50% 处 seek 到一半', (WidgetTester tester) async {
      Duration? seeked;
      await tester.pumpWidget(
        _host(
          _bar(
            duration: const Duration(seconds: 100),
            onSeek: (Duration d) => seeked = d,
          ),
        ),
      );
      final Offset center = tester.getCenter(find.byType(RefProgressBar));
      await tester.tapAt(Offset(center.dx, center.dy));
      await tester.pump(const Duration(milliseconds: 100));
      expect(seeked, isNotNull);
      expect(seeked!.inSeconds, closeTo(50, 3));
    });

    testWidgets('E4 拖动：开始/更新/结束回调 + 松手 seek', (WidgetTester tester) async {
      final List<bool> dragging = <bool>[];
      final List<Duration?> previews = <Duration?>[];
      Duration? seeked;
      await tester.pumpWidget(
        _host(
          _bar(
            duration: const Duration(seconds: 100),
            onDraggingChanged: dragging.add,
            onPreviewChanged: previews.add,
            onSeek: (Duration d) => seeked = d,
          ),
        ),
      );
      final Offset start = tester.getCenter(find.byType(RefProgressBar));
      await tester.dragFrom(start, const Offset(60, 0));
      await tester.pump(const Duration(milliseconds: 400));
      expect(dragging.first, isTrue);
      expect(dragging.last, isFalse);
      expect(previews.first, isNotNull);
      expect(previews.last, isNull);
      expect(seeked, isNotNull);
    });

    testWidgets('E5 禁用态：不响应点击', (WidgetTester tester) async {
      Duration? seeked;
      await tester.pumpWidget(
        _host(
          _bar(
            enabled: false,
            duration: const Duration(seconds: 100),
            onSeek: (Duration d) => seeked = d,
          ),
        ),
      );
      await tester.tap(find.byType(RefProgressBar));
      await tester.pump(const Duration(milliseconds: 100));
      expect(seeked, isNull);
    });
  });

  group('F 触觉分级', () {
    late _FakeHaptics fake;

    setUp(() {
      fake = _FakeHaptics();
      // 测试环境里 `_nativeChannelUsable` 恒为 false（FLUTTER_TEST），
      // 通道级 mock 收不到触觉 —— 走官方注入缝，验证的是**分级语义**本身。
      ExpressiveHaptics.configure(platform: fake);
    });

    tearDown(() {
      ExpressiveHaptics.configure(platform: null);
    });

    testWidgets('F1 工具键用 selection、主键用 press', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(
          PlayerHudIconButton(
            glyph: RefGlyph.settings,
            label: '更多设置',
            onTap: () {},
          ),
        ),
      );
      await tester.tap(find.byType(ExpressiveIconButton));
      await tester.pump(const Duration(milliseconds: 400));
      expect(fake.levels, contains(ExpressiveHapticLevel.selection));

      fake.levels.clear();
      ExpressiveHaptics.resetForTest();
      await tester.pumpWidget(
        _host(
          PlayerPlayButton(playing: true, onTap: () {}),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.byType(ExpressiveIconButton));
      await tester.pump(const Duration(milliseconds: 400));
      expect(fake.levels, contains(ExpressiveHapticLevel.press));
    });

    testWidgets('F2 选中态用 toggle', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(
          PlayerHudIconButton(
            glyph: RefGlyph.lock,
            label: '锁定',
            compact: true,
            selected: true,
            onTap: () {},
          ),
        ),
      );
      await tester.tap(find.byType(ExpressiveIconButton));
      await tester.pump(const Duration(milliseconds: 400));
      expect(fake.levels, contains(ExpressiveHapticLevel.toggle));
    });

    testWidgets('F3 进度拖动跨刻度发 selection', (WidgetTester tester) async {
      await tester.pumpWidget(
        _host(_bar(duration: const Duration(seconds: 100))),
      );
      final Offset start = tester.getCenter(find.byType(RefProgressBar));
      await tester.dragFrom(start, const Offset(150, 0));
      await tester.pump(const Duration(milliseconds: 400));
      expect(fake.levels, contains(ExpressiveHapticLevel.selection));
    });
  });

  group('G 源码守卫', () {
    String read(String path) => File(path).readAsStringSync();

    test('G1 HUD 不再自造私有按钮组件', () {
      final String stage =
          read('lib/ui/player/stage_v2/ref_player_stage.dart');
      expect(stage.contains('_IconButton('), isFalse);
      expect(stage.contains('_AspectPill('), isFalse);
      expect(stage.contains('_PlayPauseMorph('), isFalse);
      expect(stage.contains('_RoundedClipper'), isFalse);
      expect(stage.contains('PlayerHudIconButton('), isTrue);
      expect(stage.contains('PlayerPlayButton('), isTrue);
      expect(stage.contains('PlayerAspectPill('), isTrue);
    });

    test('G2 HUD 不写裸色值 / 裸尺寸（一律走 Token）', () {
      final String stage = read('lib/ui/player/stage_v2/ref_player_stage.dart');
      // 控制层颜色只允许出现在「背景/蒙层」两处（不属于控件材质），
      // 控件前景/表面/次要文字必须全部走 Token。
      for (final String raw in <String>[
        '0xF2FFFFFF',
        '0xB3FFFFFF',
        '0x33FFFFFF',
        '0x24FFFFFF',
        '0x1AFFFFFF',
      ]) {
        expect(stage.contains(raw), isFalse, reason: raw);
      }
      expect(RegExp(r'fontSize:\s*\d').hasMatch(stage), isFalse);
      expect(stage.contains('PlayerHudTokens'), isTrue);

      final String bar = read('lib/ui/player/stage_v2/ref_progress.dart');
      expect(RegExp(r'Color\(0x').hasMatch(bar), isFalse);
      expect(bar.contains('height: 28'), isFalse);
      expect(bar.contains('PlayerHudTokens.progressHitHeight'), isTrue);
      expect(bar.contains('PlayerHudTokens.progressTrack'), isTrue);
      expect(bar.contains('PlayerHudTokens.progressBuffered'), isTrue);
    });

    test('G3 进度条仍按「缓冲更远才画」的真实数据规则', () {
      final String bar = read('lib/ui/player/stage_v2/ref_progress.dart');
      expect(bar.contains('bw > fw + 0.5'), isTrue);
      expect(bar.contains('bufferedFraction'), isTrue);
    });

    test('G4 面板层未被本阶段触碰（无 HUD 依赖）', () {
      final Directory dir = Directory('lib/ui/player/panels');
      for (final FileSystemEntity f in dir.listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) {
          continue;
        }
        final String src = f.readAsStringSync();
        expect(src.contains('ref_hud_tokens'), isFalse, reason: f.path);
        expect(src.contains('ref_hud_buttons'), isFalse, reason: f.path);
      }
    });

    test('G5 锁定真值表仍在（可见 ∧ 未锁 才显示分区）', () {
      final String stage =
          read('lib/ui/player/stage_v2/ref_player_stage.dart');
      expect(stage.contains('RefHudChrome'), isTrue);
      expect(stage.contains('chrome.topBar'), isTrue);
      expect(stage.contains('chrome.transport'), isTrue);
      expect(stage.contains('chrome.progress'), isTrue);
      expect(stage.contains('chrome.lockHint'), isTrue);
      expect(stage.contains('chrome.bottomExtras'), isTrue);
      expect(stage.contains('safe.top'), isTrue);
    });
  });
}

/// 当前控件被裁出来的轮廓周长：形状不同则周长不同，用它断言「形状真的换了」，
/// 比截图比对稳定，也不依赖某个具体裁切实现。
double _clipPerimeter(WidgetTester tester) {
  final ClipPath clip = tester.widget<ClipPath>(find.byType(ClipPath).first);
  final Path path = clip.clipper!.getClip(
    const Size(
      PlayerHudTokens.primaryVisualSize,
      PlayerHudTokens.primaryVisualSize,
    ),
  );
  double total = 0;
  for (final PathMetric metric in path.computeMetrics()) {
    total += metric.length;
  }
  return total;
}

/// 形状本身的周长，作为期望值。
double _shapePerimeter(ExpressivePolygon shape) {
  final Path path = ExpressiveShapes.scaledPath(
    shape,
    const Size(
      PlayerHudTokens.primaryVisualSize,
      PlayerHudTokens.primaryVisualSize,
    ),
  );
  double total = 0;
  for (final PathMetric metric in path.computeMetrics()) {
    total += metric.length;
  }
  return total;
}


/// 深色宿主：HUD 只在深色控制层上成立，测试固定用深色主题。
Widget _host(Widget child, {bool disableAnimations = false}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      colorSchemeSeed: const Color(0xFF7AD7C2),
    ),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Scaffold(body: Center(child: child)),
    ),
  );
}

Widget _bar({
  Duration position = Duration.zero,
  Duration duration = const Duration(seconds: 100),
  Duration buffered = Duration.zero,
  Duration? preview,
  bool enabled = true,
  ValueChanged<Duration>? onSeek,
  ValueChanged<bool>? onDraggingChanged,
  ValueChanged<Duration?>? onPreviewChanged,
}) {
  return SizedBox(
    width: 300,
    child: RefProgressBar(
      position: position,
      duration: duration,
      buffered: buffered,
      preview: preview,
      enabled: enabled,
      palette: PlayerPalette.white,
      onSeek: onSeek ?? (Duration _) {},
      onDraggingChanged: onDraggingChanged,
      onPreviewChanged: onPreviewChanged,
    ),
  );
}

/// 触觉注入实现：只记录**分级语义**，不模拟振幅。
class _FakeHaptics implements ExpressiveHapticsPlatform {
  final List<ExpressiveHapticLevel> levels = <ExpressiveHapticLevel>[];

  @override
  Future<HapticsCapability> capability() async => const HapticsCapability(
        hasVibrator: true,
        systemHapticsEnabled: true,
        source: 'test',
      );

  @override
  Future<bool> perform(ExpressiveHapticLevel level) async {
    levels.add(level);
    return true;
  }
}
