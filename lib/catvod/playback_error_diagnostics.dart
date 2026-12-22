import 'package:m3_catvod/diag/diag_event.dart' show redactText;

import 'playback_recovery.dart';

/// P10-C1：统一的播放错误诊断模型。
///
/// 事实来源只有两类：
/// 1. 原生错误桥读到的 Media3 `PlaybackException`（含 `InvalidResponseCodeException` 的真实响应码）；
/// 2. Dart 侧已有的异常文本（旧接口兼容路径）。
///
/// HTTP 状态码只在拿到真实响应码时填写，任何推测都保持 `null`。
enum PlaybackErrorCategory {
  http401('HTTP_401'),
  http403('HTTP_403'),
  http404('HTTP_404'),
  http408('HTTP_408'),
  http429('HTTP_429'),
  http5xx('HTTP_5XX'),
  http4xx('HTTP_4XX'),
  dns('DNS'),
  tls('TLS'),
  connection('CONNECTION'),
  timeout('TIMEOUT'),
  parse('PARSE'),
  proxy('PROXY'),
  decode('DECODE'),
  drm('DRM'),
  unknown('UNKNOWN');

  const PlaybackErrorCategory(this.wire);

  final String wire;

  bool get isHttp => wire.startsWith('HTTP_');

  bool get isRetryable {
    switch (this) {
      case PlaybackErrorCategory.http408:
      case PlaybackErrorCategory.http429:
      case PlaybackErrorCategory.http5xx:
      case PlaybackErrorCategory.dns:
      case PlaybackErrorCategory.connection:
      case PlaybackErrorCategory.timeout:
      case PlaybackErrorCategory.proxy:
        return true;
      default:
        return false;
    }
  }
}

/// 原生异常链中的一环。message 在 native 侧不做判断，Dart 侧统一脱敏。
class PlaybackErrorCause {
  const PlaybackErrorCause({this.className = '', this.message = ''});

  final String className;
  final String message;

  factory PlaybackErrorCause.fromMap(Object? raw) {
    if (raw is! Map) {
      return const PlaybackErrorCause();
    }
    return PlaybackErrorCause(
      className: raw['className']?.toString() ?? '',
      message: raw['message']?.toString() ?? '',
    );
  }
}

/// 原生错误桥的返回值（Dart 侧镜像）。
class PlaybackErrorNative {
  const PlaybackErrorNative({
    required this.available,
    required this.hasError,
    this.httpStatusCode,
    this.errorCode = '',
    this.errorCodeNumeric,
    this.errorMessage = '',
    this.requestStageHint = '',
    this.causes = const <PlaybackErrorCause>[],
    this.reason = '',
  });

  const PlaybackErrorNative.unavailable([String reason = 'unsupported'])
    : this(available: false, hasError: false, reason: reason);

  final bool available;
  final bool hasError;
  final int? httpStatusCode;
  final String errorCode;
  final int? errorCodeNumeric;
  final String errorMessage;
  final String requestStageHint;
  final List<PlaybackErrorCause> causes;
  final String reason;

  factory PlaybackErrorNative.fromChannelMap(Map<Object?, Object?> raw) {
    final Object? rawCauses = raw['causes'];
    final List<PlaybackErrorCause> causes = rawCauses is List
        ? rawCauses.map(PlaybackErrorCause.fromMap).toList(growable: false)
        : const <PlaybackErrorCause>[];
    return PlaybackErrorNative(
      available: raw['available'] == true,
      hasError: raw['hasError'] == true,
      httpStatusCode: _asInt(raw['httpStatusCode']),
      errorCode: raw['errorCode']?.toString() ?? '',
      errorCodeNumeric: _asInt(raw['errorCodeNumeric']),
      errorMessage: raw['errorMessage']?.toString() ?? '',
      requestStageHint: raw['requestStageHint']?.toString() ?? '',
      causes: causes,
      reason: raw['reason']?.toString() ?? '',
    );
  }
}

int? _asInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse(value?.toString() ?? '');
}

int? _validStatus(int? value) =>
    (value != null && value >= 100 && value <= 599) ? value : null;

String _clipText(String raw, {int max = 160}) {
  final String clean = raw.trim();
  return clean.length > max ? clean.substring(0, max) : clean;
}

String _sanitizeMessage(String raw) => _clipText(redactText(raw));

String _sanitizeClassName(String raw) {
  final String clean = raw.replaceAll(RegExp(r'[^A-Za-z0-9_.$]'), '').trim();
  return clean.length > 120 ? clean.substring(0, 120) : clean;
}

/// 一次播放失败的完整诊断。
class PlaybackErrorDiagnostics {
  const PlaybackErrorDiagnostics({
    required this.category,
    required this.errorCode,
    required this.errorMessage,
    required this.requestStage,
    required this.mediaType,
    required this.isRetryable,
    required this.sourceType,
    required this.occurredAt,
    required this.errorSource,
    this.httpStatusCode,
    this.causes = const <PlaybackErrorCause>[],
    this.nativeReason = '',
    this.rawErrorCode = '',
  });

  final PlaybackErrorCategory category;

  /// 需求字段别名：错误分类。
  PlaybackErrorCategory get errorCategory => category;
  final int? httpStatusCode;
  final String errorCode;
  final String errorMessage;
  final String requestStage;
  final String mediaType;
  final bool isRetryable;
  final String sourceType;
  final DateTime occurredAt;
  final String errorSource;
  final List<PlaybackErrorCause> causes;
  final String nativeReason;

  /// 原始 Exo 错误码（如 `ERROR_CODE_IO_BAD_HTTP_STATUS`），用于日志与回归核对。
  final String rawErrorCode;

  /// 给 UI 的错误文本。只把**真实响应码**或已知诊断类别写入，绝不伪造状态码。
  String get displayText {
    final int? status = _validStatus(httpStatusCode);
    if (status != null) {
      if (errorMessage.isEmpty) {
        return 'Response code: $status';
      }
      return 'Response code: $status — $errorMessage';
    }
    switch (category) {
      case PlaybackErrorCategory.dns:
        return '网络错误：DNS 解析失败${_codeSuffix()}';
      case PlaybackErrorCategory.tls:
        return '网络错误：TLS 安全连接失败${_codeSuffix()}';
      case PlaybackErrorCategory.connection:
        return '网络错误：连接失败${_codeSuffix()}';
      case PlaybackErrorCategory.timeout:
        return '播放超时：网络请求超时${_codeSuffix()}';
      case PlaybackErrorCategory.parse:
        return '视频格式无法解析${_codeSuffix()}';
      case PlaybackErrorCategory.proxy:
        return '网络错误：代理请求失败${_codeSuffix()}';
      case PlaybackErrorCategory.decode:
        return '解码失败：媒体解码器无法处理这路视频${_codeSuffix()}';
      case PlaybackErrorCategory.drm:
        return '这路流带加密保护，当前无法解密${_codeSuffix()}';
      case PlaybackErrorCategory.unknown:
        if (errorMessage.isNotEmpty) {
          return errorMessage;
        }
        return errorCode.isEmpty ? '播放器没有给出具体原因' : '播放器报错（$errorCode）';
      case PlaybackErrorCategory.http401:
      case PlaybackErrorCategory.http403:
      case PlaybackErrorCategory.http404:
      case PlaybackErrorCategory.http408:
      case PlaybackErrorCategory.http429:
      case PlaybackErrorCategory.http5xx:
      case PlaybackErrorCategory.http4xx:
        return errorMessage.isNotEmpty ? errorMessage : '播放器报错（$errorCode）';
    }
  }

  String _codeSuffix() {
    final String code = errorCode.isNotEmpty ? errorCode : rawErrorCode;
    return code.isEmpty ? '' : '（${_sanitizeMessage(code)}）';
  }

  /// 映射到既有恢复逻辑的失败类型；状态码始终透传真实值。
  PlaybackFailure toPlaybackFailure() {
    PlaybackFailureKind kind;
    switch (category) {
      case PlaybackErrorCategory.http401:
        kind = PlaybackFailureKind.unauthorized;
        break;
      case PlaybackErrorCategory.http403:
        kind = PlaybackFailureKind.forbidden;
        break;
      case PlaybackErrorCategory.http404:
        kind = PlaybackFailureKind.notFound;
        break;
      case PlaybackErrorCategory.http408:
        kind = PlaybackFailureKind.timeout;
        break;
      case PlaybackErrorCategory.http429:
        kind = PlaybackFailureKind.network;
        break;
      case PlaybackErrorCategory.http5xx:
        kind = PlaybackFailureKind.network;
        break;
      case PlaybackErrorCategory.http4xx:
        if (httpStatusCode == 410) {
          kind = PlaybackFailureKind.gone;
        } else if (httpStatusCode == 416) {
          kind = PlaybackFailureKind.rangeInvalid;
        } else {
          kind = PlaybackFailureKind.unknown;
        }
        break;
      case PlaybackErrorCategory.dns:
      case PlaybackErrorCategory.connection:
        kind = PlaybackFailureKind.network;
        break;
      case PlaybackErrorCategory.tls:
        kind = PlaybackFailureKind.tls;
        break;
      case PlaybackErrorCategory.timeout:
        kind = PlaybackFailureKind.timeout;
        break;
      case PlaybackErrorCategory.parse:
        kind =
            rawErrorCode.toLowerCase().contains('error_code_io_file_not_found')
            ? PlaybackFailureKind.notFound
            : PlaybackFailureKind.format;
        break;
      case PlaybackErrorCategory.proxy:
        kind = PlaybackFailureKind.proxy;
        break;
      case PlaybackErrorCategory.decode:
        kind = PlaybackFailureKind.decoder;
        break;
      case PlaybackErrorCategory.drm:
        kind = PlaybackFailureKind.format;
        break;
      case PlaybackErrorCategory.unknown:
        final String lowerCode = rawErrorCode.toLowerCase();
        if (lowerCode.contains('error_code_io_file_not_found')) {
          kind = PlaybackFailureKind.notFound;
        } else if (lowerCode.contains('error_code_timeout') ||
            lowerCode.contains('behind_live_window')) {
          kind = PlaybackFailureKind.timeout;
        } else {
          kind = PlaybackFailureKind.unknown;
        }
        break;
    }
    return PlaybackFailure(
      kind: kind,
      statusCode: _validStatus(httpStatusCode),
      detail: errorMessage,
    );
  }

  /// 写入 `playback_error` 诊断事件的脱敏字段（全部为白名单内名称）。
  Map<String, Object?> toDiagPayload() {
    return <String, Object?>{
      'contract': 'playback_error.v2',
      'category': category.wire,
      'http_status': httpStatusCode == null ? 'null' : '$httpStatusCode',
      'error_code': rawErrorCode.isNotEmpty ? rawErrorCode : errorCode,
      'request_stage': requestStage,
      'media_type': mediaType,
      'retryable': isRetryable ? 'true' : 'false',
      'source_type': sourceType,
      'error_source': errorSource,
      'occurred_at_ms': occurredAt.millisecondsSinceEpoch,
    };
  }
}

/// 从原生桥返回值 + Flutter 异常文本构造统一诊断。
///
/// [mediaType] / [sourceType] 由门面根据当前播放 URL 与传输计划传入；
/// [localProxy] 为真实播放 URL 是否走了本地代理。
PlaybackErrorDiagnostics diagnosePlaybackError({
  required String rawMessage,
  required String mediaType,
  required String sourceType,
  PlaybackErrorNative? native,
  bool localProxy = false,
  String stage = 'playback',
  DateTime? occurredAt,
}) {
  final String raw = rawMessage.trim();
  final bool nativeUsable =
      native != null && native.available && native.hasError;
  // HTTP 状态码只接受原生 InvalidResponseCodeException 提供的真实响应码；
  // 旧字符串里出现 "Response code: 404" 也不能在这里被当成已验证状态码。
  final int? status = nativeUsable ? _validStatus(native.httpStatusCode) : null;

  final String raws = raw.toLowerCase();
  final List<String> loweredCauses = <String>[
    for (final PlaybackErrorCause c
        in native?.causes ?? const <PlaybackErrorCause>[])
      '${c.className} ${c.message}'.toLowerCase(),
  ];
  final String causeText = loweredCauses.join(' ');
  final String nativeCode = (nativeUsable ? native.errorCode : '').trim();
  final String rawCode = nativeCode.isNotEmpty
      ? nativeCode
      : _extractExoCode(raw);
  final String codeLower = rawCode.toLowerCase();
  final String haystack = '$raw $causeText $codeLower';
  final String hay = haystack.toLowerCase();

  PlaybackErrorCategory category = PlaybackErrorCategory.unknown;
  if (status != null) {
    if (status == 401) {
      category = PlaybackErrorCategory.http401;
    } else if (status == 403) {
      category = PlaybackErrorCategory.http403;
    } else if (status == 404) {
      category = PlaybackErrorCategory.http404;
    } else if (status == 408) {
      category = PlaybackErrorCategory.http408;
    } else if (status == 429) {
      category = PlaybackErrorCategory.http429;
    } else if (status >= 500 && status <= 599) {
      category = PlaybackErrorCategory.http5xx;
    } else if (status >= 400) {
      category = PlaybackErrorCategory.http4xx;
    }
  } else {
    category = _classifyWithoutStatus(
      hay: hay,
      code: codeLower,
      raw: raws,
      causeText: causeText,
      localProxy: localProxy,
    );
  }

  final String message = _sanitizeMessage(
    nativeUsable && native.errorMessage.trim().isNotEmpty
        ? native.errorMessage
        : raw,
  );
  final String errorCode = rawCode.isNotEmpty
      ? rawCode
      : (nativeUsable && native.errorCodeNumeric != null
            ? '${native.errorCodeNumeric}'
            : '');
  final String requestStage =
      (nativeUsable && native.requestStageHint.isNotEmpty)
      ? native.requestStageHint
      : stage;
  final String errorSource = nativeUsable ? 'native_bridge' : 'exception_text';
  final List<PlaybackErrorCause> causes = <PlaybackErrorCause>[
    for (final PlaybackErrorCause c
        in native?.causes ?? const <PlaybackErrorCause>[])
      PlaybackErrorCause(
        className: _sanitizeClassName(c.className),
        message: _sanitizeMessage(c.message),
      ),
  ];

  return PlaybackErrorDiagnostics(
    category: category,
    httpStatusCode: status,
    errorCode: _sanitizeMessage(errorCode),
    errorMessage: message,
    requestStage: requestStage,
    mediaType: mediaType,
    isRetryable: category.isRetryable,
    sourceType: sourceType,
    occurredAt: (occurredAt ?? DateTime.now()).toUtc(),
    errorSource: errorSource,
    causes: causes,
    nativeReason: _sanitizeMessage(native?.reason ?? ''),
    rawErrorCode: rawCode,
  );
}

String _extractExoCode(String raw) {
  final RegExpMatch? m = RegExp(
    r'ERROR_CODE_[A-Z0-9_]+',
    caseSensitive: false,
  ).firstMatch(raw);
  return m?.group(0) ?? '';
}

PlaybackErrorCategory _classifyWithoutStatus({
  required String hay,
  required String code,
  required String raw,
  required String causeText,
  required bool localProxy,
}) {
  bool has(List<String> needles) => needles.any(hay.contains);

  // Media3 的稳定错误码优先。
  if (code.contains('error_code_parsing_') ||
      code.contains('error_code_io_file_not_found') ||
      code.contains('invalid_content_type')) {
    return PlaybackErrorCategory.parse;
  }
  if (code.contains('error_code_decoder_') ||
      code.contains('error_code_decoding_') ||
      code.contains('error_code_audio_track_init_failed') ||
      code.contains('error_code_audio_sink_init_failed') ||
      code.contains('video_frame_processing')) {
    return PlaybackErrorCategory.decode;
  }
  if (code.contains('error_code_drm_')) {
    return PlaybackErrorCategory.drm;
  }
  if (code.contains('error_code_timeout') ||
      code.contains('error_code_behind_live_window')) {
    return PlaybackErrorCategory.timeout;
  }
  if (code.contains('error_code_io_network_connection_timeout')) {
    return PlaybackErrorCategory.timeout;
  }
  if (code.contains('error_code_io_network_connection_failed') ||
      code.contains('error_code_io_read') ||
      code.contains('error_code_io_unexpected_load_error') ||
      code.contains('error_code_io_cleartext_not_permitted') ||
      code.contains('error_code_io_bad_http_status')) {
    return localProxy
        ? PlaybackErrorCategory.proxy
        : PlaybackErrorCategory.connection;
  }

  // 非 HTTP 的异常类型 / 异常文本。
  if (has(<String>[
    'unknownhostexception',
    'unable to resolve host',
    'failed host lookup',
    'no address associated',
    'nodename nor servname',
    '找不到主机',
    '域名解析失败',
  ])) {
    return PlaybackErrorCategory.dns;
  }
  if (has(<String>[
    'sslhandshakeexception',
    'sslpeerunverifiedexception',
    'sslhandshake',
    'certificateexception',
    'certificate verify failed',
    'trust anchor',
    'certpath',
    'ssl',
    'tls',
    'certificate',
  ])) {
    return PlaybackErrorCategory.tls;
  }
  if (has(<String>[
    'sockettimeoutexception',
    'timeout',
    'timed out',
    '超时',
    'timeoutexception',
  ])) {
    return PlaybackErrorCategory.timeout;
  }
  if (has(<String>[
    'connectexception',
    'connection refused',
    'failed to connect',
    'socketexception',
    'no route to host',
    'network is unreachable',
    'connection reset',
    'connection aborted',
    'broken pipe',
    'connection',
    '网络',
  ])) {
    return localProxy
        ? PlaybackErrorCategory.proxy
        : PlaybackErrorCategory.connection;
  }
  if (has(<String>['proxy', '代理'])) {
    return PlaybackErrorCategory.proxy;
  }
  if (has(<String>[
    'unrecognizedinputformat',
    'parserexception',
    'parser exception',
    'malformed',
    'unsupported format',
    '不是可播放的',
    '返回网页',
    'text/html',
    '播放清单',
    '视频格式无法解析',
  ])) {
    return PlaybackErrorCategory.parse;
  }
  if (has(<String>[
    'mediacodec',
    'decoder',
    'decode error',
    'decoding failed',
    'codec init',
    '解码',
  ])) {
    return PlaybackErrorCategory.decode;
  }
  if (has(<String>['drm', 'clearkey', 'license', 'encrypted'])) {
    return PlaybackErrorCategory.drm;
  }
  return PlaybackErrorCategory.unknown;
}

/// 供 UI 文案与日志共用的“媒体类型”标签（不写死地址）。
String mediaTypeLabel(String? kind, {String? hint}) {
  final String k = (kind ?? '').toLowerCase();
  if (k.contains('hls') || hint == 'hls') {
    return 'hls';
  }
  if (k.contains('dash') || hint == 'dash') {
    return 'dash';
  }
  if (k.contains('mp4') || k.contains('direct')) {
    return 'direct';
  }
  return k.isEmpty ? 'unknown' : k;
}
