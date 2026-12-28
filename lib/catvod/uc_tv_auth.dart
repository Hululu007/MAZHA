import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:m3_catvod/catvod/pan_qr_http.dart';
import 'package:m3_catvod/catvod/secure_store.dart';

/// UC 电视端开放接口（App 官方扫码授权）的固定参数。
///
/// 这组参数来自 Guard / Alist 已验证的 UC TV 客户端；它们不是用户凭据，
/// 但 access_token / refresh_token / device_id 必须只留在 Keystore 与内存中。
const String kUcTvApiBase = 'https://open-api-drive.uc.cn';
const String kUcTvCodeApi = 'https://api.extscreen.com/ucdrive';
const String kUcTvClientId = '5acf882d27b74502b7040b0c65519aa7';
const String kUcTvSignKey = 'l3srvtd7p42l0d0x1u8d7yc8ye9kki4d';
const String kUcTvAppVer = '1.6.5';
const String kUcTvChannel = 'UCTVOFFICIALWEB';
const String kUcTvUserAgent =
    'Mozilla/5.0 (Linux; U; Android 13; zh-cn; M2004J7AC '
    'Build/UKQ1.231108.001) AppleWebKit/533.1 (KHTML, like Gecko) '
    'Mobile Safari/533.1';

const Map<String, String> _ucTvDeviceProfile = <String, String>{
  'device_brand': 'Xiaomi',
  'platform': 'tv',
  'device_name': 'M2004J7AC',
  'device_model': 'M2004J7AC',
  'build_device': 'M2004J7AC',
  'build_product': 'M2004J7AC',
  'device_gpu': 'Adreno (TM) 550',
  'activity_rect': '{}',
};

@immutable
class UcTvAuthException implements Exception {
  const UcTvAuthException(this.stage, this.detail, {this.userMessage = ''});

  /// request / poll / exchange / refresh / validate / storage
  final String stage;

  /// 固定错误分类或状态码；不得写入 token、refresh_token 或设备 ID。
  final String detail;
  final String userMessage;

  @override
  String toString() => 'UcTvAuthException(stage=$stage detail=$detail)';
}

@immutable
class UcTvQrTicket {
  const UcTvQrTicket({required this.imageBytes, required this.queryToken});

  final Uint8List imageBytes;
  final String queryToken;
}

enum UcTvProbeState { valid, expired, unknown }

@immutable
class UcTvProbeResult {
  const UcTvProbeResult({
    required this.state,
    required this.detail,
    this.httpStatus = 0,
    this.status = 0,
    this.errno = 0,
  });

  final UcTvProbeState state;
  final String detail;
  final int httpStatus;
  final int status;
  final int errno;
}

@immutable
class UcTvSession {
  const UcTvSession({
    required this.accessToken,
    required this.refreshToken,
    required this.deviceId,
    required this.expiresAt,
    this.scope = '',
  });

  final String accessToken;
  final String refreshToken;
  final String deviceId;

  /// 毫秒时间戳；0 表示服务端没有给出有效期，需要由 probe 判断。
  final int expiresAt;
  final String scope;

  bool get isComplete =>
      accessToken.trim().isNotEmpty &&
      refreshToken.trim().isNotEmpty &&
      deviceId.trim().isNotEmpty;

  bool isExpired(DateTime now, {Duration skew = const Duration(minutes: 2)}) {
    if (expiresAt <= 0) {
      return false;
    }
    return now.millisecondsSinceEpoch + skew.inMilliseconds >= expiresAt;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'device_id': deviceId,
    'expires_at': expiresAt,
    'scope': scope,
  };

  String toJsonString() => jsonEncode(toJson());

  static UcTvSession fromJsonString(String raw) {
    final Object? decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('uc tv session is not an object');
    }
    final Object? expires = decoded['expires_at'];
    final UcTvSession session = UcTvSession(
      accessToken: (decoded['access_token'] as String? ?? '').trim(),
      refreshToken: (decoded['refresh_token'] as String? ?? '').trim(),
      deviceId: (decoded['device_id'] as String? ?? '').trim(),
      expiresAt: expires is num ? expires.toInt() : 0,
      scope: (decoded['scope'] as String? ?? '').trim(),
    );
    if (!session.isComplete) {
      throw const FormatException('uc tv session is incomplete');
    }
    return session;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UcTvSession &&
          other.accessToken == accessToken &&
          other.refreshToken == refreshToken &&
          other.deviceId == deviceId &&
          other.expiresAt == expiresAt &&
          other.scope == scope;

  @override
  int get hashCode =>
      Object.hash(accessToken, refreshToken, deviceId, expiresAt, scope);
}

/// UC 电视端授权会话存储。
///
/// 读取/写入失败显式抛出 [UcTvAuthException]，不把损坏数据当成未登录，
/// 也不吞掉 Keystore 异常。设备 ID 单独存放，刷新令牌时保持稳定。
class UcTvCredentialsStore {
  UcTvCredentialsStore({SecureKeyValueStore? store})
    : _store = store ?? KeystoreSecureStore();

  static const String kSessionKey = 'uc.tv.v1';
  static const String kDeviceKey = 'uc.tv.device.v1';

  final SecureKeyValueStore _store;

  Future<String> deviceId() async {
    String existing;
    try {
      existing = ((await _store.read(kDeviceKey)) ?? '').trim();
    } catch (error) {
      throw UcTvAuthException('storage', 'device read ${error.runtimeType}');
    }
    if (_isDeviceId(existing)) {
      return existing;
    }
    final String created = _newDeviceId();
    try {
      await _store.write(kDeviceKey, created);
      String readBack;
      readBack = ((await _store.read(kDeviceKey)) ?? '').trim();
      if (readBack != created) {
        throw const UcTvAuthException('storage', 'device readback mismatch');
      }
    } on UcTvAuthException {
      rethrow;
    } catch (error) {
      throw UcTvAuthException('storage', 'device write ${error.runtimeType}');
    }
    return created;
  }

  Future<UcTvSession?> load() async {
    String raw;
    try {
      raw = ((await _store.read(kSessionKey)) ?? '').trim();
    } catch (error) {
      throw UcTvAuthException('storage', 'session read ${error.runtimeType}');
    }
    if (raw.isEmpty) {
      return null;
    }
    try {
      return UcTvSession.fromJsonString(raw);
    } on FormatException {
      throw const UcTvAuthException('storage', 'session corrupt');
    }
  }

  Future<void> save(UcTvSession session) async {
    if (!session.isComplete) {
      throw const UcTvAuthException('storage', 'session incomplete');
    }
    try {
      await _store.write(kSessionKey, session.toJsonString());
    } catch (error) {
      throw UcTvAuthException('storage', 'session write ${error.runtimeType}');
    }
  }

  Future<void> clear() async {
    try {
      await _store.delete(kSessionKey);
    } catch (error) {
      throw UcTvAuthException('storage', 'session delete ${error.runtimeType}');
    }
  }

  static bool _isDeviceId(String value) =>
      RegExp(r'^[0-9a-f]{32}$').hasMatch(value);

  static String _newDeviceId() {
    final Random random = Random.secure();
    final String seed =
        '${DateTime.now().microsecondsSinceEpoch}:'
        '${random.nextInt(0x7fffffff)}:${random.nextInt(0x7fffffff)}';
    return md5.convert(utf8.encode(seed)).toString();
  }
}

class _UcTvSigned {
  const _UcTvSigned(this.uri, this.headers);

  final Uri uri;
  final Map<String, String> headers;
}

/// UC 电视端开放接口客户端。
///
/// 所有请求经 [PanQrHttp]，默认走 [TvBoxPanQrHttp]（HTTPS 限制、独立 Cookie
/// 会话）。这里只在内存里处理 token，不打印任何 token 值。
class UcTvAuthClient {
  UcTvAuthClient({PanQrHttp? http, DateTime Function()? now})
    : _http =
          http ??
          DirectHttpsPanQrHttp(
            allowedHosts: <String>[
              Uri.parse(kUcTvApiBase).host,
              Uri.parse(kUcTvCodeApi).host,
            ],
          ),
      _now = now ?? DateTime.now;

  final PanQrHttp _http;
  final DateTime Function() _now;

  Future<UcTvQrTicket> requestQrCode({required String deviceId}) async {
    final _UcTvSigned signed = _sign(
      'GET',
      '/oauth/authorize',
      deviceId: deviceId,
      extraQuery: <String, String>{
        'auth_type': 'code',
        'client_id': kUcTvClientId,
        'scope': 'netdisk',
        'qrcode': '1',
        'qr_width': '460',
        'qr_height': '460',
      },
    );
    final PanQrHttpResponse response;
    try {
      response = await _http.send(
        signed.uri,
        headers: signed.headers,
        timeout: const Duration(seconds: 10),
      );
    } catch (error) {
      throw UcTvAuthException('request', 'http ${error.runtimeType}');
    }
    final Map<String, dynamic> json = _decodeObject('request', response);
    final int status = _intOf(json['status']) ?? 0;
    final int errno = _intOf(json['errno']) ?? 0;
    if (response.statusCode != 200 || status >= 400 || errno != 0) {
      throw UcTvAuthException('request', 'status=$status errno=$errno');
    }
    final String qr = (json['qr_data'] as String? ?? '').trim();
    final String token = (json['query_token'] as String? ?? '').trim();
    if (qr.isEmpty || token.isEmpty) {
      throw const UcTvAuthException('request', 'qr missing');
    }
    try {
      final String data = qr.contains(',')
          ? qr.substring(qr.indexOf(',') + 1)
          : qr;
      final List<int> bytes = base64Decode(data.replaceAll(RegExp(r'\s'), ''));
      if (bytes.isEmpty) {
        throw const FormatException('empty qr');
      }
      return UcTvQrTicket(
        imageBytes: Uint8List.fromList(bytes),
        queryToken: token,
      );
    } on FormatException {
      throw const UcTvAuthException('request', 'qr decode failed');
    }
  }

  /// 返回 null 表示用户尚未确认（errno 11003）。
  Future<String?> pollCode({
    required String queryToken,
    required String deviceId,
  }) async {
    final _UcTvSigned signed = _sign(
      'GET',
      '/oauth/code',
      deviceId: deviceId,
      extraQuery: <String, String>{
        'client_id': kUcTvClientId,
        'scope': 'netdisk',
        'query_token': queryToken,
      },
    );
    final PanQrHttpResponse response;
    try {
      response = await _http.send(
        signed.uri,
        headers: signed.headers,
        timeout: const Duration(seconds: 10),
      );
    } catch (error) {
      throw UcTvAuthException('poll', 'http ${error.runtimeType}');
    }
    // UC 的 /oauth/code 在“尚未确认授权”时返回 HTTP 400，但正文仍是
    // status=-1 / errno=11003。必须按正文识别 pending，不能把这次轮询当网络错误。
    final Map<String, dynamic> json = _decodeObject(
      'poll',
      response,
      allowHttp400: true,
    );
    final int status = _intOf(json['status']) ?? 0;
    final int errno = _intOf(json['errno']) ?? 0;
    if (status == -1 && errno == 11003) {
      return null;
    }
    if (response.statusCode != 200) {
      throw UcTvAuthException('poll', 'http=${response.statusCode}');
    }
    if (status >= 400 || errno != 0) {
      throw UcTvAuthException('poll', 'status=$status errno=$errno');
    }
    final String code = (json['code'] as String? ?? '').trim();
    return code.isEmpty ? null : code;
  }

  Future<UcTvSession> exchangeCode({
    required String code,
    required String deviceId,
  }) {
    return _tokenRequest(
      deviceId: deviceId,
      field: 'code',
      value: code,
      stage: 'exchange',
    );
  }

  Future<UcTvSession> refreshSession(UcTvSession session) {
    return _tokenRequest(
      deviceId: session.deviceId,
      field: 'refresh_token',
      value: session.refreshToken,
      stage: 'refresh',
    );
  }

  Future<UcTvSession> _tokenRequest({
    required String deviceId,
    required String field,
    required String value,
    required String stage,
  }) async {
    if (value.trim().isEmpty) {
      throw UcTvAuthException(stage, 'token empty');
    }
    final int timestamp = _now().millisecondsSinceEpoch;
    final String reqId = md5
        .convert(utf8.encode(deviceId + timestamp.toString()))
        .toString();
    final Map<String, String> body = <String, String>{
      'req_id': reqId,
      'app_ver': kUcTvAppVer,
      'device_id': deviceId,
      ..._ucTvDeviceProfile,
      'channel': kUcTvChannel,
      field: value,
    };
    final PanQrHttpResponse response;
    try {
      response = await _http.send(
        Uri.parse('$kUcTvCodeApi/token'),
        method: 'POST',
        headers: const <String, String>{
          'Accept': 'application/json, text/plain, */*',
          'Content-Type': 'application/json',
          'User-Agent': kUcTvUserAgent,
        },
        body: jsonEncode(body),
        timeout: const Duration(seconds: 10),
      );
    } catch (error) {
      throw UcTvAuthException(stage, 'http ${error.runtimeType}');
    }
    final Map<String, dynamic> json = _decodeObject(stage, response);
    final int code = _intOf(json['code']) ?? -1;
    final Object? data = json['data'];
    if (response.statusCode != 200 || code != 200 || data is! Map) {
      throw UcTvAuthException(stage, 'status=$code');
    }
    final Map<String, dynamic> payload = Map<String, dynamic>.from(data);
    final String access = (payload['access_token'] as String? ?? '').trim();
    final String refresh = (payload['refresh_token'] as String? ?? '').trim();
    final int expiresIn = _intOf(payload['expires_in']) ?? 0;
    if (access.isEmpty || refresh.isEmpty) {
      throw UcTvAuthException(stage, 'token missing');
    }
    return UcTvSession(
      accessToken: access,
      refreshToken: refresh,
      deviceId: deviceId,
      expiresAt: expiresIn > 0
          ? _now().millisecondsSinceEpoch + expiresIn * 1000
          : 0,
      scope: (payload['scope'] as String? ?? '').trim(),
    );
  }

  /// 调用 /user 核对 access_token；网络/网关异常返回 unknown，不能当登出。
  Future<UcTvProbeResult> probe(UcTvSession session) async {
    final _UcTvSigned signed = _sign(
      'GET',
      '/user',
      deviceId: session.deviceId,
      accessToken: session.accessToken,
      extraQuery: const <String, String>{'method': 'user_info'},
    );
    final PanQrHttpResponse response;
    try {
      response = await _http.send(
        signed.uri,
        headers: signed.headers,
        timeout: const Duration(seconds: 8),
      );
    } catch (error) {
      return UcTvProbeResult(
        state: UcTvProbeState.unknown,
        detail: 'http ${error.runtimeType}',
      );
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      return UcTvProbeResult(
        state: UcTvProbeState.expired,
        detail: 'http=${response.statusCode}',
        httpStatus: response.statusCode,
      );
    }
    if (response.statusCode != 200) {
      return UcTvProbeResult(
        state: UcTvProbeState.unknown,
        detail: 'http=${response.statusCode}',
        httpStatus: response.statusCode,
      );
    }
    Map<String, dynamic>? json;
    try {
      final Object? decoded = jsonDecode(response.text);
      if (decoded is Map<String, dynamic>) {
        json = decoded;
      }
    } on FormatException {
      json = null;
    }
    if (json == null) {
      return UcTvProbeResult(
        state: UcTvProbeState.unknown,
        detail: 'body not json',
        httpStatus: response.statusCode,
      );
    }
    final int status = _intOf(json['status']) ?? 0;
    final int errno = _intOf(json['errno']) ?? 0;
    if (errno == 10001 || (status == -1 && errno == 10001) || status == 401) {
      return UcTvProbeResult(
        state: UcTvProbeState.expired,
        detail: 'session rejected',
        httpStatus: response.statusCode,
        status: status,
        errno: errno,
      );
    }
    if (errno == 0 && status < 400) {
      return UcTvProbeResult(
        state: UcTvProbeState.valid,
        detail: 'ok',
        httpStatus: response.statusCode,
        status: status,
        errno: errno,
      );
    }
    return UcTvProbeResult(
      state: UcTvProbeState.unknown,
      detail: 'status=$status errno=$errno',
      httpStatus: response.statusCode,
      status: status,
      errno: errno,
    );
  }

  /// 确保会话仍可用；必要时刷新并再次 probe。未知网络失败抛 validate。
  Future<UcTvSession> ensureValid(UcTvSession session) async {
    UcTvProbeResult result;
    if (session.isExpired(_now())) {
      final UcTvSession refreshed = await refreshSession(session);
      result = await probe(refreshed);
      if (result.state == UcTvProbeState.valid) {
        return refreshed;
      }
      throw UcTvAuthException(
        result.state == UcTvProbeState.expired ? 'refresh' : 'validate',
        result.detail,
      );
    }
    result = await probe(session);
    if (result.state == UcTvProbeState.valid) {
      return session;
    }
    if (result.state == UcTvProbeState.unknown) {
      throw UcTvAuthException('validate', result.detail);
    }
    final UcTvSession refreshed = await refreshSession(session);
    result = await probe(refreshed);
    if (result.state == UcTvProbeState.valid) {
      return refreshed;
    }
    throw UcTvAuthException(
      result.state == UcTvProbeState.expired ? 'refresh' : 'validate',
      result.detail,
    );
  }

  _UcTvSigned _sign(
    String method,
    String pathname, {
    required String deviceId,
    String accessToken = '',
    Map<String, String> extraQuery = const <String, String>{},
  }) {
    final String timestamp = _now().millisecondsSinceEpoch.toString();
    final String reqId = md5
        .convert(utf8.encode(deviceId + timestamp))
        .toString();
    final String panToken = sha256
        .convert(utf8.encode('$method&$pathname&$timestamp&$kUcTvSignKey'))
        .toString();
    final Map<String, String> query = <String, String>{
      'req_id': reqId,
      'access_token': accessToken,
      'app_ver': kUcTvAppVer,
      'device_id': deviceId,
      ..._ucTvDeviceProfile,
      'channel': kUcTvChannel,
      ...extraQuery,
    };
    return _UcTvSigned(
      Uri.parse('$kUcTvApiBase$pathname').replace(queryParameters: query),
      <String, String>{
        'Accept': 'application/json, text/plain, */*',
        'User-Agent': kUcTvUserAgent,
        'x-pan-tm': timestamp,
        'x-pan-token': panToken,
        'x-pan-client-id': kUcTvClientId,
      },
    );
  }

  Map<String, dynamic> _decodeObject(
    String stage,
    PanQrHttpResponse response, {
    bool allowHttp400 = false,
  }) {
    if (response.statusCode != 200 &&
        !(allowHttp400 && response.statusCode == 400)) {
      throw UcTvAuthException(stage, 'http=${response.statusCode}');
    }
    try {
      final Object? decoded = jsonDecode(response.text);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } on FormatException {
      // fall through
    }
    throw UcTvAuthException(stage, 'body not json');
  }

  static int? _intOf(Object? value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    if (value is String) {
      return int.tryParse(value);
    }
    return null;
  }
}
