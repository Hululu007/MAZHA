import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/ui/expressive/expressive_haptics.dart';
import 'package:m3_catvod/ui/liquid_glass.dart';
import 'package:m3_catvod/ui/player/controller/player_level_gesture.dart';
import 'package:m3_catvod/ui/player/controller/screen_brightness.dart';
import 'package:m3_catvod/ui/player/controller/system_volume.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_hud_tokens.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_level_slider.dart';
import 'package:m3_catvod/ui/player/stage_v2/ref_progress.dart';

const MethodChannel _brightnessChannel = MethodChannel(
  'github.com/aaassseee/screen_brightness',
);
const MethodChannel _volumeMethodChannel = MethodChannel(
  'com.yosemiteyss.flutter_volume_controller/method',
);
const MethodChannel _volumeEventChannel = MethodChannel(
  'com.yosemiteyss.flutter_volume_controller/event',
);

TestDefaultBinaryMessenger get _messenger =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

List<MethodCall> _brightnessCalls = <MethodCall>[];
List<MethodCall> _volumeCalls = <MethodCall>[];
Completer<void>? _brightnessGate;
Completer<void>? _volumeGate;
Object? _brightnessGetValue = 0.42;
String? _volumeGetValue = '0.40';

Future<void> _emitVolumeEvent(String value) async {
  await _messenger.handlePlatformMessage(
    _volumeEventChannel.name,
    const StandardMethodCodec().encodeSuccessEnvelope(value),
    (ByteData? data) {},
  );
  await Future<void>.delayed(Duration.zero);
}

Widget _host(Widget child, {bool disableAnimations = false}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Material(
        color: Colors.transparent,
        child: LiquidGlassScope(
          enabled: false,
          quality: LiquidGlassQuality.standard,
          child: Center(child: child),
        ),
      ),
    ),
  );
}

PlayerProgressPainter _progressPainter(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((CustomPaint p) => p.painter)
    .whereType<PlayerProgressPainter>()
    .first;

PlayerLevelSliderPainter _levelPainter(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((CustomPaint p) => p.painter)
    .whereType<PlayerLevelSliderPainter>()
    .first;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    ExpressiveHaptics.resetForTest();
    _brightnessCalls = <MethodCall>[];
    _volumeCalls = <MethodCall>[];
    _brightnessGate = null;
    _volumeGate = null;
    _brightnessGetValue = 0.42;
    _volumeGetValue = '0.40';

    _messenger.setMockMethodCallHandler(_brightnessChannel, (
      MethodCall call,
    ) async {
      _brightnessCalls.add(call);
      switch (call.method) {
        case 'getApplicationScreenBrightness':
          return _brightnessGetValue;
        case 'setApplicationScreenBrightness':
          final Completer<void>? gate = _brightnessGate;
          if (gate != null) {
            await gate.future;
          }
          return null;
        default:
          return null;
      }
    });

    _messenger.setMockMethodCallHandler(_volumeMethodChannel, (
      MethodCall call,
    ) async {
      _volumeCalls.add(call);
      switch (call.method) {
        case 'getVolume':
          return _volumeGetValue;
        case 'setVolume':
          final Completer<void>? gate = _volumeGate;
          if (gate != null) {
            await gate.future;
          }
          return null;
        default:
          return null;
      }
    });

    // EventChannel 的 listen / cancel 也经同名 MethodChannel 发出。
    _messenger.setMockMethodCallHandler(_volumeEventChannel, (
      MethodCall call,
    ) async {
      _volumeCalls.add(call);
      return null;
    });
  });

  tearDown(() async {
    await ScreenBrightness.flush();
    try {
      FlutterVolumeController.removeListener();
    } catch (_) {
      // 无平台实现时忽略。
    }
    _messenger.setMockMethodCallHandler(_brightnessChannel, null);
    _messenger.setMockMethodCallHandler(_volumeMethodChannel, null);
    _messenger.setMockMethodCallHandler(_volumeEventChannel, null);
  });

  group('A PlayerLevelGesture 纯状态机', () {
    test('A1 归属只在 begin 按半屏决定，一次手势只有一个所有者', () {
      final PlayerLevelGesture g = PlayerLevelGesture();
      expect(g.active, isFalse);
      expect(
        g.begin(dx: 60, width: 400, value: 0.5),
        PlayerLevelKind.brightness,
      );
      expect(g.active, isTrue);
      final double before = g.value;
      g.update(100);
      // 状态机不接受新的位置输入，中途“滑过中线”没有切换路径。
      expect(g.kind, PlayerLevelKind.brightness);
      expect(g.value, greaterThan(before));
      g.end();
      expect(g.active, isFalse);
      expect(g.begin(dx: 340, width: 400, value: 0.2), PlayerLevelKind.volume);
      expect(g.kind, PlayerLevelKind.volume);
      g.end();
    });

    test('A2 300dp 对应满量程；亮度下限 0.01、音量下限 0.0，过冲被 clamp ±10', () {
      final PlayerLevelGesture g = PlayerLevelGesture();
      g.begin(dx: 10, width: 400, value: 0.5);
      final PlayerLevelStep up = g.update(150);
      expect(up.value, closeTo(1.0, 1e-9));
      expect(up.overscroll, closeTo(0, 1e-9));
      final PlayerLevelStep over = g.update(30);
      expect(over.value, 1.0);
      expect(over.overscroll, closeTo(PlayerHudTokens.levelOverscrollMax, 1e-9));
      g.end();

      g.begin(dx: 340, width: 400, value: 0.4);
      final PlayerLevelStep volumeFloor = g.update(-150);
      expect(volumeFloor.value, 0.0);
      expect(
        volumeFloor.overscroll,
        closeTo(-PlayerHudTokens.levelOverscrollMax, 1e-9),
      );
      g.end();

      g.begin(dx: 10, width: 400, value: 0.4);
      final PlayerLevelStep brightnessFloor = g.update(-150);
      expect(brightnessFloor.value, closeTo(0.01, 1e-9));
      expect(brightnessFloor.overscroll, lessThan(0));
      g.end();
    });

    test('A3 触达 100% / 0% 边界只触发一次，离开后再回来可再次触发', () {
      final PlayerLevelGesture g = PlayerLevelGesture();
      g.begin(dx: 10, width: 400, value: 0.9);
      final PlayerLevelStep hitTop = g.update(60); // 0.9 + 0.2 → 1.0
      expect(hitTop.value, 1.0);
      expect(hitTop.boundaryHaptic, isTrue);
      expect(g.update(30).boundaryHaptic, isFalse);
      expect(g.update(-30).value, closeTo(0.9, 1e-9));
      g.end();

      g.begin(dx: 340, width: 400, value: 0.1);
      final PlayerLevelStep hitBottom = g.update(-60); // 0.1 - 0.2 → 0.0
      expect(hitBottom.value, 0.0);
      expect(hitBottom.boundaryHaptic, isTrue);
      expect(g.update(-30).boundaryHaptic, isFalse);
      g.update(30); // 回到区间内部
      expect(g.update(-30).boundaryHaptic, isTrue, reason: '离开边界后再次到达应重新提示');
      g.end();
    });

    test('A4 未 begin 时 update 不改变值；end 清理过冲与边界', () {
      final PlayerLevelGesture g = PlayerLevelGesture();
      final PlayerLevelStep idle = g.update(120);
      expect(idle.value, 0);
      expect(idle.overscroll, 0);
      expect(idle.boundaryHaptic, isFalse);

      g.begin(dx: 340, width: 400, value: 0.9);
      final PlayerLevelStep over = g.update(90);
      expect(over.overscroll, greaterThan(0));
      g.end();
      expect(g.overscroll, 0);
      expect(g.kind, isNull);
      // update(90) 从 0.9 推过 1.0，值停在 1.0（过冲只留在 overscroll 里，end 后归零）。
      expect(g.value, 1.0);
    });

    test('A5 begin 对越界初值先钳制（亮度 0.01..1 / 音量 0..1）', () {
      final PlayerLevelGesture g = PlayerLevelGesture();
      g.begin(dx: 10, width: 400, value: 9.0);
      expect(g.value, 1.0);
      g.begin(dx: 10, width: 400, value: -3.0);
      expect(g.value, 0.01);
      g.begin(dx: 340, width: 400, value: -3.0);
      expect(g.value, 0.0);
      g.end();
    });
  });

  group('B 屏幕亮度（screen_brightness 插件通道）', () {
    test('B1 读取真实 application 亮度；平台失败返回 null 不伪造', () async {
      expect(await ScreenBrightness.read(), closeTo(0.42, 1e-9));
      expect(
        _brightnessCalls.last.method,
        'getApplicationScreenBrightness',
      );

      _messenger.setMockMethodCallHandler(_brightnessChannel, (
        MethodCall call,
      ) async {
        throw PlatformException(code: '-10', message: 'no activity');
      });
      expect(await ScreenBrightness.read(), isNull);

      _messenger.setMockMethodCallHandler(_brightnessChannel, (
        MethodCall call,
      ) async {
        return null; // getApplicationScreenBrightness 返回 null → 插件抛 -9
      });
      expect(await ScreenBrightness.read(), isNull);
    });

    test('B2 高频写入合并：同刻最多 1 次在飞 + 只保留最新待写值', () async {
      final int before = ScreenBrightness.writeCount;
      _brightnessGate = Completer<void>();
      await ScreenBrightness.set(0.10);
      await ScreenBrightness.set(0.20);
      await ScreenBrightness.set(0.30);
      await ScreenBrightness.set(0.40);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      List<MethodCall> sets() => _brightnessCalls
          .where((MethodCall c) => c.method == 'setApplicationScreenBrightness')
          .toList();

      expect(sets(), hasLength(1));
      expect(
        (sets().single.arguments as Map<Object?, Object?>)['brightness'],
        closeTo(0.10, 1e-9),
      );
      expect(ScreenBrightness.pending, isTrue);

      _brightnessGate!.complete();
      await ScreenBrightness.flush();

      expect(sets(), hasLength(2));
      expect(
        (sets().last.arguments as Map<Object?, Object?>)['brightness'],
        closeTo(0.40, 1e-9),
      );
      expect(ScreenBrightness.writeCount - before, 2);
      expect(ScreenBrightness.pending, isFalse);

      // 下限 0.01 钳制，避免把窗口设成全黑。
      await ScreenBrightness.set(-0.5);
      await ScreenBrightness.set(2.0);
      await ScreenBrightness.flush();
      expect(
        (sets().last.arguments as Map<Object?, Object?>)['brightness'],
        1.0,
      );
    });

    test('B3 restore：先等写入落盘，再取消窗口覆盖', () async {
      await ScreenBrightness.set(0.5);
      await ScreenBrightness.restore();
      final List<String> methods = _brightnessCalls
          .map((MethodCall c) => c.method)
          .toList();
      expect(
        methods.where((m) => m == 'setApplicationScreenBrightness').length,
        1,
      );
      expect(methods.indexOf('resetApplicationScreenBrightness'), greaterThan(
        methods.indexOf('setApplicationScreenBrightness'),
      ));
    });
  });

  group('C 系统媒体音量（flutter_volume_controller 通道）', () {
    test('C1 attach：读真实音量 + 订阅外部变化', () async {
      final List<double> external = <double>[];
      final SystemVolumeController controller = SystemVolumeController(
        onExternalChange: external.add,
      );
      await controller.attach();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(controller.available, isTrue);
      expect(controller.value, closeTo(0.40, 1e-9));
      expect(
        _volumeCalls.any((MethodCall c) => c.method == 'listen'),
        isTrue,
      );
      // 重复 attach 是幂等的，不会重复读/重复订阅。
      final int getReads = _volumeCalls
          .where((MethodCall c) => c.method == 'getVolume')
          .length;
      await controller.attach();
      expect(
        _volumeCalls.where((MethodCall c) => c.method == 'getVolume').length,
        getReads,
      );
      expect(external, isEmpty);
      await controller.dispose();
    });

    test('C2 高频写入合并：只保留最新值，平台读回保持一致', () async {
      final SystemVolumeController controller = SystemVolumeController();
      await controller.attach();
      _volumeGetValue = '0.40';
      final int before = controller.writeCount;
      _volumeGate = Completer<void>();
      controller.set(0.10);
      controller.set(0.20);
      controller.set(0.30);
      controller.set(0.40);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      List<MethodCall> sets() => _volumeCalls
          .where((MethodCall c) => c.method == 'setVolume')
          .toList();
      expect(sets(), hasLength(1));
      expect(
        (sets().single.arguments as Map<Object?, Object?>)['volume'],
        closeTo(0.10, 1e-9),
      );
      expect(controller.value, closeTo(0.40, 1e-9), reason: '本地值即时跟随最新手势');

      _volumeGate!.complete();
      await controller.flush();
      expect(sets(), hasLength(2));
      expect(
        (sets().last.arguments as Map<Object?, Object?>)['volume'],
        closeTo(0.40, 1e-9),
      );
      expect(controller.writeCount - before, 2);

      _volumeGetValue = '0.375';
      expect(await controller.refresh(), closeTo(0.375, 1e-9));
      expect(controller.value, closeTo(0.375, 1e-9));
      await controller.dispose();
    });

    test('C3 物理键等外部音量事件回传，重复值不重复回调', () async {
      final List<double> external = <double>[];
      final SystemVolumeController controller = SystemVolumeController(
        onExternalChange: external.add,
      );
      await controller.attach();
      await Future<void>.delayed(const Duration(milliseconds: 10));

      await _emitVolumeEvent('0.75');
      expect(external, hasLength(1));
      expect(external.single, closeTo(0.75, 1e-9));
      expect(controller.value, closeTo(0.75, 1e-9));

      await _emitVolumeEvent('0.75');
      expect(external, hasLength(1), reason: '与当前值相同的变化不应重复回调');

      await _emitVolumeEvent('1.4');
      expect(external.last, 1.0, reason: '外部事件也需钳制到 0..1');
      await controller.dispose();
    });

    test('C4 dispose：取消监听并拒绝后续写入', () async {
      final SystemVolumeController controller = SystemVolumeController();
      await controller.attach();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await controller.dispose();

      expect(
        _volumeCalls.any((MethodCall c) => c.method == 'cancel'),
        isTrue,
      );
      final int setsBefore = _volumeCalls
          .where((MethodCall c) => c.method == 'setVolume')
          .length;
      controller.set(0.6);
      await controller.flush();
      expect(
        _volumeCalls.where((MethodCall c) => c.method == 'setVolume').length,
        setsBefore,
      );
      await controller.dispose(); // 幂等
    });

    test('C5 平台缺失（getVolume 返回 null）：available=false 且不挂监听', () async {
      _volumeGetValue = null;
      _messenger.setMockMethodCallHandler(_volumeMethodChannel, (
        MethodCall call,
      ) async {
        _volumeCalls.add(call);
        return null;
      });
      final SystemVolumeController controller = SystemVolumeController();
      await controller.attach();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(controller.available, isFalse);
      expect(controller.value, isNull);
      expect(
        _volumeCalls.any((MethodCall c) => c.method == 'listen'),
        isFalse,
      );
      // 平台不可用时只更新本地值；不伪造百分比由 UI 层按 null 处理。
      controller.set(0.8);
      expect(controller.value, 0.8);
      await controller.dispose();
    });
  });

  group('D RefProgressBar（M3 Ticked Progress）新交互语义', () {
    Widget bar({
      required List<Duration> seeks,
      List<bool>? drags,
      List<Duration?>? previews,
      bool enabled = true,
      List<Duration> stops = const <Duration>[],
    }) {
      return _host(
        SizedBox(
          width: 400,
          child: RefProgressBar(
            position: const Duration(seconds: 10),
            duration: const Duration(seconds: 100),
            enabled: enabled,
            stops: stops,
            onSeek: seeks.add,
            onDraggingChanged: drags?.add,
            onPreviewChanged: previews?.add,
          ),
        ),
      );
    }

    testWidgets('D1 点击：onTapUp 单次 Seek，不触发 dragging/preview', (
      WidgetTester tester,
    ) async {
      final List<Duration> seeks = <Duration>[];
      final List<bool> drags = <bool>[];
      final List<Duration?> previews = <Duration?>[];
      await tester.pumpWidget(
        bar(seeks: seeks, drags: drags, previews: previews),
      );
      final Offset origin = tester.getTopLeft(find.byType(RefProgressBar));
      await tester.tapAt(origin + const Offset(200, 28));
      await tester.pump();
      expect(seeks, hasLength(1));
      expect(seeks.single.inSeconds, 50);
      expect(drags, isEmpty);
      expect(previews, isEmpty);
    });

    testWidgets('D2 拖动：只预览不 Seek，松手一次 Seek 并以 preview(null) 收尾', (
      WidgetTester tester,
    ) async {
      final List<Duration> seeks = <Duration>[];
      final List<bool> drags = <bool>[];
      final List<Duration?> previews = <Duration?>[];
      await tester.pumpWidget(
        bar(seeks: seeks, drags: drags, previews: previews),
      );
      final Offset origin = tester.getTopLeft(find.byType(RefProgressBar));
      final TestGesture g = await tester.startGesture(
        origin + const Offset(100, 28),
      );
      await tester.pump();
      await g.moveBy(const Offset(60, 0));
      await tester.pump();
      await g.moveBy(const Offset(60, 0));
      await tester.pump();
      expect(seeks, isEmpty, reason: '拖动期间不得提交 Seek');
      expect(drags, <bool>[true]);
      expect(previews.length, greaterThanOrEqualTo(2));
      expect(previews.last, isNotNull);

      await g.up();
      await tester.pumpAndSettle();
      expect(drags, <bool>[true, false]);
      expect(previews.last, isNull);
      expect(seeks, hasLength(1));
      expect(seeks.single, greaterThan(Duration.zero));
      expect(
        seeks.single,
        lessThanOrEqualTo(const Duration(seconds: 100)),
      );
    });

    testWidgets('D3 拖动取消（cancel）：不提交 Seek', (WidgetTester tester) async {
      final List<Duration> seeks = <Duration>[];
      final List<bool> drags = <bool>[];
      final List<Duration?> previews = <Duration?>[];
      await tester.pumpWidget(
        bar(seeks: seeks, drags: drags, previews: previews),
      );
      final Offset origin = tester.getTopLeft(find.byType(RefProgressBar));
      final TestGesture g = await tester.startGesture(
        origin + const Offset(100, 28),
      );
      await tester.pump();
      await g.moveBy(const Offset(80, 0));
      await tester.pump();
      expect(_progressPainter(tester).bubbleVisible, isTrue);
      // 已接受的拖动被系统打断时，Flutter 的 DragGestureRecognizer 走的是
      // onHorizontalDragEnd（_checkEnd），不是 onCancel；这里直接触发 widget 的
      // cancel 回调，验证 _end(commit:false) 分支不会提交 Seek。
      final GestureDetector detector = tester.widget<GestureDetector>(
        find
            .descendant(
              of: find.byType(RefProgressBar),
              matching: find.byType(GestureDetector),
            )
            .first,
      );
      detector.onHorizontalDragCancel?.call();
      await tester.pump();
      expect(seeks, isEmpty);
      expect(drags, <bool>[true, false]);
      expect(previews.last, isNull);
      expect(_progressPainter(tester).bubbleVisible, isFalse);
      // 之后底层手势结束（onEnd）时 _dragging 已为 false，不应再 Seek。
      await g.cancel();
      await tester.pumpAndSettle();
      expect(seeks, isEmpty);
      expect(drags, <bool>[true, false]);
    });

    testWidgets('D4 拖动中变为 disabled：收尾但不提交 Seek，气泡消失', (
      WidgetTester tester,
    ) async {
      bool enabled = true;
      late StateSetter setHostState;
      final List<Duration> seeks = <Duration>[];
      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) {
              setHostState = setState;
              return SizedBox(
                width: 400,
                child: RefProgressBar(
                  position: const Duration(seconds: 10),
                  duration: const Duration(seconds: 100),
                  enabled: enabled,
                  onSeek: seeks.add,
                ),
              );
            },
          ),
        ),
      );
      final Offset origin = tester.getTopLeft(find.byType(RefProgressBar));
      final TestGesture g = await tester.startGesture(
        origin + const Offset(100, 28),
      );
      await tester.pump();
      await g.moveBy(const Offset(80, 0));
      await tester.pump();
      expect(_progressPainter(tester).bubbleVisible, isTrue);

      setHostState(() => enabled = false);
      await tester.pump();
      expect(_progressPainter(tester).bubbleVisible, isFalse);

      await g.up();
      await tester.pumpAndSettle();
      expect(seeks, isEmpty);
    });

    testWidgets('D5 气泡常驻数据但仅拖动可见；颜色取自 ColorScheme 角色', (
      WidgetTester tester,
    ) async {
      final List<Duration> seeks = <Duration>[];
      await tester.pumpWidget(
        bar(seeks: seeks, stops: const <Duration>[Duration(seconds: 30)]),
      );
      final BuildContext ctx = tester.element(find.byType(RefProgressBar));
      final ColorScheme scheme = Theme.of(ctx).colorScheme;

      PlayerProgressPainter p() => _progressPainter(tester);
      expect(p().bubbleVisible, isFalse);
      expect(p().bubbleLabel, '00:10');
      expect(p().bubbleFill, PlayerHudTokens.bubbleFill(scheme));
      expect(p().bubbleForeground, PlayerHudTokens.bubbleForeground(scheme));
      expect(p().stopPlayedColor, PlayerHudTokens.stopMarkPlayed(scheme));
      expect(p().stopColor, PlayerHudTokens.stopMark(scheme));
      expect(p().stops, <double>[0.3]);

      final Offset center = tester.getCenter(find.byType(RefProgressBar));
      final TestGesture g = await tester.startGesture(
        center + const Offset(-30, 0),
      );
      await tester.pump();
      await g.moveBy(const Offset(80, 0));
      await tester.pump();
      expect(p().bubbleVisible, isTrue);
      expect(p().bubbleLabel, isNot('00:10'));
      expect(p().bubbleLabel, matches(RegExp(r'^\d+:\d{2}$')));

      await g.up();
      await tester.pumpAndSettle();
      expect(p().bubbleVisible, isFalse);
    });

    testWidgets('D6 禁用态：点击不 Seek；没有时长的媒体不 Seek', (
      WidgetTester tester,
    ) async {
      final List<Duration> seeks = <Duration>[];
      await tester.pumpWidget(bar(seeks: seeks, enabled: false));
      final Offset origin = tester.getTopLeft(find.byType(RefProgressBar));
      await tester.tapAt(origin + const Offset(200, 28));
      await tester.pump();
      expect(seeks, isEmpty);

      final List<Duration> zeroSeeks = <Duration>[];
      await tester.pumpWidget(
        _host(
          SizedBox(
            width: 400,
            child: RefProgressBar(
              position: Duration.zero,
              duration: Duration.zero,
              onSeek: zeroSeeks.add,
            ),
          ),
        ),
      );
      final Offset origin2 = tester.getTopLeft(find.byType(RefProgressBar));
      await tester.tapAt(origin2 + const Offset(100, 28));
      await tester.pump();
      expect(zeroSeeks, isEmpty);
    });
  });

  group('E PlayerLevelSlider（Vertical Gapped）拖动反馈', () {
    testWidgets('E1 拖动时百分比气泡可见、过冲位移被钳制，静态字段交给 painter', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const PlayerLevelSlider(
            kind: PlayerLevelKind.brightness,
            value: 0.42,
            dragging: true,
            overscroll: 30,
          ),
        ),
      );
      expect(find.text('42%'), findsOneWidget);
      expect(find.bySemanticsLabel('屏幕亮度 42%'), findsOneWidget);

      final PlayerLevelSliderPainter p = _levelPainter(tester);
      expect(p.dragging, isTrue);
      expect(p.overscroll, PlayerHudTokens.levelOverscrollMax);
      expect(p.value, closeTo(0.42, 1e-9));

      final AnimatedOpacity op = tester
          .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
          .first;
      expect(op.opacity, 1.0);
    });

    testWidgets('E2 非拖动：气泡透明度 0（常驻树，不闪现），overscroll 归零', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const PlayerLevelSlider(
            kind: PlayerLevelKind.volume,
            value: 0.3,
          ),
        ),
      );
      expect(find.text('30%'), findsOneWidget);
      final AnimatedOpacity op = tester
          .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
          .first;
      expect(op.opacity, 0.0);
      final PlayerLevelSliderPainter p = _levelPainter(tester);
      expect(p.dragging, isFalse);
      expect(p.overscroll, 0);
      expect(p.value, closeTo(0.3, 1e-9));
    });

    testWidgets('E2b 负向过冲同样被钳制到 -levelOverscrollMax', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const PlayerLevelSlider(
            kind: PlayerLevelKind.volume,
            value: 0.0,
            dragging: true,
            overscroll: -30,
          ),
        ),
      );
      expect(
        _levelPainter(tester).overscroll,
        -PlayerHudTokens.levelOverscrollMax,
      );
    });

    testWidgets('E3 Reduce Motion：气泡动效时长归零（不设假动画）', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const PlayerLevelSlider(
            kind: PlayerLevelKind.brightness,
            value: 0.5,
            dragging: true,
          ),
          disableAnimations: true,
        ),
      );
      final AnimatedOpacity op = tester
          .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
          .first;
      expect(op.duration, Duration.zero);
    });
  });
}
