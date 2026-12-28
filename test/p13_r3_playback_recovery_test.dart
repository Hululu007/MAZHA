import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/pan_provider.dart';
import 'package:m3_catvod/catvod/pending_playback.dart';
import 'package:m3_catvod/catvod/playback_recovery.dart';

void main() {
  group('PlaybackRecoveryMachine', () {
    test('加载 → 授权 → 二维码 → 恢复 → 解析 → 可播', () {
      final PlaybackRecoveryMachine m = PlaybackRecoveryMachine();
      const String key = '玩偶|优汐智1|id-1';

      expect(m.beginLoading(key), isTrue);
      expect(m.state, PlaybackRecoveryState.loading);

      expect(
        m.pauseForInteraction(
          key,
          PlaybackRecoveryState.waitingAuth,
          kind: PlaybackAttemptKind.officialPanAuth,
          interactionSessionId: 'session-1',
          jobId: 'job-1',
          code: 'auth_required',
        ),
        isTrue,
      );
      expect(m.state, PlaybackRecoveryState.waitingAuth);
      expect(m.kind, PlaybackAttemptKind.officialPanAuth);
      expect(m.interactionSessionId, 'session-1');
      expect(m.jobId, 'job-1');

      expect(
        m.pauseForInteraction(
          key,
          PlaybackRecoveryState.waitingQr,
          kind: PlaybackAttemptKind.officialPanAuth,
        ),
        isTrue,
      );
      expect(m.state, PlaybackRecoveryState.waitingQr);
      expect(m.interactionSessionId, 'session-1');
      expect(m.jobId, 'job-1');

      expect(m.beginResume(key), isTrue);
      expect(m.state, PlaybackRecoveryState.resuming);
      expect(m.beginLoading(key), isTrue);
      expect(m.state, PlaybackRecoveryState.resolving);
      expect(m.markPlayable(key), isTrue);
      expect(m.state, PlaybackRecoveryState.playable);

      final Map<String, Object?> snapshot = m.snapshot();
      expect(snapshot['state'], 'playable');
      expect(snapshot.keys.toSet(), <String>{
        'state',
        'request',
        'kind',
        'interaction_session',
        'job_id',
        'code',
        'revision',
      });
    });

    test('等待交互时不允许被新加载覆盖，也不允许跳过恢复直接可播', () {
      final PlaybackRecoveryMachine m = PlaybackRecoveryMachine();
      m.beginLoading('a');
      m.pauseForInteraction(
        'a',
        PlaybackRecoveryState.interactionPending,
        kind: PlaybackAttemptKind.spiderInteraction,
      );

      expect(m.beginLoading('a'), isFalse);
      expect(m.beginLoading('b'), isFalse);
      expect(m.markPlayable('a'), isFalse);
      expect(m.markPlayable('b'), isFalse);
      expect(m.state, PlaybackRecoveryState.interactionPending);
      expect(m.kind, PlaybackAttemptKind.spiderInteraction);
    });

    test('取消后不自动恢复；新的显示请求仍需显式 beginLoading', () {
      final PlaybackRecoveryMachine m = PlaybackRecoveryMachine();
      m.beginLoading('a');
      expect(m.cancel('a'), isTrue);
      expect(m.state, PlaybackRecoveryState.cancelled);
      expect(m.beginResume('a'), isFalse);
      expect(
        m.pauseForInteraction(
          'a',
          PlaybackRecoveryState.waitingQr,
          kind: PlaybackAttemptKind.officialPanAuth,
        ),
        isFalse,
      );
      expect(m.beginLoading('a'), isTrue);
      expect(m.state, PlaybackRecoveryState.loading);
    });

    test('失败/过期保留原因，同请求可重新加载', () {
      final PlaybackRecoveryMachine m = PlaybackRecoveryMachine();
      m.beginLoading('a');
      expect(m.markFailed('a', code: 'empty_url'), isTrue);
      expect(m.state, PlaybackRecoveryState.failed);
      expect(m.lastCode, 'empty_url');
      expect(m.beginLoading('a'), isTrue);
      expect(m.markExpired('a'), isTrue);
      expect(m.state, PlaybackRecoveryState.expired);
      expect(m.lastCode, 'expired');
    });
  });

  group('PendingPlaybackContext 扩展恢复上下文', () {
    test('保留来源/参数/身份/交互标识，但 JSON 不输出 header 值', () {
      final PendingPlaybackStore store = PendingPlaybackStore();
      store.stash(
        siteKey: '优汐',
        flag: '优汐智1',
        id: 'id-1',
        provider: PanProvider.uc,
        lineName: '优汐智1',
        episodeName: '第1集',
        nowMs: 1000,
        sourceId: 'source-1',
        sourceName: '优汐搜搜',
        spiderInstanceId: 'spider-1',
        playbackParams: const <String, Object?>{'forceProxy': true},
        shareUrl: 'https://pan.quark.cn/s/abc',
        shareProtocol: 'https',
        providerIdentity: const <String, Object?>{'providerId': 'uc'},
        interactionSessionId: 'session-1',
        jobId: 'job-1',
        requestHeaders: const <String, String>{
          'Authorization': 'Bearer secret-value',
          'Referer': 'https://example.test/',
        },
        requestState: 'waiting_qr',
        attemptKind: PlaybackAttemptKind.officialPanAuth,
      );
      final PendingPlaybackContext ctx = store.current!;
      expect(ctx.effectiveSourceId, 'source-1');
      expect(ctx.sourceName, '优汐搜搜');
      expect(ctx.spiderInstanceId, 'spider-1');
      expect(ctx.playbackParams['forceProxy'], isTrue);
      expect(ctx.shareUrl, 'https://pan.quark.cn/s/abc');
      expect(ctx.shareProtocol, 'https');
      expect(ctx.providerIdentity['providerId'], 'uc');
      expect(ctx.interactionSessionId, 'session-1');
      expect(ctx.jobId, 'job-1');
      expect(ctx.requestState, 'waiting_qr');
      expect(ctx.attemptKind, PlaybackAttemptKind.officialPanAuth);
      expect(ctx.requestHeaders['Authorization'], 'Bearer secret-value');

      final Map<String, Object?> json = ctx.toJson();
      expect(json['source_id'], 'source-1');
      expect(json['header_names'], contains('Authorization'));
      expect(json['attempt_kind'], 'officialPanAuth');
      final String encoded = jsonEncode(json);
      expect(encoded, isNot(contains('Bearer secret-value')));
      expect(encoded, isNot(contains('secret-value')));
    });

    test('未给 sourceId 时回退 siteKey', () {
      final PendingPlaybackStore store = PendingPlaybackStore();
      store.stash(
        siteKey: '玩偶',
        flag: '夸父原2',
        id: 'id-2',
        provider: PanProvider.quark,
        nowMs: 1000,
      );
      expect(store.current!.effectiveSourceId, '玩偶');
      expect(store.current!.attemptKind, PlaybackAttemptKind.ordinaryDirect);
    });
  });
}
