import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_js/flutter_js.dart';

import 'esm_transform.dart';
import 'js_host_libs.dart';
import 'js_script_cache.dart';

/// JS 引擎构造器（测试注入用；生产默认 [JsSpiderEngine.new]）。
typedef JsEngineFactory = JsSpiderEngine Function();

/// TVBox JS 蜘蛛的执行引擎（移植自 MisaTV `js_spider_worker.dart` 的执行约定）。
///
/// 上游用一个独立 isolate 承载 QuickJS：因为 `req()` 这类同步网络调用会卡 UI，
/// 且 QuickJS 原生调用无法安全打断。本文件只落地**执行约定**这一层：
///
/// 1. 站点脚本先过 `transformToCjs`（ESM 蜘蛛脚本很常见）；
/// 2. 包进 `(function(module, exports, require){ ... })` 里执行，拿到 `module.exports`；
/// 3. 之后按 `action(args...)` 调导出函数，返回值统一按字符串取出，
///    由调用方决定按 CMS JSON 解析还是按播放信息归一化。
///
/// 网络桥接（`req()`/`joinUrl()` 等宿主函数）尚未接入：本文件里 `require('net')`
/// 之类会命中一层显式桩，返回可识别错误而不是静默返回 null，便于上层判因。
class JsSpiderEngine {
  JsSpiderEngine({String? moduleName}) : _moduleName = moduleName ?? 'spider';

  final String _moduleName;
  JavascriptRuntime? _runtime;
  bool _ready = false;
  bool _hostLoaded = false;

  bool get isReady => _ready;

  /// 从站点 `api`（脚本地址）取脚本并加载：先走 [JsScriptCache] 的
  /// 内存/磁盘/回源三段，再交给 [load]。
  ///
  /// 与上游一致：脚本来源是「站点声明的 api」，不是订阅里的 `ext`；
  /// 缓存键就是 api 原文（去掉首尾空白）。
  Future<void> open(
    JsScriptCache cache,
    String api, {
    String? ext,
    int timeoutSeconds = 15,
  }) async {
    final String source = await cache.load(api, timeoutSeconds: timeoutSeconds);
    load(source, ext: ext);
  }

  /// 宿主环境是同步阻塞的，这里保持同步语义，让调用方自己决定要不要放进 isolate。
  Map<String, Object?>? load(String source, {String? ext}) {
    final String cjs = transformToCjs(source, _moduleName);
    final JavascriptRuntime js = _ensureRuntime();
    final String bootstrap = buildBootstrapScript(cjs, ext: ext);
    final JsEvalResult result = js.evaluate(bootstrap);
    if (result.isError) {
      throw JsSpiderException('脚本初始化失败：${result.stringResult}');
    }
    _ready = true;
    return null;
  }

  /// 装载宿主库（cheerio / CryptoJS / 海阔规则 DSL）。
  ///
  /// 与上游 `js_bootstrap.dart` 的差别只有装载方式：上游靠 `require('cheerio.min.js')`
  /// 走「同步回调宿主」的桥，而 flutter_js 的 `sendMessage` 没有返回值，所以这里改成
  /// **Dart 侧读源码 → base64 传入 → 在 QuickJS 里按 CJS 执行 → 挂全局名**。
  ///
  /// 幂等：重复调用只会重装一次（`_hostLoaded`）。
  Future<void> loadHostLibs({bool force = false}) async {
    if (_hostLoaded && !force) {
      return;
    }
    final JavascriptRuntime js = _ensureRuntime();
    final JsEvalResult boot = js.evaluate(kBase64BootstrapScript);
    if (boot.isError) {
      throw JsSpiderException('宿主库引导脚本失败：${boot.stringResult}');
    }
    final String cheerio = await rootBundle.loadString(
      'assets/js_lib/cheerio.min.js',
    );
    final String crypto = await rootBundle.loadString(
      'assets/js_lib/crypto-js.js',
    );
    _evalOrThrow(
      js,
      buildHostModuleScript(
        // cheerio 在 assets 里是 ESM/UMD 混合体，先过同一套 ESM→CJS 变换，
        // 否则 QuickJS 会直接报 `unsupported keyword: export`。
        source: transformToCjs(cheerio, '__CHEERIO__'),
        moduleId: '__CHEERIO__',
        globalName: '__CHEERIO__',
      ),
      '装载 cheerio 失败',
    );
    _evalOrThrow(
      js,
      buildHostModuleScript(
        source: transformToCjs(crypto, '__CRYPTOJS__'),
        moduleId: '__CRYPTOJS__',
        globalName: '__CRYPTOJS__',
      ),
      '装载 CryptoJS 失败',
    );
    _evalOrThrow(js, kHostDslScriptSource, '装载海阔规则 DSL 失败');
    _hostLoaded = true;
  }

  /// 宿主库是否已装载（探针页据此显示「宿主库已接入」）。
  bool get hostReady => _hostLoaded;

  /// 求值一个表达式并把结果按字符串取出。
  ///
  /// 用来验证宿主库（`pdfh` / `pd` / `pdfa` 等全局函数）是否真的可用——
  /// 这些函数挂在 `globalThis` 上、不属于站点脚本的 `module.exports`，
  /// 不能走 [invoke]。
  String evaluateToString(String expression) {
    final JavascriptRuntime js = _ensureRuntime();
    final JsEvalResult result = js.evaluate(
      'JSON.stringify(String(($expression)))',
    );
    if (result.isError) {
      throw JsSpiderException('求值失败：${result.stringResult}');
    }
    final String raw = result.stringResult;
    if (raw.length >= 2 && raw.startsWith('"') && raw.endsWith('"')) {
      return raw.substring(1, raw.length - 1);
    }
    return raw;
  }

  void _evalOrThrow(JavascriptRuntime js, String script, String what) {
    final JsEvalResult result = js.evaluate(script);
    if (result.isError) {
      throw JsSpiderException('$what：${result.stringResult}');
    }
  }

  /// 调一个导出函数；`args` 会被 jsonEncode 成 JS 字面量。
  String invoke(String action, List<Object?> args) {
    if (!_ready) {
      throw JsSpiderException('脚本尚未加载');
    }
    final js = _ensureRuntime();
    final String literal = encodeArgs(args);
    // 用 `{v: ...}` 包一层再 stringify：蜘蛛既可能返回字符串（`JSON.stringify(obj)`），
    // 也可能直接返回对象；包一层才能在 Dart 侧无歧义地取出原样值，
    // 而不是把返回的字符串再转义一遍。
    final JsEvalResult result = js.evaluate(
      'JSON.stringify({v: __m3Call(${jsonQuote(action)}, $literal)})',
    );
    if (result.isError) {
      throw JsSpiderException('调用 $action 失败：${result.stringResult}');
    }
    final String raw = result.stringResult;
    if (raw == 'undefined' || raw == 'null' || raw.isEmpty) {
      return '';
    }
    final Object? decoded = jsonDecode(raw);
    if (decoded is! Map) {
      return raw;
    }
    final Object? value = decoded['v'];
    if (value == null) {
      return '';
    }
    return value is String ? value : jsonEncode(value);
  }

  /// 直接往宿主缓存里塞一条网络响应（测试与预取都用它）。
  void seedHttp(
    String key,
    String body, {
    int statusCode = 200,
    Map<String, String> headers = const <String, String>{},
  }) {
    final JavascriptRuntime runtime = _ensureRuntime();
    _evalOrThrow(
      runtime,
      '__m3HttpSeed(${jsonQuote(key)}, ${jsonQuote(body)}, $statusCode, '
          'JSON.parse(${jsonQuote(jsonEncode(headers))}))',
      '预置网络响应失败',
    );
  }

  /// 清掉上一轮顶层调用留下的网络响应缓存。
  ///
  /// 重放机制只需要在同一次 `invokeWithHttp` 的多个 round 之间复用已取回的
  /// 响应；跨顶层调用继续复用会让同一 URL 永远返回旧正文（播放地址刷新、
  /// Cookie 更新都会失效）。只在顶层入口清一次，round 内仍命中缓存。
  void _resetHttpReplayCache() {
    // 不在这里创建运行时：脚本尚未加载时 invokeWithHttp 应照旧抛
    // 「脚本尚未加载」，不能因为清缓存而把探针测试/冷启动路径提前初始化。
    final JavascriptRuntime? runtime = _runtime;
    if (runtime == null) {
      return;
    }
    _evalOrThrow(runtime, '__m3HttpReset()', '重置网络重放缓存失败');
  }

  /// 调一个导出函数，并在它调用 `req()` 缺数据时**真实取回再重放**。
  ///
  /// 进程内 QuickJS 没有同步网络（`flutter_js` 的 `evaluateAsync` 是
  /// `UnimplementedError`），所以 `req()` 在缺响应时抛
  /// `__M3_HTTP_MISSING__ <METHOD> <url>`；这里捕获、交给 [fetcher] 取回、
  /// 把响应塞进宿主缓存，然后重跑同一个动作。蜘蛛的 `homeContent/searchContent`
  /// 这类纯函数重跑是幂等的；超过 [maxRounds] 轮仍缺数据就如实报错，不返回假数据。
  Future<String> invokeWithHttp(
    String action,
    List<Object?> args, {
    required JsHttpFetcher fetcher,
    int maxRounds = 6,
  }) async {
    // 每次顶层调用都重新取网络响应，避免上一次调用留下的 __m3HttpCache
    // 让同一 URL（例如 playerContent）永远回放旧地址/旧 Cookie。
    _resetHttpReplayCache();
    for (int round = 0; round < maxRounds; round++) {
      String? signaled;
      try {
        final String result = invoke(action, args);
        if (!result.contains(_kHttpMissingMarker)) {
          return result;
        }
        // 引导脚本的 `__m3Call` 会把异常吃成 `{__error: ...}`，所以缺口既可能
        // 以异常出现、也可能以 `__error` 文本出现，两条路都要认。
        signaled = result;
      } on JsSpiderException catch (error) {
        if (!error.message.contains(_kHttpMissingMarker)) {
          rethrow;
        }
        signaled = error.message;
      }
      final List<JsHttpRequest> missing = _takeMissingRequests(signaled);
      if (missing.isEmpty) {
        throw JsSpiderException('请求缺口无法解析：$signaled');
      }
      for (final JsHttpRequest request in missing) {
        final JsHttpResponse response = await fetcher(request);
        seedHttp(
          request.key,
          response.body,
          statusCode: response.statusCode,
          headers: response.headers,
        );
      }
    }
    throw JsSpiderException(
      '网络重放 $maxRounds 轮仍未拿到 $action 需要的响应（可能是蜘蛛自己死循环请求）',
    );
  }

  static const String _kHttpMissingMarker = '__M3_HTTP_MISSING__';

  /// 从失败文本（异常消息或 `{__error}` 回显）里取出缺哪些 HTTP 响应。
  List<JsHttpRequest> _takeMissingRequests(String text) {
    final List<JsHttpRequest> out = <JsHttpRequest>[];
    try {
      final JsEvalResult result = _ensureRuntime().evaluate(
        'JSON.stringify(__m3HttpTakeMissing())',
      );
      if (!result.isError) {
        final Object? decoded = jsonDecode(result.stringResult);
        if (decoded is List) {
          for (final Object? item in decoded) {
            if (item is Map) {
              out.add(
                JsHttpRequest.fromJson(
                  item.map<String, dynamic>(
                    (Object? key, Object? value) =>
                        MapEntry<String, dynamic>('$key', value),
                  ),
                ),
              );
            } else if (item is String) {
              out.add(JsHttpRequest.fromKey(item));
            }
          }
        }
      }
    } catch (_) {
      // JS 侧已经不可用：退回从错误文本里解析，至少别把真实原因吞掉。
    }
    if (out.isNotEmpty) {
      return out;
    }
    final String message = text;
    const String marker = '$_kHttpMissingMarker ';
    int index = message.indexOf(marker);
    while (index >= 0) {
      final int start = index + marker.length;
      int end = message.indexOf('"', start);
      if (end < 0) {
        end = message.length;
      }
      final String key = message.substring(start, end).trim();
      if (key.isNotEmpty) {
        out.add(JsHttpRequest.fromKey(key));
      }
      index = message.indexOf(marker, end);
    }
    return out;
  }

  void dispose() {
    _runtime?.dispose();
    _runtime = null;
    _ready = false;
    _hostLoaded = false;
  }

  JavascriptRuntime _ensureRuntime() {
    final JavascriptRuntime? existing = _runtime;
    if (existing != null) {
      return existing;
    }
    final JavascriptRuntime created = getJavascriptRuntime();
    created.evaluate(buildHostStubScript());
    _runtime = created;
    return created;
  }
}

/// 宿主桥：`require()` 与几个常用模块名先给明确的桩实现。
/// 接入真实 net.js / crypto-js.js 之后，这里会被真正的模块表替换。
const String kHostStubScript = r'''
var __m3Modules = {};
var __m3HostMissing = function(name) {
  return { __error: '宿主模块未接入：' + name };
};
function require(name) {
  if (__m3Modules[name]) { return __m3Modules[name]; }
  var stub = __m3HostMissing(name);
  __m3Modules[name] = stub;
  return stub;
}
function joinUrl(base, path) {
  if (!path) { return base || ''; }
  if (/^https?:\/\//i.test(path)) { return path; }
  if (!base) { return path; }
  return base.replace(/\/+$/, '') + '/' + String(path).replace(/^\/+/, '');
}
// P4 收口：`req()` 在进程内 QuickJS 里没有同步网络，用「先记录缺口、Dart 取回、重放」的方式补上。
// 响应统一以对象保存：status/code/headers/body 都来自真实网络，不允许宿主猜成 200。
var __m3HttpCache = {};
var __m3HttpMissing = [];
var __m3HttpDetails = {};
function __m3HttpReset() {
  __m3HttpCache = {};
  __m3HttpMissing.length = 0;
  __m3HttpDetails = {};
  return true;
}
function __m3HttpHeaderSignature(headers) {
  var normalized = {};
  for (var name in (headers || {})) {
    if (Object.prototype.hasOwnProperty.call(headers, name)) {
      normalized[String(name).toLowerCase()] = String(headers[name]);
    }
  }
  var names = Object.keys(normalized).sort();
  var parts = [];
  for (var i = 0; i < names.length; i++) {
    parts.push(names[i] + ':' + normalized[names[i]]);
  }
  return parts.join('\n');
}
function __m3HttpHash(text) {
  var hash = 2166136261;
  for (var i = 0; i < text.length; i++) {
    hash ^= text.charCodeAt(i);
    hash = Math.imul(hash, 16777619);
  }
  return ('00000000' + (hash >>> 0).toString(16)).slice(-8);
}
function __m3HttpKey(method, url, body, headers) {
  var m = String(method || 'GET').toUpperCase();
  var key = m + ' ' + String(url);
  var signature = __m3HttpHeaderSignature(headers);
  if (signature) {
    key += ' ##h' + __m3HttpHash(signature);
  }
  if (body) {
    key += ' #' + String(body);
  }
  return key;
}
function __m3HttpSeed(key, body, status, headers) {
  var code = (typeof status === 'number') ? status : 200;
  var values = (headers && typeof headers === 'object') ? headers : {};
  __m3HttpCache[key] = {
    content: String(body),
    body: String(body),
    code: code,
    status: code,
    ok: code >= 200 && code < 300,
    headers: values
  };
  return true;
}
function __m3HttpTakeMissing() {
  var out = [];
  for (var i = 0; i < __m3HttpMissing.length; i++) {
    var key = __m3HttpMissing[i];
    var detail = __m3HttpDetails[key];
    if (detail) {
      out.push(detail);
    } else {
      out.push(key);
    }
  }
  __m3HttpMissing.length = 0;
  return out;
}
function __m3HttpGet(url, options, postType) {
  if (url && typeof url === 'object') { options = url; url = options.url; }
  options = options || {};
  var method = String(options.method || (postType ? 'POST' : 'GET')).toUpperCase();
  var body = options.body != null ? options.body : (options.postBody != null ? options.postBody : '');
  var headers = {};
  var rawHeaders = options.headers || options.header;
  if (rawHeaders && typeof rawHeaders === 'object') {
    for (var name in rawHeaders) {
      if (Object.prototype.hasOwnProperty.call(rawHeaders, name)) {
        headers[name] = String(rawHeaders[name]);
      }
    }
  }
  if (options.data != null) {
    body = (typeof options.data === 'string') ? options.data : JSON.stringify(options.data);
  } else if (body && typeof body === 'object') {
    body = JSON.stringify(body);
  }
  if (body && typeof body === 'object') { body = JSON.stringify(body); }
  body = (body === undefined || body === null) ? '' : String(body);
  if (options.data != null && typeof options.data !== 'string') {
    var hasJsonType = false;
    for (var hname in headers) {
      if (String(hname).toLowerCase() === 'content-type') { hasJsonType = true; }
    }
    if (!hasJsonType) { headers['content-type'] = 'application/json'; }
  }
  var key = __m3HttpKey(method, url, body, headers);
  if (Object.prototype.hasOwnProperty.call(__m3HttpCache, key)) {
    return __m3HttpCache[key];
  }
  if (!Object.prototype.hasOwnProperty.call(__m3HttpDetails, key)) {
    __m3HttpDetails[key] = {
      key: key,
      method: method,
      url: String(url),
      body: body,
      headers: headers
    };
  }
  if (__m3HttpMissing.indexOf(key) < 0) { __m3HttpMissing.push(key); }
  throw new Error('__M3_HTTP_MISSING__ ' + key);
}
function req(url, options, postType) {
  return __m3HttpGet(url, options, postType).body;
}
// 蜘蛛脚本对「网络函数」的写法不统一：海阔系的 `http()/request()` 返回响应对象，
// `req()` 返回正文串。两者走同一条重放通道，并携带真实状态、响应头与 URL。
function __m3HttpResponse(url, options) {
  return __m3HttpGet(url, options);
}
function http(url, options) { return __m3HttpResponse(url, options); }
function request(url, options) { return __m3HttpResponse(url, options); }
function fetch(url, options) { return __m3HttpResponse(url, options); }
function __m3Exports() { return typeof module !== 'undefined' ? module.exports : {}; }
''';

String buildHostStubScript() => kHostStubScript;

/// 生成「加载 CJS 模块 + 暴露 `__m3Call`」的引导脚本。
String buildBootstrapScript(String cjs, {String? ext}) {
  final String extLiteral = jsonQuote(ext ?? '');
  // 注：这里用字符串拼接而不是模板插值，避免脚本里的 `$` 被 Dart 解析。
  return 'var module = { exports: {} }; var exports = module.exports;\n'
      'var __m3Ext = $extLiteral;\n'
      '(function(module, exports, require) {\n'
      '$cjs\n'
      '})(module, module.exports, require);\n'
      'var __m3Rule = module.exports && module.exports.default !== undefined '
      '? module.exports.default : module.exports;\n'
      'var __m3Init = (__m3Rule && __m3Rule.init) || module.exports.init;\n'
      'if (typeof __m3Init === "function") { __m3Init.call(__m3Rule, __m3Ext); }\n'
      'function __m3Call(action, args) {\n'
      '  var fn = (__m3Rule && __m3Rule[action]) || module.exports[action];\n'
      '  if (typeof fn !== "function") { return { __error: "缺少方法：" + action }; }\n'
      '  try { return fn.apply(__m3Rule, args || []); }\n'
      '  catch (e) { return { __error: String(e) }; }\n'
      '}\n';
}

/// JSON 编码一个参数列表，作为 JS 调用的实参字面量。
String encodeArgs(List<Object?> args) {
  final StringBuffer buffer = StringBuffer('[');
  for (int i = 0; i < args.length; i++) {
    if (i > 0) {
      buffer.write(',');
    }
    buffer.write(_jsonEncodeScalar(args[i]));
  }
  buffer.write(']');
  return buffer.toString();
}

String _jsonEncodeScalar(Object? value) {
  if (value == null) {
    return 'null';
  }
  if (value is num || value is bool) {
    return '$value';
  }
  if (value is List) {
    return '[${value.map(_jsonEncodeScalar).join(',')}]';
  }
  if (value is Map) {
    final Iterable<String> parts = value.entries.map(
      (MapEntry<Object?, Object?> e) =>
          '${jsonQuote('${e.key}')}:${_jsonEncodeScalar(e.value)}',
    );
    return '{${parts.join(',')}}';
  }
  return jsonQuote('$value');
}

String jsonQuote(String raw) {
  final String escaped = raw
      .replaceAll(r'\', r'\\')
      .replaceAll('"', r'\"')
      .replaceAll('\n', r'\n')
      .replaceAll('\r', r'\r');
  return '"$escaped"';
}

/// 一次被 `req()` 记下的请求缺口。
///
/// key 形如 `GET https://x/a` 或 `POST https://x/b #body`，与 JS 侧
/// `__m3HttpKey` 逐字一致——它是缓存键，不能自己重新拼。带请求头的请求在
/// key 里附加 ` ##h<8-hex>` 签名，避免同一 URL 混用不同认证头时回放错响应。
class JsHttpRequest {
  const JsHttpRequest({
    required this.key,
    required this.method,
    required this.url,
    required this.body,
    this.headers = const <String, String>{},
  });

  factory JsHttpRequest.fromKey(String key) {
    final int firstSpace = key.indexOf(' ');
    if (firstSpace <= 0) {
      return JsHttpRequest(key: key, method: 'GET', url: key, body: '');
    }
    final String method = key.substring(0, firstSpace);
    String rest = key.substring(firstSpace + 1);
    final Match? headerSignature = RegExp(r' ##h[0-9a-f]{8}').firstMatch(rest);
    if (headerSignature != null) {
      rest = rest.replaceRange(headerSignature.start, headerSignature.end, '');
    }
    String body = '';
    final int hash = rest.indexOf(' #');
    if (hash >= 0) {
      body = rest.substring(hash + 2);
      rest = rest.substring(0, hash);
    }
    return JsHttpRequest(key: key, method: method, url: rest, body: body);
  }

  factory JsHttpRequest.fromJson(Map<String, dynamic> json) {
    final String method = (json['method'] ?? 'GET').toString().toUpperCase();
    final String url = (json['url'] ?? '').toString();
    final String body = (json['body'] ?? '').toString();
    String key = (json['key'] ?? '').toString();
    if (key.isEmpty) {
      key = '$method $url${body.isNotEmpty ? ' #$body' : ''}';
    }
    final Map<String, String> headers = <String, String>{};
    final Object? rawHeaders = json['headers'];
    if (rawHeaders is Map) {
      rawHeaders.forEach((Object? name, Object? value) {
        final String headerName = '${name ?? ''}'.trim();
        if (headerName.isNotEmpty && value != null) {
          headers[headerName] = '$value';
        }
      });
    }
    return JsHttpRequest(
      key: key,
      method: method,
      url: url,
      body: body,
      headers: headers,
    );
  }

  final String key;
  final String method;
  final String url;
  final String body;
  final Map<String, String> headers;

  bool get isPost => method.toUpperCase() != 'GET';
}

/// 取回一个请求的完整响应；抛异常表示这次取失败（会如实冒泡给调用方）。
class JsHttpResponse {
  const JsHttpResponse({
    required this.body,
    this.statusCode = 200,
    this.headers = const <String, String>{},
    this.url = '',
  });

  final String body;
  final int statusCode;
  final Map<String, String> headers;
  final String url;

  bool get ok => statusCode >= 200 && statusCode < 300;
}

/// 取回一个请求的完整响应；抛异常表示这次取失败（会如实冒泡给调用方）。
typedef JsHttpFetcher = Future<JsHttpResponse> Function(JsHttpRequest request);

class JsSpiderException implements Exception {
  JsSpiderException(this.message);

  final String message;

  @override
  String toString() => message;
}
