import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/playback_recovery.dart';
import 'package:m3_catvod/catvod/spider_interaction_wait.dart';
import 'package:m3_catvod/providers/catvod_providers.dart';

void main() {
  group('SpiderInteractionStatus', () {
    test('从原生脱敏状态映射，支持 webFlows 与 dialog 两种活动来源', () {
      final SpiderInteractionStatus web = SpiderInteractionStatus.fromNative(
        <String, Object?>{'dialogs': 0, 'webFlows': 1, 'interaction': true},
      );
      expect(web.active, isTrue);
      expect(web.hasQrcode, isFalse);
      expect(web.sessionId, '');

      final SpiderInteractionStatus dialog = SpiderInteractionStatus.fromNative(
        <String, Object?>{
          'dialogs': 1,
          'dialogId': 'dialog-1',
          'hasQrcode': true,
          'busy': false,
        },
      );
      expect(dialog.active, isTrue);
      expect(dialog.hasQrcode, isTrue);
      expect(dialog.sessionId, 'dialog-1');
      expect(dialog.sameAs(dialog), isTrue);
      expect(
        dialog.sameAs(
          const SpiderInteractionStatus(
            active: true,
            hasQrcode: false,
            busy: false,
            sessionId: 'dialog-1',
          ),
        ),
        isFalse,
      );
    });
  });

  group('awaitWithSpiderInteractions', () {
    test('交互期间延长普通超时，交互关闭后恢复并按结果完成', () async {
      final Completer<String> result = Completer<String>();
      final List<SpiderInteractionStatus> seen = <SpiderInteractionStatus>[];
      bool active = true;
      bool timedOut = false;
      final Future<String> wrapped = awaitWithSpiderInteractions<String>(
        future: result.future,
        readStatus: () async => <String, Object?>{
          'interaction': active,
          'dialogs': active ? 1 : 0,
          'hasQrcode': true,
          'dialogId': 'dialog-1',
        },
        onStatus: seen.add,
        onTimeout: (_) => timedOut = true,
        normalTimeout: const Duration(milliseconds: 250),
        interactionTimeout: const Duration(milliseconds: 1000),
        pollInterval: const Duration(milliseconds: 10),
      );

      // 超过普通预算后仍保持交互，不能被普通超时误杀。
      await Future<void>.delayed(const Duration(milliseconds: 350));
      expect(timedOut, isFalse);

      active = false;
      // 留出一次以上轮询确认交互已关闭；此时剩余普通预算足够结果完成。
      await Future<void>.delayed(const Duration(milliseconds: 60));
      result.complete('ok');
      expect(await wrapped, 'ok');
      expect(timedOut, isFalse);
      expect(seen.first.active, isTrue);
      expect(
        seen.any((SpiderInteractionStatus status) => !status.active),
        isTrue,
      );
    });

    test('交互持续超时会调用 onTimeout 并以 TimeoutException 失败', () async {
      final Completer<String> result = Completer<String>();
      bool timedOut = false;
      final Future<String> wrapped = awaitWithSpiderInteractions<String>(
        future: result.future,
        readStatus: () async => <String, Object?>{
          'interaction': true,
          'dialogs': 1,
          'dialogId': 'dialog-1',
        },
        onStatus: (_) {},
        onTimeout: (String code) {
          timedOut = code == 'timeout';
        },
        normalTimeout: const Duration(milliseconds: 15),
        interactionTimeout: const Duration(milliseconds: 35),
        pollInterval: const Duration(milliseconds: 5),
      );

      await expectLater(wrapped, throwsA(isA<TimeoutException>()));
      expect(timedOut, isTrue);
    });

    test('状态通道异常不会改变正常解析结果', () async {
      final Completer<String> result = Completer<String>();
      final List<SpiderInteractionStatus> seen = <SpiderInteractionStatus>[];
      final Future<String> wrapped = awaitWithSpiderInteractions<String>(
        future: result.future,
        readStatus: () async => throw StateError('status channel down'),
        onStatus: seen.add,
        onTimeout: (_) {},
        normalTimeout: const Duration(milliseconds: 80),
        pollInterval: const Duration(milliseconds: 10),
      );

      await Future<void>.delayed(const Duration(milliseconds: 15));
      result.complete('plain');
      expect(await wrapped, 'plain');
      expect(seen, isEmpty);
    });
  });

  group('PlaybackRecoveryNotifier spider 交互', () {
    const PlayerQuery query = (
      siteKey: 'source',
      flag: 'flag',
      id: 'vod-1',
      forceProxy: false,
    );
    const PlayerQuery other = (
      siteKey: 'source',
      flag: 'flag',
      id: 'vod-2',
      forceProxy: false,
    );

    test('QR/等待用户/处理中映射到等待态，并只在交互恢复时进入 resuming', () {
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      final PlaybackRecoveryNotifier recovery = container.read(
        playbackRecoveryProvider.notifier,
      );

      recovery.beginLoading(query);
      recovery.markSpiderInteraction(
        query,
        active: true,
        hasQrcode: true,
        busy: false,
        sessionId: 'dialog-1',
      );
      expect(recovery.machine.state, PlaybackRecoveryState.waitingQr);
      expect(recovery.machine.kind, PlaybackAttemptKind.spiderInteraction);
      expect(recovery.machine.interactionSessionId, 'dialog-1');

      recovery.markSpiderInteraction(
        query,
        active: true,
        hasQrcode: false,
        busy: true,
        sessionId: 'dialog-1',
      );
      expect(recovery.machine.state, PlaybackRecoveryState.interactionPending);

      recovery.markSpiderInteraction(
        query,
        active: false,
        hasQrcode: false,
        busy: false,
      );
      expect(recovery.machine.state, PlaybackRecoveryState.resuming);
      expect(recovery.machine.snapshot()['state'], 'resuming');
      recovery.markPlayable(query);
      expect(recovery.machine.state, PlaybackRecoveryState.playable);
    });

    test('其他请求或官方网盘授权等待不能被 finishSpiderInteraction 提前恢复', () {
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      final PlaybackRecoveryNotifier recovery = container.read(
        playbackRecoveryProvider.notifier,
      );

      recovery.beginLoading(query);
      recovery.markSpiderInteraction(
        query,
        active: true,
        hasQrcode: false,
        busy: false,
        sessionId: 'dialog-1',
      );
      expect(recovery.machine.state, PlaybackRecoveryState.waitingUserConfirm);
      recovery.finishSpiderInteraction(other);
      expect(recovery.machine.state, PlaybackRecoveryState.waitingUserConfirm);

      recovery.markSpiderInteraction(
        query,
        active: false,
        hasQrcode: false,
        busy: false,
      );
      expect(recovery.machine.state, PlaybackRecoveryState.resuming);
      recovery.pauseOfficialPanAuth(query);
      expect(recovery.machine.state, PlaybackRecoveryState.waitingAuth);
      recovery.finishSpiderInteraction(query);
      expect(recovery.machine.state, PlaybackRecoveryState.waitingAuth);
    });
  });
}
