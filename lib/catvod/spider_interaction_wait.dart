import 'dart:async';

/// 原生 SpiderHost 的最小状态快照：只含展示流转所需字段，不含输入值、Cookie 或 URL。
typedef SpiderHostStatusReader = Future<Map<String, Object?>> Function();

class SpiderInteractionStatus {
  const SpiderInteractionStatus({
    required this.active,
    required this.hasQrcode,
    required this.busy,
    required this.sessionId,
  });

  final bool active;
  final bool hasQrcode;
  final bool busy;
  final String sessionId;

  factory SpiderInteractionStatus.fromNative(Map<String, Object?> raw) {
    final Object? dialogs = raw['dialogs'];
    final Object? webFlows = raw['webFlows'];
    final bool active =
        raw['interaction'] == true ||
        (dialogs is num && dialogs > 0) ||
        (webFlows is num && webFlows > 0);
    final Object? rawSession = raw['dialogId'];
    return SpiderInteractionStatus(
      active: active,
      hasQrcode: raw['hasQrcode'] == true,
      busy: raw['busy'] == true,
      sessionId: rawSession is String ? rawSession : '',
    );
  }

  bool sameAs(SpiderInteractionStatus other) =>
      active == other.active &&
      hasQrcode == other.hasQrcode &&
      busy == other.busy &&
      sessionId == other.sessionId;
}

/// 等待原生 Spider 解析结果，同时在交互窗口内延长播放解析超时。
///
/// 普通直链仍按 [normalTimeout] 判定；一旦原生 SpiderHost 报告 dialog/openWeb 交互，
/// 超时从进入交互时起改为 [interactionTimeout]（轮询本身不续期），交互关闭后恢复
/// [normalTimeout]。交互状态只通过 [onStatus] 暴露非敏感字段，不读取输入值或 Cookie。
Future<T> awaitWithSpiderInteractions<T>({
  required Future<T> future,
  required SpiderHostStatusReader readStatus,
  required void Function(SpiderInteractionStatus status) onStatus,
  required void Function(String code) onTimeout,
  Duration normalTimeout = const Duration(seconds: 25),
  Duration interactionTimeout = const Duration(seconds: 150),
  Duration pollInterval = const Duration(milliseconds: 400),
}) {
  final Completer<T> completer = Completer<T>();
  Timer? timeoutTimer;
  Timer? pollTimer;
  bool settled = false;
  bool polling = false;
  bool interactionActive = false;
  SpiderInteractionStatus? lastNotified;

  void settleValue(T value) {
    if (settled) return;
    settled = true;
    timeoutTimer?.cancel();
    pollTimer?.cancel();
    if (!completer.isCompleted) completer.complete(value);
  }

  void settleError(Object error, StackTrace stack) {
    if (settled) return;
    settled = true;
    timeoutTimer?.cancel();
    pollTimer?.cancel();
    if (!completer.isCompleted) completer.completeError(error, stack);
  }

  void armTimeout(Duration duration) {
    timeoutTimer?.cancel();
    timeoutTimer = Timer(duration, () {
      if (settled) return;
      onTimeout('timeout');
      settleError(TimeoutException('播放解析超时', duration), StackTrace.current);
    });
  }

  void notify(SpiderInteractionStatus status) {
    final SpiderInteractionStatus? last = lastNotified;
    if (last != null && last.sameAs(status)) return;
    lastNotified = status;
    onStatus(status);
  }

  Future<void> pollOnce() async {
    if (settled || polling) return;
    polling = true;
    try {
      final Map<String, Object?> raw = await readStatus();
      if (settled) return;
      final SpiderInteractionStatus status = SpiderInteractionStatus.fromNative(
        raw,
      );
      notify(status);
      if (status.active) {
        if (!interactionActive) {
          interactionActive = true;
          armTimeout(interactionTimeout);
        }
      } else if (interactionActive) {
        interactionActive = false;
        armTimeout(normalTimeout);
      }
    } catch (_) {
      // 状态通道暂不可用时不改变原有超时语义；真实解析结果仍以 future 为准。
    } finally {
      polling = false;
    }
  }

  armTimeout(normalTimeout);
  future.then(
    settleValue,
    onError: (Object error, StackTrace stack) => settleError(error, stack),
  );
  unawaited(pollOnce());
  pollTimer = Timer.periodic(pollInterval, (_) {
    unawaited(pollOnce());
  });
  return completer.future;
}
