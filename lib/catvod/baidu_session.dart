/// 百度网盘会话：探测登录态、吸收新 Cookie、取 `uk`。
///
/// 移植自 MisaTV `lib/services/drive/baidu_session_io.dart`（GPL-3.0，同协议），
/// 保持它的三个判定原样：
/// 1. `/api/gettemplatevariable` 返回 `errno == 0` 才算**登录态**；
/// 2. `errno == -6` 是明确的**未登录/会话失效**；
/// 3. 其它情况（非 JSON、超时、5xx）返回 `valid == null` —— 状态未知，
///    调用方必须保持原状，**不能**把网络抖动当成登出。
///
/// 额外做了一件上游没做的事：把「网络探测」与「结果判定」拆开，
/// [evaluateBaiduProbe] 是纯函数，可以完全离线覆盖三种判定与 uk 回退。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:m3_catvod/catvod/pan_cookie.dart';
import 'package:m3_catvod/catvod/secure_store.dart';

const String _baiduUa =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/126.0.6478.61 Safari/537.36';
const String _baiduReferer = 'https://pan.baidu.com/';
const String _baiduTokenUrl =
    'https://pan.baidu.com/api/gettemplatevariable'
    '?fields=%5B%22bdstoken%22%2C%22uk%22%5D&channel=chunlei&web=1&app_id=250528'
    '&clienttype=0';
const String _baiduPanUinfoUrl =
    '${_baiduReferer}rest/2.0/xpan/nas?method=uinfo';

final RegExp _digitsRe = RegExp(r'^\d+$');

/// 一次会话探测的结果。
class BaiduSessionResult {
  const BaiduSessionResult({
    required this.cookie,
    required this.changed,
    this.valid,
    this.userId = '',
  });

  /// 合并过 `Set-Cookie` 的 Cookie 串。
  final String cookie;

  /// 与调用方传入的串是否不同（不同就必须回写存储，否则新 cookie 会丢）。
  final bool changed;

  /// `true` 登录态 / `false` 明确未登录 / `null` 状态未知。
  final bool? valid;

  /// 百度账号的 `uk`（纯数字），取不到时为空串。
  final String userId;

  bool get loggedIn => valid == true;

  bool get unknown => valid == null;
}

/// 一次 HTTP 探测的原始结果（把网络与判定分开，便于离线测试）。
class BaiduProbeRaw {
  const BaiduProbeRaw({
    required this.status,
    required this.body,
    this.setCookies = const <String>[],
  });

  final int status;
  final String body;
  final List<String> setCookies;
}

/// 纯函数：由「原始响应 + 原始 cookie」推导出会话结果。
///
/// [ukFromUinfo] 可选：当 `/api/gettemplatevariable` 的 `result.uk` 缺失时，
/// 用调用方提供的 `uk`（通常是 `xpan/nas?method=uinfo` 的结果）。
BaiduSessionResult evaluateBaiduProbe(
  String originalCookie,
  BaiduProbeRaw raw, {
  String ukFromUinfo = '',
}) {
  final String original = originalCookie.trim();
  final String base = sanitizeCookie(original);
  Map<String, dynamic>? json;
  try {
    final Object? decoded = jsonDecode(raw.body);
    if (decoded is Map<String, dynamic>) {
      json = decoded;
    }
  } catch (_) {
    // 非 JSON（网关错误页）→ 状态未知
  }
  final int? errno = (json?['errno'] as num?)?.toInt();
  final bool valid = raw.status == 200 && errno == 0;
  // -6 = 未登录 / 会话失效；其它负值是接口临时错误，不能误判成游客态。
  final bool guest = errno == -6;
  final String merged = mergeSetCookies(base, raw.setCookies);

  String uk = '';
  final Object? result = json?['result'];
  if (result is Map) {
    uk = '${result['uk'] ?? ''}'.trim();
  }
  if (!_digitsRe.hasMatch(uk) && ukFromUinfo.isNotEmpty) {
    uk = ukFromUinfo.trim();
  }

  return BaiduSessionResult(
    cookie: merged,
    changed: merged != original,
    valid: valid ? true : (guest ? false : null),
    userId: _digitsRe.hasMatch(uk) ? uk : '',
  );
}

/// 会话探测的可替换实现（单测注入，不发真网络）。
typedef BaiduProbe = Future<BaiduProbeRaw> Function(String cookie);

/// 真实探测：打 `/api/gettemplatevariable`；成功但缺 uk 时再补两次探测。
Future<BaiduSessionResult> refreshBaiduSession(
  String cookie, {
  BaiduProbe? probe,
  BaiduProbe? uinfoProbe,
}) async {
  final String original = cookie.trim();
  if (original.isEmpty) {
    return const BaiduSessionResult(cookie: '', changed: false, valid: null);
  }
  final BaiduProbe primary = probe ?? _probeToken;
  final BaiduProbe fallback = uinfoProbe ?? _probeUinfo;
  try {
    final BaiduProbeRaw raw = await primary(original);
    final BaiduSessionResult first = evaluateBaiduProbe(original, raw);
    if (!first.loggedIn) {
      debugPrint(
        'BAIDU session probe status=${raw.status} errno=${_probeErrno(raw)} '
        'valid=${first.valid} cookieLen=${original.length} '
        'keys=${_baiduCookieNames(original).join(',')}',
      );
      if (first.valid == false) {
        final BaiduSessionResult? recovered = await _probeBaiduCookieVariants(
          original,
          primary,
        );
        if (recovered != null) {
          return recovered;
        }
      }
    }
    if (!first.loggedIn || first.userId.isNotEmpty) {
      return first;
    }
    // 登录态已确认，但 uk 缺失：上游会再打两个接口补 uk（只影响展示，不影响可用性）。
    try {
      final BaiduSessionResult second = evaluateBaiduProbe(
        first.cookie,
        await fallback(first.cookie),
      );
      if (second.userId.isEmpty) {
        return first;
      }
      return BaiduSessionResult(
        cookie: first.cookie,
        changed: first.changed,
        valid: true,
        userId: second.userId,
      );
    } catch (_) {
      return first;
    }
  } catch (_) {
    return BaiduSessionResult(cookie: original, changed: false, valid: null);
  }
}

int? _probeErrno(BaiduProbeRaw raw) {
  try {
    final Object? decoded = jsonDecode(raw.body);
    if (decoded is Map) {
      return (decoded['errno'] as num?)?.toInt();
    }
  } catch (_) {
    // 只用于脱敏日志，不参与 valid 判定。
  }
  return null;
}

Map<String, String> _baiduCookieFields(String cookie) {
  final Map<String, String> fields = <String, String>{};
  for (final String segment in cookie.split(';')) {
    final int eq = segment.indexOf('=');
    if (eq <= 0) {
      continue;
    }
    final String name = segment.substring(0, eq).trim();
    final String value = segment.substring(eq + 1).trim();
    if (name.isEmpty || value.isEmpty) {
      continue;
    }
    fields[name] = value;
  }
  return fields;
}

String _joinBaiduCookieFields(Map<String, String> fields) {
  final List<String> parts = <String>[];
  fields.forEach((String name, String value) {
    if (name.isNotEmpty && value.isNotEmpty) {
      parts.add('$name=$value');
    }
  });
  return parts.join('; ');
}

List<String> _baiduCookieNames(String cookie) {
  final List<String> names = _baiduCookieFields(cookie).keys.toList();
  names.sort();
  return names;
}

class _BaiduProbeVariant {
  const _BaiduProbeVariant(
    this.name,
    this.fields, {
    required this.accept,
    required this.keepStoken,
  });

  final String name;
  final Map<String, String> fields;
  final bool accept;
  final bool keepStoken;
}

/// 百度扫码后的部分设备/产品 Cookie 组合会让网盘鉴权返回 -6。
/// 这里逐个尝试**不含任何值日志**的规范组合，只有接口真正返回 errno=0
/// 才会采用；诊断组合（删掉 STOKEN 等）只记录结果，不会被保存。
Future<BaiduSessionResult?> _probeBaiduCookieVariants(
  String cookie,
  BaiduProbe probe,
) async {
  final Map<String, String> base = _baiduCookieFields(cookie);
  if (!base.containsKey('BDUSS')) {
    return null;
  }
  final bool hadStoken = (base['STOKEN'] ?? '').isNotEmpty;
  Map<String, String> without(List<String> names) {
    final Map<String, String> copy = <String, String>{...base};
    for (final String name in names) {
      copy.remove(name);
    }
    return copy;
  }

  Map<String, String> only(List<String> names) {
    final Map<String, String> copy = <String, String>{};
    for (final String name in names) {
      final String value = base[name] ?? '';
      if (value.isNotEmpty) {
        copy[name] = value;
      }
    }
    return copy;
  }

  final List<_BaiduProbeVariant> variants = <_BaiduProbeVariant>[
    _BaiduProbeVariant(
      'drop_bduss_bfess',
      without(<String>['BDUSS_BFESS']),
      accept: true,
      keepStoken: true,
    ),
    _BaiduProbeVariant(
      'drop_baiduid',
      without(<String>['BAIDUID']),
      accept: true,
      keepStoken: true,
    ),
    _BaiduProbeVariant(
      'drop_bfess_baiduid',
      without(<String>['BDUSS_BFESS', 'BAIDUID']),
      accept: true,
      keepStoken: true,
    ),
    _BaiduProbeVariant(
      'bduss_stoken_ptoken',
      only(<String>['BDUSS', 'STOKEN', 'PTOKEN']),
      accept: true,
      keepStoken: true,
    ),
    _BaiduProbeVariant(
      'bduss_stoken',
      only(<String>['BDUSS', 'STOKEN']),
      accept: false,
      keepStoken: false,
    ),
    _BaiduProbeVariant(
      'bduss_ptoken',
      only(<String>['BDUSS', 'PTOKEN']),
      accept: false,
      keepStoken: false,
    ),
    _BaiduProbeVariant(
      'drop_ptoken',
      without(<String>['PTOKEN']),
      accept: false,
      keepStoken: true,
    ),
    _BaiduProbeVariant(
      'drop_stoken',
      without(<String>['STOKEN']),
      accept: false,
      keepStoken: false,
    ),
    _BaiduProbeVariant(
      'bduss_only',
      only(<String>['BDUSS']),
      accept: false,
      keepStoken: false,
    ),
  ];
  final Set<String> tried = <String>{};
  for (final _BaiduProbeVariant variant in variants) {
    final String candidate = _joinBaiduCookieFields(variant.fields);
    if (candidate.isEmpty || candidate == cookie || !tried.add(candidate)) {
      continue;
    }
    try {
      final BaiduProbeRaw raw = await probe(candidate);
      final BaiduSessionResult result = evaluateBaiduProbe(candidate, raw);
      debugPrint(
        'BAIDU session variant name=${variant.name} '
        'status=${raw.status} errno=${_probeErrno(raw)} valid=${result.valid} '
        'keys=${_baiduCookieNames(candidate).join(',')}',
      );
      if (result.valid != true) {
        continue;
      }
      if (!variant.accept) {
        debugPrint(
          'BAIDU session variant name=${variant.name} valid but not accepted '
          '(diagnostic only)',
        );
        continue;
      }
      final Map<String, String> resultFields = _baiduCookieFields(
        result.cookie,
      );
      if (hadStoken &&
          variant.keepStoken &&
          !resultFields.containsKey('STOKEN')) {
        debugPrint(
          'BAIDU session variant name=${variant.name} valid but lost STOKEN; '
          'not accepted',
        );
        continue;
      }
      return result;
    } catch (error) {
      debugPrint(
        'BAIDU session variant name=${variant.name} '
        'error=${error.runtimeType}',
      );
    }
  }
  return null;
}

Future<BaiduProbeRaw> _probeToken(String cookie) async {
  final HttpClient client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 12);
  try {
    final HttpClientRequest request = await client.getUrl(
      Uri.parse(_baiduTokenUrl),
    );
    request.headers
      ..set(HttpHeaders.userAgentHeader, _baiduUa)
      ..set(HttpHeaders.refererHeader, _baiduReferer)
      ..set(HttpHeaders.acceptHeader, 'application/json, text/plain, */*')
      ..set(HttpHeaders.cookieHeader, cookie);
    final HttpClientResponse response = await request.close().timeout(
      const Duration(seconds: 15),
    );
    final String body = await response.transform(utf8.decoder).join();
    return BaiduProbeRaw(
      status: response.statusCode,
      body: body,
      setCookies: _setCookiesOf(response),
    );
  } finally {
    client.close(force: true);
  }
}

Future<BaiduProbeRaw> _probeUinfo(String cookie) async {
  final HttpClient client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 12);
  try {
    final HttpClientRequest request = await client.getUrl(
      Uri.parse(_baiduPanUinfoUrl),
    );
    request.headers
      ..set(HttpHeaders.userAgentHeader, _baiduUa)
      ..set(HttpHeaders.refererHeader, _baiduReferer)
      ..set(HttpHeaders.acceptHeader, 'application/json, text/plain, */*')
      ..set(HttpHeaders.cookieHeader, cookie);
    final HttpClientResponse response = await request.close().timeout(
      const Duration(seconds: 12),
    );
    final String body = await response.transform(utf8.decoder).join();
    return BaiduProbeRaw(
      status: response.statusCode,
      body: body,
      setCookies: _setCookiesOf(response),
    );
  } finally {
    client.close(force: true);
  }
}

List<String> _setCookiesOf(HttpClientResponse response) {
  final List<String> out = <String>[];
  response.headers.forEach((String name, List<String> values) {
    if (name.toLowerCase() == 'set-cookie') {
      out.addAll(values);
    }
  });
  return out;
}

/// 百度登录态（Cookie）落盘：走 `SecureKeyValueStore`（Keystore），
/// 内存里留一份供同步判定，避免每次播放都读一次安全存储。
class BaiduCredential {
  BaiduCredential({SecureKeyValueStore? store})
    : _store = store ?? KeystoreSecureStore();

  static const String kCookieKey = 'baidu.cookie.v1';

  static String _cookie = '';
  static bool _loaded = false;

  final SecureKeyValueStore _store;

  /// 只有拿到 `BDUSS` 才算真登录：只有 `BAIDUID` 的是游客页。
  static bool isSessionCookie(String cookie) =>
      cookie.split(';').any((String seg) => seg.trim().startsWith('BDUSS='));

  static String get cookie => _cookie;

  static bool get isLoggedIn => isSessionCookie(_cookie);

  Future<void> load({bool force = false}) async {
    if (_loaded && !force) {
      return;
    }
    _loaded = true;
    try {
      final String raw = (await _store.read(kCookieKey)) ?? '';
      _cookie = isSessionCookie(raw) ? raw : '';
    } catch (_) {
      _cookie = '';
    }
  }

  Future<void> save(String cookie) async {
    final String value = sanitizeCookie(cookie);
    _cookie = isSessionCookie(value) ? value : '';
    if (_cookie.isEmpty) {
      await clear();
      return;
    }
    await _store.write(kCookieKey, _cookie);
  }

  Future<void> clear() async {
    _cookie = '';
    await _store.delete(kCookieKey);
  }

  /// 供单测重置内存态。
  static void resetForTest() {
    _cookie = '';
    _loaded = false;
  }
}
