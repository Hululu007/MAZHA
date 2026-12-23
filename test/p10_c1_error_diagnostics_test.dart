import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';
import 'package:m3_catvod/catvod/playback_error_diagnostics.dart';
import 'package:m3_catvod/catvod/playback_recovery.dart';
import 'package:m3_catvod/ui/player/controller/playback_error_bridge.dart';
import 'package:m3_catvod/ui/player/controller/player_facade.dart';

PlaybackErrorDiagnostics _diag(
  String raw, {
  PlaybackErrorNative? native,
  int? status,
  bool localProxy = false,
  String mediaType = 'hls',
}) {
  final PlaybackErrorNative? effectiveNative =
      native ??
      (status == null
          ? null
          : PlaybackErrorNative(
              available: true,
              hasError: true,
              httpStatusCode: status,
            ));
  return diagnosePlaybackError(
    rawMessage: raw,
    mediaType: mediaType,
    sourceType: localProxy ? 'localProxy' : 'remote',
    native: effectiveNative,
    localProxy: localProxy,
    stage: 'playback',
    occurredAt: DateTime.utc(2026, 12, 23, 1, 2, 3),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('P10-C1 诊断模型', () {
    test('原生真实 HTTP 状态优先并完整保留诊断字段', () {
      final PlaybackErrorDiagnostics d = _diag(
        'Source error',
        native: const PlaybackErrorNative(
          available: true,
          hasError: true,
          httpStatusCode: 404,
          errorCode: 'ERROR_CODE_IO_BAD_HTTP_STATUS',
          errorCodeNumeric: 2004,
          errorMessage: 'Response code: 404',
          requestStageHint: 'read',
          causes: <PlaybackErrorCause>[
            PlaybackErrorCause(
              className: 'androidx.media3.datasource.HttpDataSource.InvalidResponseCodeException',
              message: 'Response code: 404 https://cdn.example/secret.m3u8?token=abc',
            ),
          ],
        ),
        localProxy: true,
      );
      expect(d.category, PlaybackErrorCategory.http404);
      expect(d.httpStatusCode, 404);
      expect(d.errorSource, 'native_bridge');
      expect(d.requestStage, 'read');
      expect(d.mediaType, 'hls');
      expect(d.sourceType, 'localProxy');
      expect(d.isRetryable, isFalse);
      expect(d.occurredAt, DateTime.utc(2026, 12, 23, 1, 2, 3));
      expect(d.rawErrorCode, 'ERROR_CODE_IO_BAD_HTTP_STATUS');
      expect(d.toPlaybackFailure().kind, PlaybackFailureKind.notFound);
      expect(d.toPlaybackFailure().statusCode, 404);
      expect(d.displayText, contains('404'));
      expect(d.displayText, isNot(contains('secret')));
      expect(d.displayText, isNot(contains('token')));
    });

    test('没有原生桥时，异常文本里的 Response code 不被当成已验证状态码', () {
      for (final String text in <String>[
        'Response code: 401',
        'Response code: 403',
        'Response code: 404',
        'Response code: 408',
        'Response code: 429',
        'HTTP/1.1 500',
        'status code: 503',
        '第404集 播放结束',
      ]) {
        final PlaybackErrorDiagnostics d = _diag(text);
        expect(d.httpStatusCode, isNull, reason: text);
        expect(d.errorSource, 'exception_text', reason: text);
        expect(d.toPlaybackFailure().statusCode, isNull, reason: text);
      }
    });

    test('原生真实状态码映射 HTTP 分类与恢复类型', () {
      for (final (
            int status,
            PlaybackErrorCategory category,
            PlaybackFailureKind kind,
          )
          in <(int, PlaybackErrorCategory, PlaybackFailureKind)>[
            (
              401,
              PlaybackErrorCategory.http401,
              PlaybackFailureKind.unauthorized,
            ),
            (403, PlaybackErrorCategory.http403, PlaybackFailureKind.forbidden),
            (404, PlaybackErrorCategory.http404, PlaybackFailureKind.notFound),
            (408, PlaybackErrorCategory.http408, PlaybackFailureKind.timeout),
            (429, PlaybackErrorCategory.http429, PlaybackFailureKind.network),
            (410, PlaybackErrorCategory.http4xx, PlaybackFailureKind.gone),
            (
              416,
              PlaybackErrorCategory.http4xx,
              PlaybackFailureKind.rangeInvalid,
            ),
            (500, PlaybackErrorCategory.http5xx, PlaybackFailureKind.network),
            (503, PlaybackErrorCategory.http5xx, PlaybackFailureKind.network),
            (599, PlaybackErrorCategory.http5xx, PlaybackFailureKind.network),
          ]) {
        final PlaybackErrorDiagnostics d = _diag(
          'Source error',
          status: status,
        );
        expect(d.httpStatusCode, status, reason: 'status=$status');
        expect(d.errorCategory, category, reason: 'status=$status');
        expect(d.errorSource, 'native_bridge');
        expect(d.toPlaybackFailure().kind, kind, reason: 'status=$status');
        expect(d.toPlaybackFailure().statusCode, status);
      }
    });

    test('没有真实状态码时保持 null，不把 Source error 变成 HTTP 码', () {
      final PlaybackErrorDiagnostics d = _diag(
        'PlatformException(VideoError, Video player had error py: Source error)',
        native: const PlaybackErrorNative.unavailable('no_error'),
      );
      expect(d.category, PlaybackErrorCategory.unknown);
      expect(d.httpStatusCode, isNull);
      expect(d.errorSource, 'exception_text');
      expect(d.displayText, isNot(contains('Response code')));
      expect(d.isRetryable, isFalse);
      expect(d.toPlaybackFailure().kind, PlaybackFailureKind.unknown);

      final PlaybackErrorDiagnostics validOnly = _diag(
        'Response code: 999',
        native: const PlaybackErrorNative(
          available: true,
          hasError: true,
          httpStatusCode: 999,
        ),
      );
      expect(validOnly.httpStatusCode, isNull);
      expect(validOnly.toPlaybackFailure().statusCode, isNull);
      expect(validOnly.toPlaybackFailure().kind, PlaybackFailureKind.unknown);
    });

    test('409/422 等未单列 4xx 仍保留真实状态码并映射 unknown', () {
      final PlaybackErrorDiagnostics d = _diag('Source error', status: 418);
      expect(d.category, PlaybackErrorCategory.http4xx);
      expect(d.httpStatusCode, 418);
      expect(d.toPlaybackFailure().statusCode, 418);
      expect(d.toPlaybackFailure().kind, PlaybackFailureKind.unknown);
      expect(d.isRetryable, isFalse);
    });

    test('原生错误符号优先于泛化 Source error：超时/解析/解码/DRM', () {
      final List<(String, PlaybackErrorCategory, PlaybackFailureKind)> cases =
          <(String, PlaybackErrorCategory, PlaybackFailureKind)>[
            (
              'ERROR_CODE_IO_NETWORK_CONNECTION_TIMEOUT',
              PlaybackErrorCategory.timeout,
              PlaybackFailureKind.timeout,
            ),
            (
              'ERROR_CODE_PARSING_MANIFEST_MALFORMED',
              PlaybackErrorCategory.parse,
              PlaybackFailureKind.format,
            ),
            (
              'ERROR_CODE_DECODER_INIT_FAILED',
              PlaybackErrorCategory.decode,
              PlaybackFailureKind.decoder,
            ),
            (
              'ERROR_CODE_DRM_LICENSE_ERROR',
              PlaybackErrorCategory.drm,
              PlaybackFailureKind.format,
            ),
            (
              'ERROR_CODE_IO_FILE_NOT_FOUND',
              PlaybackErrorCategory.parse,
              PlaybackFailureKind.notFound,
            ),
          ];
      for (final (
            String code,
            PlaybackErrorCategory cat,
            PlaybackFailureKind kind,
          )
          in cases) {
        final PlaybackErrorDiagnostics d = _diag(
          'Source error',
          native: PlaybackErrorNative(
            available: true,
            hasError: true,
            errorCode: code,
          ),
        );
        expect(d.category, cat, reason: code);
        expect(d.toPlaybackFailure().kind, kind, reason: code);
        expect(d.httpStatusCode, isNull, reason: code);
      }
    });

    test('DNS / TLS / CONNECTION / TIMEOUT / PARSE / PROXY / DECODE / DRM', () {
      final PlaybackErrorDiagnostics dns = _diag(
        'java.net.UnknownHostException: Unable to resolve host cdn.invalid',
      );
      expect(dns.category, PlaybackErrorCategory.dns);
      expect(dns.isRetryable, isTrue);
      expect(dns.toPlaybackFailure().kind, PlaybackFailureKind.network);
      expect(dns.displayText, contains('DNS'));
      expect(dns.errorMessage, isNot(contains('https://')));
      expect(dns.errorMessage, isNot(contains('token=')));

      final PlaybackErrorDiagnostics tls = _diag(
        'javax.net.ssl.SSLHandshakeException: certificate verify failed',
      );
      expect(tls.category, PlaybackErrorCategory.tls);
      expect(tls.isRetryable, isFalse);
      expect(tls.toPlaybackFailure().kind, PlaybackFailureKind.tls);
      expect(tls.displayText, contains('TLS'));

      final PlaybackErrorDiagnostics conn = _diag(
        'java.net.ConnectException: Connection refused',
      );
      expect(conn.category, PlaybackErrorCategory.connection);
      expect(conn.toPlaybackFailure().kind, PlaybackFailureKind.network);

      final PlaybackErrorDiagnostics timeout = _diag(
        'java.net.SocketTimeoutException: read timed out',
      );
      expect(timeout.category, PlaybackErrorCategory.timeout);
      expect(timeout.toPlaybackFailure().kind, PlaybackFailureKind.timeout);

      final PlaybackErrorDiagnostics parse = _diag(
        'androidx.media3.exoplayer.source.UnrecognizedInputFormatException: '
        'Unsupported format',
      );
      expect(parse.category, PlaybackErrorCategory.parse);
      expect(parse.toPlaybackFailure().kind, PlaybackFailureKind.format);

      final PlaybackErrorDiagnostics decode = _diag(
        'MediaCodec decoder initialization failed',
      );
      expect(decode.category, PlaybackErrorCategory.decode);
      expect(decode.toPlaybackFailure().kind, PlaybackFailureKind.decoder);

      final PlaybackErrorDiagnostics drm = _diag(
        'DRM license error: ClearKey encrypted stream',
      );
      expect(drm.category, PlaybackErrorCategory.drm);
      expect(drm.toPlaybackFailure().kind, PlaybackFailureKind.format);

      final PlaybackErrorDiagnostics proxy = _diag(
        'java.net.ConnectException: Connection refused',
        localProxy: true,
      );
      expect(proxy.category, PlaybackErrorCategory.proxy);
      expect(proxy.isRetryable, isTrue);
      expect(proxy.toPlaybackFailure().kind, PlaybackFailureKind.proxy);
      expect(proxy.displayText, contains('代理'));

      final PlaybackErrorDiagnostics unknown = _diag('Source error');
      expect(unknown.category, PlaybackErrorCategory.unknown);
      expect(unknown.toPlaybackFailure().kind, PlaybackFailureKind.unknown);
    });

    test('旧符号 ERROR_CODE_IO_BAD_HTTP_STATUS 无真实码时不当成伪造状态', () {
      final PlaybackErrorDiagnostics d = _diag(
        'Source error',
        native: const PlaybackErrorNative(
          available: true,
          hasError: true,
          errorCode: 'ERROR_CODE_IO_BAD_HTTP_STATUS',
        ),
      );
      expect(d.httpStatusCode, isNull);
      expect(d.category, PlaybackErrorCategory.connection);
      expect(d.rawErrorCode, 'ERROR_CODE_IO_BAD_HTTP_STATUS');
    });

    test('错误文案脱敏：Cookie/Token/Authorization/URL 不进入诊断与日志载荷', () {
      final PlaybackErrorDiagnostics d = _diag(
        'Response code: 403 https://cdn.example/v.m3u8?token=TOPSECRET '
        'Cookie: sid=COOKIESECRET Authorization: Bearer BEARERSECRET',
        native: const PlaybackErrorNative(
          available: true,
          hasError: true,
          httpStatusCode: 403,
          errorMessage: 'Authorization: Bearer BEARERSECRET at https://cdn.example/v.m3u8?sign=SIG',
          causes: <PlaybackErrorCause>[
            PlaybackErrorCause(
              className: 'InvalidResponseCodeException',
              message: 'token=CAUSESECRET URL https://cdn.example/v?sign=SIG',
            ),
          ],
        ),
      );
      final String all = <String>[
        d.errorMessage,
        d.displayText,
        d.toDiagPayload().values.join(' '),
        for (final PlaybackErrorCause c in d.causes) c.message,
      ].join(' ');
      expect(all, isNot(contains('TOPSECRET')));
      expect(all, isNot(contains('COOKIESECRET')));
      expect(all, isNot(contains('BEARERSECRET')));
      expect(all, isNot(contains('CAUSESECRET')));
      expect(all, isNot(contains('https://')));
      expect(d.toDiagPayload().keys, contains('category'));
      expect(d.toDiagPayload()['category'], 'HTTP_403');
      expect(d.toDiagPayload()['http_status'], '403');
    });

    test('Native 通道映射与媒体类型标签', () {
      final PlaybackErrorNative n = PlaybackErrorNative.fromChannelMap(
        <Object?, Object?>{
          'available': true,
          'hasError': true,
          'httpStatusCode': 503,
          'errorCode': 'ERROR_CODE_IO_BAD_HTTP_STATUS',
          'errorCodeNumeric': 2004,
          'errorMessage': 'Response code: 503',
          'requestStageHint': 'open',
          'reason': '',
          'causes': <Object?>[
            <Object?, Object?>{'className': 'X', 'message': 'y'},
          ],
        },
      );
      expect(n.available, isTrue);
      expect(n.hasError, isTrue);
      expect(n.httpStatusCode, 503);
      expect(n.errorCodeNumeric, 2004);
      expect(n.requestStageHint, 'open');
      expect(n.causes.single.className, 'X');
      expect(mediaTypeLabel('hls'), 'hls');
      expect(mediaTypeLabel('dash'), 'dash');
      expect(mediaTypeLabel('directFile'), 'direct');
      expect(mediaTypeLabel('unknown', hint: 'hls'), 'hls');
      expect(mediaTypeLabel(''), 'unknown');
      expect(mediaTypeLabel('other'), 'other');
    });
  });

  group('P10-C1 恢复策略映射', () {
    RecoveryDecision plan(
      PlaybackErrorDiagnostics d, {
      RecoveryBudget? budget,
      bool hasAuth = false,
      bool hasNext = true,
      bool pinned = false,
    }) {
      return const RecoveryPlanner().plan(
        failure: d.toPlaybackFailure(),
        budget: budget ?? RecoveryBudget(),
        hasAuthorizationEntry: hasAuth,
        hasNextLine: hasNext,
        manualLinePinned: pinned,
      );
    }

    test('401/403/404/410 不无限重试', () {
      final PlaybackErrorDiagnostics d401 = _diag('Source error', status: 401);
      expect(
        plan(d401, hasAuth: true).action,
        RecoveryAction.refreshAuthorization,
      );
      expect(plan(d401).action, RecoveryAction.askUser);

      final PlaybackErrorDiagnostics d403 = _diag('Source error', status: 403);
      final RecoveryBudget budget = RecoveryBudget();
      expect(
        plan(d403, budget: budget).action,
        RecoveryAction.reResolveAddress,
      );
      budget.reResolves = budget.maxReResolves;
      expect(
        plan(d403, budget: budget, hasNext: true).action,
        RecoveryAction.switchLine,
      );
      expect(
        plan(d403, budget: budget, hasNext: true, pinned: true).action,
        RecoveryAction.askUser,
      );

      final PlaybackErrorDiagnostics d404 = _diag('Source error', status: 404);
      expect(plan(d404).action, RecoveryAction.reResolveAddress);
      final PlaybackErrorDiagnostics d410 = _diag('Source error', status: 410);
      expect(plan(d410).action, RecoveryAction.reResolveAddress);
      final PlaybackErrorDiagnostics d416 = _diag('Source error', status: 416);
      expect(plan(d416).action, RecoveryAction.reResolveAddress);
    });

    test('408/429/5xx 在预算内先重试，再重解析，最后换线', () {
      for (final int text in <int>[408, 429, 500, 503, 504]) {
        final PlaybackErrorDiagnostics d = _diag('Source error', status: text);
        final RecoveryBudget budget = RecoveryBudget();
        RecoveryDecision decision = plan(d, budget: budget);
        expect(decision.action, RecoveryAction.retrySame, reason: '$text');
        expect(budget.tryConsume(decision.action), isTrue);
        decision = plan(d, budget: budget);
        expect(decision.action, RecoveryAction.retrySame, reason: '$text');
        expect(budget.tryConsume(decision.action), isTrue);
        decision = plan(d, budget: budget);
        expect(
          decision.action,
          RecoveryAction.reResolveAddress,
          reason: '$text',
        );
        expect(budget.tryConsume(decision.action), isTrue);
        decision = plan(d, budget: budget);
        expect(
          decision.action,
          RecoveryAction.reResolveAddress,
          reason: '$text',
        );
        expect(budget.tryConsume(decision.action), isTrue);
        decision = plan(d, budget: budget);
        expect(decision.action, RecoveryAction.switchLine, reason: '$text');
        expect(budget.tryConsume(decision.action), isTrue);
        decision = plan(d, budget: budget);
        expect(decision.action, RecoveryAction.switchLine, reason: '$text');
        expect(budget.tryConsume(decision.action), isTrue);
        expect(
          plan(d, budget: budget).action,
          RecoveryAction.askUser,
          reason: '$text',
        );
      }
    });

    test('DNS/连接失败先重试；TLS 不盲目自动重试', () {
      expect(
        plan(_diag('UnknownHostException: x')).action,
        RecoveryAction.retrySame,
      );
      expect(
        plan(_diag('Connection refused')).action,
        RecoveryAction.retrySame,
      );
      expect(
        plan(_diag('SSLHandshakeException: bad cert')).action,
        RecoveryAction.askUser,
      );
    });

    test('DECODE/PARSE/DRM 不刷新地址', () {
      expect(
        plan(_diag('MediaCodec decoder failed')).action,
        RecoveryAction.askUser,
      );
      expect(
        plan(_diag('UnrecognizedInputFormatException')).action,
        RecoveryAction.askUser,
      );
      expect(plan(_diag('DRM license failed')).action, RecoveryAction.askUser);
    });

    test('PROXY 先重新解析，预算耗尽后换线或交用户', () {
      final PlaybackErrorDiagnostics d = _diag(
        'Connection refused',
        localProxy: true,
      );
      final RecoveryBudget budget = RecoveryBudget();
      expect(plan(d, budget: budget).action, RecoveryAction.reResolveAddress);
      budget.reResolves = budget.maxReResolves;
      expect(plan(d, budget: budget).action, RecoveryAction.switchLine);
      expect(
        plan(d, budget: budget, pinned: true).action,
        RecoveryAction.askUser,
      );
      expect(
        plan(d, budget: budget, hasNext: false).action,
        RecoveryAction.askUser,
      );
    });

    test('UNKNOWN 采用保守恢复，交给用户', () {
      expect(plan(_diag('Source error')).action, RecoveryAction.askUser);
    });

    test('新播放任务重置预算，旧任务失败不污染新任务', () {
      final RecoveryBudget budget = RecoveryBudget();
      final PlaybackErrorDiagnostics d = _diag('Source error', status: 503);
      expect(budget.tryConsume(RecoveryAction.retrySame), isTrue);
      expect(budget.tryConsume(RecoveryAction.retrySame), isTrue);
      expect(budget.tryConsume(RecoveryAction.retrySame), isFalse);
      expect(plan(d, budget: budget).action, RecoveryAction.reResolveAddress);
      expect(budget.tryConsume(RecoveryAction.reResolveAddress), isTrue);
      budget.beginNewTask();
      expect(budget.refreshes, 0);
      expect(budget.reResolves, 0);
      expect(budget.switches, 0);
      expect(plan(d, budget: budget).action, RecoveryAction.retrySame);
    });
  });

  group('P10-C1 原生桥', () {
    const MethodChannel channel = MethodChannel('mazha/test_playback_error');
    test('透传 playerId 并解析真实状态码', () async {
      Object? capturedArgs;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
            expect(call.method, 'read');
            capturedArgs = call.arguments;
            return <String, Object?>{
              'available': true,
              'hasError': true,
              'httpStatusCode': 403,
              'errorCode': 'ERROR_CODE_IO_BAD_HTTP_STATUS',
              'errorCodeNumeric': 2004,
              'errorMessage': 'Response code: 403',
              'requestStageHint': 'open',
              'causes': <Object?>[],
              'reason': '',
            };
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });
      final PlaybackErrorBridge bridge = const MethodChannelPlaybackErrorBridge(
        channel: channel,
      );
      final PlaybackErrorNative result = await bridge.read(42);
      expect(capturedArgs, <String, Object?>{'playerId': 42});
      expect(result.available, isTrue);
      expect(result.httpStatusCode, 403);
      expect(result.errorCode, 'ERROR_CODE_IO_BAD_HTTP_STATUS');
    });

    test('原生通道异常 fail-closed，不伪造状态码', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
            throw PlatformException(code: 'boom', message: 'x');
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });
      final PlaybackErrorBridge bridge = const MethodChannelPlaybackErrorBridge(
        channel: channel,
      );
      final PlaybackErrorNative result = await bridge.read(1);
      expect(result.available, isFalse);
      expect(result.httpStatusCode, isNull);
      expect(result.reason, 'platform_error:boom');
    });
  });

  group('P10-C1 VideoPlayerFacade 诊断接入', () {
    late _FakeVideoPlatform platform;
    late VideoPlayerPlatform original;

    setUp(() {
      original = VideoPlayerPlatform.instance;
      platform = _FakeVideoPlatform();
      VideoPlayerPlatform.instance = platform;
    });

    tearDown(() {
      VideoPlayerPlatform.instance = original;
    });

    test('初始化失败时通过原生桥拿到真实 HTTP 404', () async {
      final _FakeErrorBridge bridge = _FakeErrorBridge(
        const PlaybackErrorNative(
          available: true,
          hasError: true,
          httpStatusCode: 404,
          errorCode: 'ERROR_CODE_IO_BAD_HTTP_STATUS',
          errorMessage: 'Response code: 404',
        ),
      );
      final VideoPlayerFacade facade = VideoPlayerFacade(
        url: 'https://cdn.example/video.m3u8',
        headers: const <String, String>{},
        errorBridge: bridge,
        clock: () => DateTime.utc(2026, 12, 23),
      );
      final Future<void> init = facade.initialize();
      await _waitFor(() => platform.hasListener);
      platform.emitError('Source error');
      await expectLater(init, throwsA(isA<PlatformException>()));
      await _waitFor(() => facade.snapshot.value.errorDiagnostics != null);
      final snapshot = facade.snapshot.value;
      expect(bridge.calls, 1);
      expect(bridge.lastPlayerId, 7);
      expect(snapshot.hasError, isTrue);
      expect(
        snapshot.errorDiagnostics!.category,
        PlaybackErrorCategory.http404,
      );
      expect(snapshot.errorDiagnostics!.httpStatusCode, 404);
      expect(snapshot.errorDiagnostics!.errorSource, 'native_bridge');
      expect(snapshot.errorDescription, contains('404'));
      await facade.dispose();
    });

    test('播放中错误：同一错误只探测一次，状态码真实透传且可清理', () async {
      final _FakeErrorBridge bridge = _FakeErrorBridge(
        const PlaybackErrorNative(
          available: true,
          hasError: true,
          httpStatusCode: 503,
          errorCode: 'ERROR_CODE_IO_BAD_HTTP_STATUS',
          errorMessage: 'Response code: 503',
        ),
      );
      final VideoPlayerFacade facade = VideoPlayerFacade(
        url: 'http://127.0.0.1:9978/proxy?url=x',
        headers: const <String, String>{},
        errorBridge: bridge,
        clock: () => DateTime.utc(2026, 12, 23),
      );
      final Future<void> init = facade.initialize();
      await _waitFor(() => platform.hasListener);
      platform.emitInitialized();
      await init;
      expect(facade.snapshot.value.isInitialized, isTrue);
      expect(facade.snapshot.value.errorDiagnostics, isNull);

      platform.emitError('Source error');
      await _waitFor(() => facade.snapshot.value.errorDiagnostics != null);
      expect(bridge.calls, 1);
      final PlaybackErrorDiagnostics d =
          facade.snapshot.value.errorDiagnostics!;
      expect(d.category, PlaybackErrorCategory.http5xx);
      expect(d.httpStatusCode, 503);
      expect(d.sourceType, 'localProxy');
      expect(facade.snapshot.value.errorDescription, contains('503'));
      // 同一错误重复触发不应不断探测原生桥/消耗资源。
      platform.emitError('Source error');
      await _waitFor(() => bridge.calls == 1);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(bridge.calls, 1);
      await facade.dispose();
    });
    test('回环地址仅 /proxy 才算 localProxy，直链保持 remote', () async {
      final _FakeErrorBridge bridge = _FakeErrorBridge(
        const PlaybackErrorNative(
          available: true,
          hasError: true,
          httpStatusCode: 404,
          errorCode: 'ERROR_CODE_IO_BAD_HTTP_STATUS',
          errorMessage: 'Response code: 404',
        ),
      );
      final VideoPlayerFacade facade = VideoPlayerFacade(
        url: 'http://127.0.0.1:8765/hls/master.m3u8',
        headers: const <String, String>{},
        errorBridge: bridge,
        clock: () => DateTime.utc(2026, 12, 23),
      );
      final Future<void> init = facade.initialize();
      await _waitFor(() => platform.hasListener);
      platform.emitError('Source error');
      await expectLater(init, throwsA(isA<PlatformException>()));
      await _waitFor(() => facade.snapshot.value.errorDiagnostics != null);
      expect(facade.snapshot.value.errorDiagnostics!.sourceType, 'remote');
      expect(bridge.calls, 1);
      await facade.dispose();
    });
  });
}

Future<void> _waitFor(bool Function() condition) async {
  for (int i = 0; i < 200; i++) {
    if (condition()) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
  fail('condition not met after wait');
}

class _FakeErrorBridge implements PlaybackErrorBridge {
  _FakeErrorBridge(this.response);

  final PlaybackErrorNative response;
  int calls = 0;
  int? lastPlayerId;

  @override
  Future<PlaybackErrorNative> read(int playerId) async {
    calls++;
    lastPlayerId = playerId;
    return response;
  }
}

class _FakeVideoPlatform extends VideoPlayerPlatform {
  final StreamController<VideoEvent> _events =
      StreamController<VideoEvent>.broadcast();
  int? lastCreatedId;
  int _nextId = 7;

  bool get hasListener => _events.hasListener;

  void emitError(String message) {
    _events.addError(
      PlatformException(
        code: 'VideoError',
        message: 'Video player had error: $message',
      ),
    );
  }

  void emitInitialized() {
    _events.add(
      VideoEvent(
        eventType: VideoEventType.initialized,
        duration: const Duration(seconds: 10),
        size: const Size(640, 360),
      ),
    );
  }

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    lastCreatedId = _nextId;
    return _nextId++;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => _events.stream;

  @override
  Future<void> dispose(int playerId) async {}

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> pause(int playerId) async {}

  @override
  Future<void> play(int playerId) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> seekTo(int playerId, Duration position) async {}

  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

  @override
  Future<void> setPreventsDisplaySleepDuringVideoPlayback(
    int playerId,
    bool preventsDisplaySleepDuringVideoPlayback,
  ) async {}

  @override
  Future<void> setAllowBackgroundPlayback(bool allowBackgroundPlayback) async {}
}
