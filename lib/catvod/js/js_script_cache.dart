import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;

import '../../tvbox/tvbox_http_runtime.dart';
import '../../tvbox/tvbox_persistent_cache.dart';

/// JS 蜘蛛脚本的获取与磁盘缓存（移植自 MisaTV `js_spider.dart` 的
/// `_scriptFor` / `_validateScript` / `_scriptCacheFile` 三段）。
///
/// 上游为什么值得照搬：
/// - **6 小时落盘缓存**：应用重启后不用把所有 `.js` 重新下一遍；
/// - **回源失败仍用旧缓存**：断网或源站挂掉时，源不该整个不可用；
/// - **脚本校验**：蜘蛛脚本服务器经常 200 返回一张 HTML 错误页，
///   直接 eval 会得到一句莫名其妙的语法错误，所以要先挡掉；
/// - **`//bb` 是 QuickJS 字节码**，源码执行器无法跑，必须给出人话；
/// - **`assets://` / `clan://` 是应用内置脚本**，不是网络地址，不能塞给 HttpClient。
///
/// 与上游的差异：这里把「取字节」抽成可注入的 [JsScriptFetcher]，
/// 便于单测覆盖过期、回退、校验等分支；真实实现见 [HttpJsScriptFetcher]。
class JsScriptCache {
  JsScriptCache({
    required this.fetcher,
    this.cacheDir,
    DateTime Function()? clock,
    this.ttl = const Duration(hours: 6),
    this.maxMemoryEntries = 64,
    this.persistentCache,
  }) : assert(maxMemoryEntries > 0),
       _clock = clock ?? DateTime.now;

  final JsScriptFetcher fetcher;
  final DateTime Function() _clock;
  final Duration ttl;
  final int maxMemoryEntries;
  final TvBoxPersistentCache? persistentCache;
  Directory? cacheDir;
  final Map<String, String> _memory = <String, String>{};

  /// Keep [maxMemoryEntries] most-recently-used scripts and drop the oldest.
  void _remember(String key, String text) {
    _memory.remove(key);
    _memory[key] = text;
    while (_memory.length > maxMemoryEntries) {
      _memory.remove(_memory.keys.first);
    }
  }

  /// 取脚本正文。命中内存 → 命中未过期磁盘 → 回源；回源失败时退回旧缓存。
  Future<String> load(String api, {int timeoutSeconds = 15}) async {
    final String key = api.trim();
    final String? memo = _memory.remove(key);
    if (memo != null) {
      _memory[key] = memo;
      return memo;
    }

    if (_isBundledAsset(key)) {
      // 与上游同口径：本应用不随包分发第三方脚本，直接说清原因。
      throw JsScriptException(
        '这个源要读取应用内置脚本（$key），但安装包里没有它。'
        '（`assets://` / `clan://` 是 CatVod 离线包的写法，'
        '本应用不随包分发第三方脚本；换用 http(s) 的源即可。）',
      );
    }

    final TvBoxPersistentCache? shared = persistentCache;
    if (shared != null) {
      try {
        final TvBoxCacheRead? read = await shared.read(
          TvBoxCacheNamespaces.js,
          key,
        );
        if (read != null && read.fresh) {
          _remember(key, read.entry.value);
          return read.entry.value;
        }
      } on Object {
        // Fall through to the network and retry the shared cache on failure.
      }
      try {
        final String downloaded = await fetcher.get(key, timeoutSeconds);
        final String text = validate(downloaded, key);
        try {
          await shared.write(TvBoxCacheNamespaces.js, key, text, ttl: ttl);
        } on Object {
          // Disk write failure only affects the next start.
        }
        _remember(key, text);
        return text;
      } on Object {
        try {
          final TvBoxCacheRead? stale = await shared.read(
            TvBoxCacheNamespaces.js,
            key,
          );
          if (stale != null) {
            _remember(key, stale.entry.value);
            return stale.entry.value;
          }
        } on Object {
          // No usable shared copy; surface the original fetch error.
        }
        rethrow;
      }
    }

    final File cacheFile = await _fileFor(key);
    String text = '';
    if (cacheFile.existsSync() &&
        _clock().difference(cacheFile.lastModifiedSync()) < ttl) {
      text = _tryRead(cacheFile, key);
    }
    if (text.isEmpty) {
      try {
        final String downloaded = await fetcher.get(key, timeoutSeconds);
        text = validate(downloaded, key);
        try {
          await cacheFile.writeAsString(text, flush: true);
        } catch (_) {
          // 磁盘写失败只影响下次启动，不影响本次。
        }
      } catch (error) {
        // 回源失败：能用旧缓存就继续用，否则把原始错误抛出去。
        if (cacheFile.existsSync()) {
          text = _tryRead(cacheFile, key);
        }
        if (text.isEmpty) {
          rethrow;
        }
      }
    }

    _remember(key, text);
    return text;
  }

  /// 校验脚本正文，返回去掉 BOM 与首尾空白后的文本。
  static String validate(String raw, String api) {
    final String text = raw.replaceFirst('\uFEFF', '').trim();
    if (text.isEmpty) {
      throw JsScriptException('JS 蜘蛛脚本为空：$api');
    }
    if (text.startsWith('//bb')) {
      throw JsScriptException('该 JS 蜘蛛是 QuickJS 字节码（//bb），当前内核无法执行');
    }
    if (text.startsWith('<') || text.toLowerCase().startsWith('not found')) {
      throw JsScriptException('JS 蜘蛛脚本返回了网页而不是脚本：$api');
    }
    return text;
  }

  /// 脚本指纹（上游用它判断「脚本换没换」，决定要不要重建站点运行时）。
  static String fingerprint(String text) =>
      crypto.md5.convert(utf8.encode(text)).toString();

  Future<File> _fileFor(String api) async {
    final Directory dir = cacheDir ??= await _defaultDir();
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    final String name = crypto.md5.convert(utf8.encode(api)).toString();
    return File('${dir.path}${Platform.pathSeparator}$name.js');
  }

  static Future<Directory> _defaultDir() async {
    final String? override = Platform.environment['M3_JS_CACHE_DIR'];
    if (override != null && override.isNotEmpty) {
      return Directory(override);
    }
    // 不依赖 path_provider，保持本文件可在纯 Dart 测试里跑。
    final String home =
        Platform.environment['HOME'] ??
        Platform.environment['USERPROFILE'] ??
        Directory.systemTemp.path;
    return Directory('$home${Platform.pathSeparator}.m3catvod_js_cache');
  }

  static bool _isBundledAsset(String api) =>
      api.startsWith('assets://') ||
      api.startsWith('clan://') ||
      api.startsWith('file://');

  String _tryRead(File file, String api) {
    try {
      return validate(file.readAsStringSync(), api);
    } catch (_) {
      return '';
    }
  }

  void clearMemory() => _memory.clear();
}

/// 取脚本正文的抽象：真实实现走网络，测试里注入假实现。
abstract class JsScriptFetcher {
  Future<String> get(String url, int timeoutSeconds);
}

/// 默认网络实现：超时、非 200 都算失败（与原 `_httpGet` 语义一致）。
/// P10-F：统一走 TvBoxHttpClient 的 SSRF 守卫与可信代理策略。
class HttpJsScriptFetcher implements JsScriptFetcher {
  HttpJsScriptFetcher({TvBoxHttpClient? client})
    : _client = client ?? TvBoxHttpClient();

  final TvBoxHttpClient _client;

  @override
  Future<String> get(String url, int timeoutSeconds) async {
    try {
      final HttpResponseData response = await _client.get(
        Uri.parse(url),
        siteKey: 'js-script',
        headers: const <String, String>{'User-Agent': 'okhttp/3.15'},
        timeout: Duration(seconds: timeoutSeconds),
        maxBytes: 8 * 1024 * 1024,
      );
      if (response.statusCode != HttpStatus.ok) {
        throw JsScriptException('脚本下载失败（HTTP ${response.statusCode}）：$url');
      }
      return response.text;
    } on JsScriptException {
      rethrow;
    } on TimeoutException {
      throw JsScriptException('脚本下载超时（${timeoutSeconds}s）：$url');
    } catch (error) {
      throw JsScriptException('脚本下载失败：$url（$error）');
    }
  }
}

class JsScriptException implements Exception {
  JsScriptException(this.message);

  final String message;

  @override
  String toString() => message;
}
