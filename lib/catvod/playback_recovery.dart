// C2：播放地址生命周期与错误恢复的**纯逻辑层**。
//
// 设计约束（来自历代 SOURCE 系列的教训）：
// 1. 不能把所有 HTTP 错误都说成「地址过期」：401/403 是鉴权问题，404/410 才是
//    资源消失，Range/Content-Range 错是协议问题，解码器错根本与地址无关。
// 2. 不能对解码器错误无限刷新地址：刷一百次也是一样的码流。
// 3. 刷新（重取同一条地址）与重新解析（让站源重新给地址）是两件事，不能互相
//    触发成递归；两者共用一份预算。
// 4. 用户主动取消后不得自动复活任务。
//
// 这一层不碰 UI、不碰网络：只把「失败」翻译成「下一步该做什么」，由播放页执行。

/// 失败类型。分类依据是「用户/系统能采取的动作不同」，不是文案好听。
enum PlaybackFailureKind {
  /// 401：凭据缺失或过期，需要重新授权。
  unauthorized,

  /// 403：签名/防盗链/权限，可能需要换地址或补请求头。
  forbidden,

  /// 404：资源不存在（站源给的 id 或线路失效）。
  notFound,

  /// 410：资源已失效（分享被删、直链过期）。
  gone,

  /// DNS / 连接失败 / 网络不可达。
  network,

  /// 连接或读取超时。
  timeout,

  /// TLS 证书/握手失败：属于网络层，但自动重试通常无意义，交给用户检查网络与时间。
  tls,

  /// 本地代理链路失败（需经门面拿到 native 诊断后才能区分）。
  proxy,

  /// Range / 206 / Content-Range 协议不一致。
  rangeInvalid,

  /// 容器/编码不被支持，或拿到的是网页。
  format,

  /// 解码器初始化/运行失败。
  decoder,

  /// 用户主动取消（退出播放、切集、换线路）。
  cancelled,

  /// 认不出的失败。不编造原因。
  unknown,
}

/// 一次失败的完整描述：类型 + 原始文本 + 可选的 HTTP 状态码。
class PlaybackFailure {
  const PlaybackFailure({
    required this.kind,
    this.statusCode,
    this.detail = '',
  });

  final PlaybackFailureKind kind;
  final int? statusCode;
  final String detail;

  bool get isAddressProblem =>
      kind == PlaybackFailureKind.gone ||
      kind == PlaybackFailureKind.notFound ||
      kind == PlaybackFailureKind.forbidden;

  bool get isAuthProblem => kind == PlaybackFailureKind.unauthorized;

  /// 与地址无关的失败：再刷地址也没用。
  bool get isAddressIndependent =>
      kind == PlaybackFailureKind.decoder ||
      kind == PlaybackFailureKind.format ||
      kind == PlaybackFailureKind.cancelled;

  @override
  String toString() =>
      'PlaybackFailure(${kind.name}${statusCode == null ? '' : ', $statusCode'})';
}

bool _hasAny(String lower, List<String> needles) {
  for (final String n in needles) {
    if (lower.contains(n)) {
      return true;
    }
  }
  return false;
}

/// 从错误文本中提取**明确出现**的 HTTP 状态码。
///
/// 只认带状态语境的数字（`response code: 403`、`HTTP/1.1 503`、`status code 408`），
/// 不把片名/集号里的数字（`第404集`）当成状态码。
/// 提取不到返回 null（调用方按文案继续分类）。
int? parsePlaybackHttpStatus(String raw) {
  final String text = raw.trim();
  if (text.isEmpty) {
    return null;
  }
  final List<RegExp> patterns = <RegExp>[
    RegExp(
      r'(?:response\s+code|http\s+status(?:\s+code)?|status\s+code|statusCode|status)\b[^0-9]{0,6}(\d{3})\b',
      caseSensitive: false,
    ),
    RegExp(r'\bHTTP/\d+(?:\.\d+)?\s+(\d{3})\b', caseSensitive: false),
    RegExp(r'\bHTTP\s+(\d{3})\b', caseSensitive: false),
  ];
  for (final RegExp pattern in patterns) {
    final RegExpMatch? match = pattern.firstMatch(text);
    if (match == null) {
      continue;
    }
    final int? code = int.tryParse(match.group(1)!);
    if (code != null && code >= 100 && code <= 599) {
      return code;
    }
  }
  return null;
}

/// 把「原始错误文本 + 已知状态码」归成 [PlaybackFailureKind]。
///
/// 优先级：用户取消 > 明确状态码（参数或从文本提取）> Range 协议 > 内核错误码符号 > 解码器 > 格式 > 网络 > 未知。
/// 先判状态码再判文案，避免 `HTTP 403` 被文案里的 `source error` 抢先归错。
/// [PlaybackFailureKind] 只有这么几种，因此符号按**恢复路径**归靠：
/// 地址层（重新解析）／网络层（先重试）／解码层（与地址无关，交用户）。
const List<(String, PlaybackFailureKind)> _exoCodeKinds =
    <(String, PlaybackFailureKind)>[
      ('error_code_io_file_not_found', PlaybackFailureKind.notFound),
      // 内核只说「HTTP 状态码不对」，不知道具体是 4xx 还是 5xx：
      // 归地址层（重新解析 → 换线路）比归解码层有用得多。
      ('error_code_io_bad_http_status', PlaybackFailureKind.forbidden),
      ('error_code_io_network_connection_failed', PlaybackFailureKind.network),
      ('error_code_io_network_connection_timeout', PlaybackFailureKind.timeout),
      ('error_code_io_read', PlaybackFailureKind.network),
      ('error_code_io_unexpected_load_error', PlaybackFailureKind.network),
      ('error_code_parsing_manifest_malformed', PlaybackFailureKind.format),
      ('error_code_parsing_manifest_unsupported', PlaybackFailureKind.format),
      ('error_code_parsing_container_malformed', PlaybackFailureKind.format),
      ('error_code_parsing_container_unsupported', PlaybackFailureKind.format),
      ('error_code_decoder_init_failed', PlaybackFailureKind.decoder),
      ('error_code_decoder_query_failed', PlaybackFailureKind.decoder),
      ('error_code_decoder_decoding_failed', PlaybackFailureKind.decoder),
      ('error_code_audio_track_init_failed', PlaybackFailureKind.decoder),
      ('error_code_audio_sink_init_failed', PlaybackFailureKind.decoder),
      // DRM 解不开属于「地址无关」：刷新地址不会好转，交给用户换源。
      ('error_code_drm_', PlaybackFailureKind.format),
      // 直播落后窗口：重新拉流就能回到直播点。
      ('error_code_behind_live_window', PlaybackFailureKind.timeout),
      ('error_code_timeout', PlaybackFailureKind.timeout),
    ];

PlaybackFailure classifyPlaybackFailure({
  String? raw,
  int? statusCode,
  bool userCancelled = false,
}) {
  final String text = (raw ?? '').trim();
  final String lower = text.toLowerCase();
  final int? effectiveStatus = statusCode ?? parsePlaybackHttpStatus(text);

  if (userCancelled) {
    return PlaybackFailure(
      kind: PlaybackFailureKind.cancelled,
      statusCode: effectiveStatus,
      detail: text,
    );
  }

  PlaybackFailure withCode(PlaybackFailureKind kind) =>
      PlaybackFailure(kind: kind, statusCode: effectiveStatus, detail: text);

  // 网盘/原生通道在未登录时的原话（PlatformException(quark_error, not logged in)）：
  // 归到 unauthorized，播放页据此走「重新授权」，而不是当成地址失效去重解析。
  if (_hasAny(lower, <String>[
    'not logged in',
    'login required',
    '未登录',
    '需要登录',
  ])) {
    return withCode(PlaybackFailureKind.unauthorized);
  }

  if (effectiveStatus != null) {
    switch (effectiveStatus) {
      case 401:
        return withCode(PlaybackFailureKind.unauthorized);
      case 403:
        return withCode(PlaybackFailureKind.forbidden);
      case 404:
        return withCode(PlaybackFailureKind.notFound);
      case 408:
        return withCode(PlaybackFailureKind.timeout);
      case 410:
        return withCode(PlaybackFailureKind.gone);
      case 416:
        return withCode(PlaybackFailureKind.rangeInvalid);
      case 429:
        return withCode(PlaybackFailureKind.network);
      default:
        // 5xx 是服务端临时故障：先按网络层重试，别误判地址失效。
        if (effectiveStatus >= 500 && effectiveStatus <= 599) {
          return withCode(PlaybackFailureKind.network);
        }
    }
  }

  // 限流/服务端故障/请求超时：错误文本可能没有显式状态码，但语义明确。
  if (_hasAny(lower, <String>[
    'too many requests',
    'rate limit',
    'rate-limit',
    'throttled',
    '请求过于频繁',
    '限流',
  ])) {
    return withCode(PlaybackFailureKind.network);
  }
  if (_hasAny(lower, <String>[
    'request timeout',
    'request timed out',
    '请求超时',
  ])) {
    return withCode(PlaybackFailureKind.timeout);
  }
  if (_hasAny(lower, <String>[
    'internal server error',
    'bad gateway',
    'service unavailable',
    'gateway timeout',
    '服务器错误',
    '服务不可用',
  ])) {
    return withCode(PlaybackFailureKind.network);
  }

  // Range / 206 协议：Content-Range 不合法、区间越界、长度不自洽。
  if (_hasAny(lower, <String>[
    'content-range',
    'range not satisfiable',
    'invalid range',
    'bytes=',
    '416',
  ])) {
    return withCode(PlaybackFailureKind.rangeInvalid);
  }

  // ExoPlayer 的 `ERROR_CODE_*` 符号：比自然语言文案稳定，先认它们。
  // 有些符号语义不精确（例如 `BAD_HTTP_STATUS` 既可能是 4xx 也可能是 5xx），
  // 这里按**恢复路径**归：地址层问题 → 重新解析；网络层 → 先重试；解码层 → 与地址无关。
  for (final (String symbol, PlaybackFailureKind kind) in _exoCodeKinds) {
    if (lower.contains(symbol)) {
      return withCode(kind);
    }
  }

  if (_hasAny(lower, <String>[
    'decoder',
    'mediacodec',
    'codec init',
    'decoding failed',
    'decode error',
    '解码',
  ])) {
    return withCode(PlaybackFailureKind.decoder);
  }

  if (_hasAny(lower, <String>[
    'unrecognizedinputformat',
    'parser exception',
    'not a media',
    'text/html',
    '返回网页',
    '不是可播放的',
  ])) {
    return withCode(PlaybackFailureKind.format);
  }

  // 数字码只在**不是集号**时才算：`第404集` 不该被当成 404 去重新解析。
  final String scrubbed = lower.replaceAll(RegExp(r'第\s*\d+\s*[集话期]'), ' ');

  if (_hasAny(lower, <String>['unauthorized', 'invalid token', 'need login']) ||
      _hasAny(scrubbed, <String>['401'])) {
    return withCode(PlaybackFailureKind.unauthorized);
  }
  if (_hasAny(lower, <String>['forbidden', 'hotlink', '签名', '防盗链']) ||
      _hasAny(scrubbed, <String>['403'])) {
    return withCode(PlaybackFailureKind.forbidden);
  }
  if (_hasAny(lower, <String>['expired', '已失效', '过期']) ||
      _hasAny(scrubbed, <String>['410'])) {
    return withCode(PlaybackFailureKind.gone);
  }
  if (_hasAny(lower, <String>['not found', '不存在']) ||
      _hasAny(scrubbed, <String>['404'])) {
    return withCode(PlaybackFailureKind.notFound);
  }

  if (_hasAny(lower, <String>[
    'timeout',
    'timed out',
    '超时',
    'connect timed out',
    'read timed out',
    'operation timed out',
  ])) {
    return withCode(PlaybackFailureKind.timeout);
  }
  if (_hasAny(lower, <String>[
    'connection',
    'socket',
    'unknownhost',
    'unable to connect',
    'network',
    '网络',
    // DNS / TLS / 路由类失败：都是网络层，先重试而不是换地址。
    'failed host lookup',
    'unable to resolve host',
    'no address associated',
    'no route to host',
    'network is unreachable',
    'connection refused',
    'failed to connect',
    'handshake',
    'ssl',
    'tls',
    'certificate',
    'cleartext',
    'dns',
  ])) {
    return withCode(PlaybackFailureKind.network);
  }

  return withCode(PlaybackFailureKind.unknown);
}

/// 恢复动作。每种动作都对应播放页上真实存在的一个入口，不造新按钮。
enum RecoveryAction {
  /// 重建播放器会话，重取同一条地址（`_retryPlayback`）。
  retrySame,

  /// 重新授权（夸克/阿里扫码），完成后按原 id 重放。
  refreshAuthorization,

  /// 让站源重新解析出地址（`_reparse`）。
  reResolveAddress,

  /// 换一条候选线路（`_switchTo` 到 ranker 选出的下一条）。
  switchLine,

  /// 不做自动动作，交给用户。
  askUser,

  /// 用户已取消：什么都不做。
  stop,
}

/// 一次恢复决策：动作 + 可解释原因 + 是否允许自动执行。
class RecoveryDecision {
  const RecoveryDecision({
    required this.action,
    required this.reason,
    this.allowAuto = false,
  });

  final RecoveryAction action;
  final String reason;

  /// true 表示播放页可以不经用户点按就执行；只有「换线路」允许自动。
  final bool allowAuto;

  @override
  String toString() =>
      'RecoveryDecision(${action.name}, auto=$allowAuto, $reason)';
}

/// 恢复预算：次数 + 时间上限，防止刷新与重新解析互相递归。
///
/// 生命周期规则（R1 / B2）：
/// - 预算跟着**一次播放任务**（同一集、同一线路族）走：自动换线、重新解析、
///   重建引擎共享同一份恢复预算，不得因为换了线路就悄悄清零。
/// - 新的播放任务（切到另一集 / 用户重新选内容）才调用 [beginNewTask] 重置。
/// - 窗口从**第一次真正执行恢复动作**起算，避免任务刚开始就被构造时刻的窗口
///   过早阻断；恢复后有实质播放进展、且窗口已过，用 [noteProgress] 开启新一轮。
/// - [tryConsume] 是唯一能改变计数的入口：只有真正准备执行的动作才消耗次数，
///   失败路径 / 未执行的授权提示不得误耗预算。
class RecoveryBudget {
  RecoveryBudget({
    this.maxRefreshes = 2,
    this.maxReResolves = 2,
    this.window = const Duration(seconds: 20),
    DateTime? startedAt,
  }) : _startedAt = startedAt;

  final int maxRefreshes;
  final int maxReResolves;
  final Duration window;
  DateTime? _startedAt;

  /// 本轮恢复窗口的起点；为空表示尚未执行过恢复动作（窗口未启动）。
  DateTime? get startedAt => _startedAt;

  int refreshes = 0;
  int reResolves = 0;
  int switches = 0;
  int maxSwitches = 2;
  bool cancelled = false;

  /// 新播放任务开始：次数、窗口与取消标记全部归零。
  ///
  /// [now] 可显式指定任务开始时刻；不传则等第一次恢复动作时再起算窗口。
  void beginNewTask({DateTime? now}) {
    refreshes = 0;
    reResolves = 0;
    switches = 0;
    cancelled = false;
    _startedAt = now;
  }

  /// 兼容旧调用：地址变化曾被视为新生命周期，语义等同 [beginNewTask]。
  void resetOnNewAddress() => beginNewTask();

  bool expiredAt(DateTime now) {
    final DateTime? start = _startedAt;
    if (start == null) {
      return false;
    }
    return now.difference(start) > window;
  }

  bool get canRefresh => refreshes < maxRefreshes;
  bool get canReResolve => reResolves < maxReResolves;
  bool get canSwitch => switches < maxSwitches;

  /// 实际执行一个恢复动作前调用。只有三恢复动作会消耗次数：
  /// [RecoveryAction.retrySame] 写入 refreshes，[RecoveryAction.reResolveAddress]
  /// 写入 reResolves，[RecoveryAction.switchLine] 写入 switches。
  /// 其余动作（askUser / stop / refreshAuthorization）不消耗。
  bool tryConsume(RecoveryAction action, {DateTime? now}) {
    if (cancelled || action == RecoveryAction.stop) {
      return false;
    }
    final DateTime clock = now ?? DateTime.now();
    if (expiredAt(clock)) {
      return false;
    }
    if (action == RecoveryAction.retrySame) {
      if (!canRefresh) {
        return false;
      }
      refreshes++;
    } else if (action == RecoveryAction.reResolveAddress) {
      if (!canReResolve) {
        return false;
      }
      reResolves++;
    } else if (action == RecoveryAction.switchLine) {
      if (!canSwitch) {
        return false;
      }
      switches++;
    } else {
      // refreshAuthorization / askUser / stop 不是可消耗的自动恢复动作。
      return false;
    }
    _startedAt ??= clock;
    return true;
  }

  /// 播放有实质进展后调用：窗口已过则开启新一轮恢复预算。
  ///
  /// 同窗口内的进度不重置计数，避免“反复恢复但每次只播几秒”无限续命。
  void noteProgress(DateTime now) {
    final DateTime? start = _startedAt;
    if (start == null) {
      return;
    }
    if (now.difference(start) > window) {
      refreshes = 0;
      reResolves = 0;
      switches = 0;
      _startedAt = null;
    }
  }
}

/// 决策器：把失败 + 预算翻成一个动作。**纯函数式**，不做任何副作用。
class RecoveryPlanner {
  const RecoveryPlanner({this.maxLineFailures = 2});

  /// 同一条线路累计失败到这个次数就不再自动回到它。
  final int maxLineFailures;

  RecoveryDecision plan({
    required PlaybackFailure failure,
    required RecoveryBudget budget,
    required bool hasAuthorizationEntry,
    required bool hasNextLine,
    required bool manualLinePinned,
    DateTime? now,
  }) {
    final DateTime clock = now ?? DateTime.now();

    if (failure.kind == PlaybackFailureKind.cancelled || budget.cancelled) {
      return const RecoveryDecision(
        action: RecoveryAction.stop,
        reason: '用户已取消播放，不自动恢复',
      );
    }

    if (failure.kind == PlaybackFailureKind.tls) {
      return const RecoveryDecision(
        action: RecoveryAction.askUser,
        reason: 'TLS 证书或握手失败：自动重试通常不会好转，检查网络/系统时间/证书',
      );
    }

    if (failure.isAddressIndependent) {
      return RecoveryDecision(
        action: RecoveryAction.askUser,
        reason: failure.kind == PlaybackFailureKind.decoder
            ? '解码器错误与地址无关，刷新地址不会好转'
            : '这个地址返回的不是可播放的视频，刷新地址不会好转',
      );
    }

    if (budget.expiredAt(clock)) {
      return RecoveryDecision(
        action: RecoveryAction.askUser,
        reason: '恢复窗口（${budget.window.inSeconds} 秒）已过，停止自动恢复',
      );
    }

    if (failure.isAuthProblem) {
      if (hasAuthorizationEntry && budget.canRefresh) {
        return const RecoveryDecision(
          action: RecoveryAction.refreshAuthorization,
          reason: '401：需要重新授权，完成后再试',
        );
      }
      return const RecoveryDecision(
        action: RecoveryAction.askUser,
        reason: '401：没有可用的授权入口，交给用户处理',
      );
    }

    // 403/404/410/range：地址层面的问题 → 优先重新解析，其次换线路。
    if (failure.isAddressProblem ||
        failure.kind == PlaybackFailureKind.rangeInvalid) {
      if (budget.canReResolve) {
        return RecoveryDecision(
          action: RecoveryAction.reResolveAddress,
          reason: '${failure.kind.name}：地址可能已失效，重新解析',
        );
      }
      if (hasNextLine && budget.canSwitch && !manualLinePinned) {
        return const RecoveryDecision(
          action: RecoveryAction.switchLine,
          reason: '重新解析次数已用完，换一条候选线路',
          allowAuto: true,
        );
      }
      return const RecoveryDecision(
        action: RecoveryAction.askUser,
        reason: '可用线路都已尝试过，交给用户选择',
      );
    }

    // 代理链路失败：先让站源重新解析地址，再尝试换线路，最后交给用户。
    if (failure.kind == PlaybackFailureKind.proxy) {
      if (budget.canReResolve) {
        return const RecoveryDecision(
          action: RecoveryAction.reResolveAddress,
          reason: 'proxy：代理链路失败，重新解析地址',
        );
      }
      if (hasNextLine && budget.canSwitch && !manualLinePinned) {
        return const RecoveryDecision(
          action: RecoveryAction.switchLine,
          reason: 'proxy：重新解析次数已用完，换一条候选线路',
          allowAuto: true,
        );
      }
      return const RecoveryDecision(
        action: RecoveryAction.askUser,
        reason: 'proxy：代理恢复已到上限，交给用户处理',
      );
    }

    // 网络/超时：先重试同地址，再重解析，最后换线。
    if (failure.kind == PlaybackFailureKind.network ||
        failure.kind == PlaybackFailureKind.timeout) {
      if (budget.canRefresh) {
        return RecoveryDecision(
          action: RecoveryAction.retrySame,
          reason: '${failure.kind.name}：网络层问题，先重试同一条地址',
        );
      }
      if (budget.canReResolve) {
        return const RecoveryDecision(
          action: RecoveryAction.reResolveAddress,
          reason: '重试已用完，重新解析地址',
        );
      }
      if (hasNextLine && budget.canSwitch && !manualLinePinned) {
        return const RecoveryDecision(
          action: RecoveryAction.switchLine,
          reason: '网络层恢复都失败，换一条候选线路',
          allowAuto: true,
        );
      }
      return const RecoveryDecision(
        action: RecoveryAction.askUser,
        reason: '网络层恢复已到上限，交给用户',
      );
    }

    return const RecoveryDecision(
      action: RecoveryAction.askUser,
      reason: '无法归类的失败，不编造原因',
    );
  }
}

// P13-R3-E：把一条播放请求从加载、等待外部交互、恢复到真正可播的阶段
// 显式化。它只记录阶段与当前任务的非敏感标识，不保存任何 Cookie/Token。
// 与上面的地址恢复预算互补：这里决定“还缺哪一步”，预算决定“自动动作还能做几次”。

enum PlaybackAttemptKind {
  officialPanAuth,
  spiderInteraction,
  sourceVerification,
  ordinaryDirect,
}

enum PlaybackRecoveryState {
  idle,
  loading,
  waitingAuth,
  waitingQr,
  waitingUserConfirm,
  interactionPending,
  resuming,
  resolving,
  playable,
  failed,
  expired,
  cancelled,
}

typedef PlaybackRecoverySnapshot = Map<String, Object?>;

class PlaybackRecoveryMachine {
  PlaybackRecoveryState _state = PlaybackRecoveryState.idle;
  String _requestKey = '';
  PlaybackAttemptKind _kind = PlaybackAttemptKind.ordinaryDirect;
  String _interactionSessionId = '';
  String _jobId = '';
  String? _lastCode;
  int _revision = 0;

  PlaybackRecoveryState get state => _state;
  String get requestKey => _requestKey;
  PlaybackAttemptKind get kind => _kind;
  String get interactionSessionId => _interactionSessionId;
  String get jobId => _jobId;
  String? get lastCode => _lastCode;
  int get revision => _revision;
  bool get isWaiting =>
      _state == PlaybackRecoveryState.waitingAuth ||
      _state == PlaybackRecoveryState.waitingQr ||
      _state == PlaybackRecoveryState.waitingUserConfirm ||
      _state == PlaybackRecoveryState.interactionPending;

  bool beginLoading(String requestKey) {
    if (requestKey.isEmpty) {
      return false;
    }
    if (requestKey == _requestKey &&
        (_state == PlaybackRecoveryState.resuming ||
            _state == PlaybackRecoveryState.resolving)) {
      return _set(
        PlaybackRecoveryState.resolving,
        requestKey: requestKey,
        code: _lastCode,
      );
    }
    if (_state == PlaybackRecoveryState.loading && requestKey != _requestKey) {
      return _set(
        PlaybackRecoveryState.loading,
        requestKey: requestKey,
        kind: PlaybackAttemptKind.ordinaryDirect,
        code: null,
      );
    }
    if (isWaiting) {
      return false;
    }
    return _set(
      PlaybackRecoveryState.loading,
      requestKey: requestKey,
      kind: PlaybackAttemptKind.ordinaryDirect,
      code: null,
    );
  }

  bool pauseForInteraction(
    String requestKey,
    PlaybackRecoveryState waitingState, {
    required PlaybackAttemptKind kind,
    String? interactionSessionId,
    String? jobId,
    String? code,
  }) {
    if (requestKey.isEmpty || !_isWaitingState(waitingState)) {
      return false;
    }
    if (_requestKey.isNotEmpty &&
        requestKey != _requestKey &&
        _state != PlaybackRecoveryState.idle &&
        _state != PlaybackRecoveryState.playable &&
        _state != PlaybackRecoveryState.failed &&
        _state != PlaybackRecoveryState.expired &&
        _state != PlaybackRecoveryState.cancelled) {
      return false;
    }
    final bool canPause =
        _state == PlaybackRecoveryState.idle ||
        _state == PlaybackRecoveryState.loading ||
        _state == PlaybackRecoveryState.resolving ||
        _state == PlaybackRecoveryState.resuming ||
        isWaiting;
    if (!canPause) {
      return false;
    }
    return _set(
      waitingState,
      requestKey: requestKey,
      kind: kind,
      session: interactionSessionId ?? _interactionSessionId,
      jobId: jobId ?? _jobId,
      code: code,
    );
  }

  bool beginResume(String requestKey) {
    if (requestKey.isEmpty || requestKey != _requestKey || !isWaiting) {
      return false;
    }
    return _set(
      PlaybackRecoveryState.resuming,
      requestKey: requestKey,
      code: _lastCode,
    );
  }

  bool markPlayable(String requestKey) {
    if (requestKey.isEmpty || requestKey != _requestKey) {
      return false;
    }
    // 等待用户/站源交互时不能直接跳成可播；必须先显式 resume。
    if (_state != PlaybackRecoveryState.loading &&
        _state != PlaybackRecoveryState.resolving &&
        _state != PlaybackRecoveryState.resuming &&
        _state != PlaybackRecoveryState.playable) {
      return false;
    }
    return _set(
      PlaybackRecoveryState.playable,
      requestKey: requestKey,
      code: null,
    );
  }

  bool markFailed(String requestKey, {String? code}) {
    if (requestKey.isEmpty || requestKey != _requestKey) {
      return false;
    }
    return _set(
      PlaybackRecoveryState.failed,
      requestKey: requestKey,
      code: code ?? _lastCode,
    );
  }

  bool markExpired(String requestKey) {
    if (requestKey.isEmpty || requestKey != _requestKey) {
      return false;
    }
    return _set(
      PlaybackRecoveryState.expired,
      requestKey: requestKey,
      code: 'expired',
    );
  }

  bool cancel(String requestKey) {
    if (requestKey.isEmpty || requestKey != _requestKey) {
      return false;
    }
    return _set(
      PlaybackRecoveryState.cancelled,
      requestKey: requestKey,
      code: 'cancelled',
    );
  }

  void reset() {
    _state = PlaybackRecoveryState.idle;
    _requestKey = '';
    _kind = PlaybackAttemptKind.ordinaryDirect;
    _interactionSessionId = '';
    _jobId = '';
    _lastCode = null;
    _revision++;
  }

  bool _isWaitingState(PlaybackRecoveryState value) =>
      value == PlaybackRecoveryState.waitingAuth ||
      value == PlaybackRecoveryState.waitingQr ||
      value == PlaybackRecoveryState.waitingUserConfirm ||
      value == PlaybackRecoveryState.interactionPending;

  bool _set(
    PlaybackRecoveryState next, {
    required String requestKey,
    PlaybackAttemptKind? kind,
    String? session,
    String? jobId,
    String? code,
  }) {
    _state = next;
    _requestKey = requestKey;
    _kind = kind ?? _kind;
    if (session != null) {
      _interactionSessionId = session;
    }
    if (jobId != null) {
      _jobId = jobId;
    }
    _lastCode = code;
    _revision++;
    return true;
  }

  PlaybackRecoverySnapshot snapshot() => <String, Object?>{
    'state': _state.name,
    'request': _requestKey,
    'kind': _kind.name,
    'interaction_session': _interactionSessionId,
    'job_id': _jobId,
    'code': _lastCode,
    'revision': _revision,
  };
}
