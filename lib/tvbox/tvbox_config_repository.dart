import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:m3_catvod/config/subscription_envelope.dart';
import 'package:m3_catvod/config/tvbox_config.dart';

import 'spider_ext_resolver.dart';
import 'tvbox_http_runtime.dart';

class ConfigDependency {
  const ConfigDependency({
    required this.siteKey,
    required this.kind,
    required this.reference,
    required this.resolved,
    this.ok = true,
    this.error = '',
  });

  final String siteKey;
  final String kind;
  final String reference;
  final String resolved;
  final bool ok;
  final String error;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'siteKey': siteKey,
    'kind': kind,
    'reference': reference,
    'resolved': resolved,
    'ok': ok,
    if (error.isNotEmpty) 'error': error,
  };

  factory ConfigDependency.fromJson(Map<String, dynamic> json) =>
      ConfigDependency(
        siteKey: '${json['siteKey'] ?? ''}',
        kind: '${json['kind'] ?? ''}',
        reference: '${json['reference'] ?? ''}',
        resolved: '${json['resolved'] ?? ''}',
        ok: json['ok'] == true,
        error: '${json['error'] ?? ''}',
      );
}

class ConfigSnapshot {
  const ConfigSnapshot({
    required this.url,
    required this.config,
    required this.version,
    required this.fetchedAt,
    this.etag = '',
    this.lastModified = '',
    this.dependencies = const <ConfigDependency>[],
  });

  final String url;
  final TvBoxConfig config;
  final String version;
  final DateTime fetchedAt;
  final String etag;
  final String lastModified;
  final List<ConfigDependency> dependencies;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'url': url,
    'config': config.toJson(),
    'version': version,
    'fetchedAt': fetchedAt.toUtc().toIso8601String(),
    'etag': etag,
    'lastModified': lastModified,
    'dependencies': dependencies
        .map((ConfigDependency d) => d.toJson())
        .toList(),
  };

  factory ConfigSnapshot.fromJson(Map<String, dynamic> json) => ConfigSnapshot(
    url: '${json['url'] ?? ''}',
    config: TvBoxConfig.fromJson(
      (json['config'] as Map? ?? <String, dynamic>{}).cast<String, dynamic>(),
    ),
    version: '${json['version'] ?? ''}',
    fetchedAt:
        DateTime.tryParse('${json['fetchedAt'] ?? ''}') ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    etag: '${json['etag'] ?? ''}',
    lastModified: '${json['lastModified'] ?? ''}',
    dependencies: <ConfigDependency>[
      for (final Object? item
          in (json['dependencies'] as List? ?? const <Object?>[]))
        if (item is Map)
          ConfigDependency.fromJson(item.cast<String, dynamic>()),
    ],
  );
}

/// Transport result for config downloads. Keeping it independent of
/// [TvBoxHttpClient] lets callers reuse the app's Dio stack while the cache,
/// conditional-request and rollback logic stays identical.
class ConfigFetchResponse {
  const ConfigFetchResponse({
    required this.statusCode,
    required this.bytes,
    required this.uri,
    this.headers = const <String, String>{},
  });

  final int statusCode;
  final List<int> bytes;
  final Uri uri;
  final Map<String, String> headers;
}

typedef ConfigFetcher = Future<ConfigFetchResponse> Function(
  Uri uri,
  Map<String, String> headers,
  Duration timeout,
);

class ConfigLoadResult {
  const ConfigLoadResult({
    required this.snapshot,
    required this.fromCache,
    required this.stale,
    this.error = '',
  });

  final ConfigSnapshot snapshot;
  final bool fromCache;

  /// True when refresh failed and the previous snapshot was retained.
  final bool stale;
  final String error;
}

class ConfigLoadException implements Exception {
  const ConfigLoadException(this.kind, this.message);
  final String kind;
  final String message;
  @override
  String toString() => 'ConfigLoadException($kind): $message';
}

abstract class ConfigCacheStore {
  Future<ConfigSnapshot?> read(String url);
  Future<void> write(ConfigSnapshot snapshot);
  Future<void> setActive(String url, String version);
  Future<List<ConfigSnapshot>> history(String url);
}

class MemoryConfigCacheStore implements ConfigCacheStore {
  final Map<String, List<ConfigSnapshot>> _data =
      <String, List<ConfigSnapshot>>{};

  @override
  Future<ConfigSnapshot?> read(String url) async {
    final List<ConfigSnapshot>? list = _data[url];
    return list == null || list.isEmpty ? null : list.last;
  }

  @override
  Future<void> write(ConfigSnapshot snapshot) async {
    final List<ConfigSnapshot> list = _data.putIfAbsent(
      snapshot.url,
      () => <ConfigSnapshot>[],
    );
    if (list.isEmpty || list.last.version != snapshot.version) {
      list.add(snapshot);
      while (list.length > 5) {
        list.removeAt(0);
      }
    } else {
      list[list.length - 1] = snapshot;
    }
  }

  @override
  Future<void> setActive(String url, String version) async {
    final List<ConfigSnapshot>? list = _data[url];
    if (list == null) return;
    final int index = list.indexWhere(
      (ConfigSnapshot s) => s.version == version,
    );
    if (index < 0) return;
    final ConfigSnapshot selected = list.removeAt(index);
    list.add(selected);
  }

  @override
  Future<List<ConfigSnapshot>> history(String url) async =>
      List<ConfigSnapshot>.unmodifiable(_data[url] ?? const <ConfigSnapshot>[]);
}

/// File-backed cache for app use. One JSON document per config URL holds the
/// retained versions (bounded to 5).
class FileConfigCacheStore implements ConfigCacheStore {
  FileConfigCacheStore(this.directory);

  final Directory directory;

  File _fileFor(String url) {
    final String name = sha256.convert(utf8.encode(url)).toString();
    return File('${directory.path}${Platform.pathSeparator}$name.json');
  }

  @override
  Future<ConfigSnapshot?> read(String url) async {
    final List<ConfigSnapshot> list = await history(url);
    return list.isEmpty ? null : list.last;
  }

  @override
  Future<List<ConfigSnapshot>> history(String url) async {
    final File file = _fileFor(url);
    if (!await file.exists()) return const <ConfigSnapshot>[];
    try {
      final Object? decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) return const <ConfigSnapshot>[];
      return <ConfigSnapshot>[
        for (final Object? item in decoded)
          if (item is Map)
            ConfigSnapshot.fromJson(item.cast<String, dynamic>()),
      ];
    } on Object {
      return const <ConfigSnapshot>[];
    }
  }

  @override
  Future<void> write(ConfigSnapshot snapshot) async {
    final List<ConfigSnapshot> list = List<ConfigSnapshot>.from(
      await history(snapshot.url),
    );
    if (list.isEmpty || list.last.version != snapshot.version) {
      list.add(snapshot);
    } else {
      list[list.length - 1] = snapshot;
    }
    while (list.length > 5) {
      list.removeAt(0);
    }
    await _save(snapshot.url, list);
  }

  @override
  Future<void> setActive(String url, String version) async {
    final List<ConfigSnapshot> list = List<ConfigSnapshot>.from(
      await history(url),
    );
    final int index = list.indexWhere(
      (ConfigSnapshot s) => s.version == version,
    );
    if (index < 0) return;
    final ConfigSnapshot selected = list.removeAt(index);
    list.add(selected);
    await _save(url, list);
  }

  Future<void> _save(String url, List<ConfigSnapshot> list) async {
    await directory.create(recursive: true);
    final File target = _fileFor(url);
    final File temp = File('${target.path}.tmp');
    await temp.writeAsString(
      jsonEncode(list.map((ConfigSnapshot s) => s.toJson()).toList()),
      flush: true,
    );
    await temp.rename(target.path);
  }
}

/// P10-E7: Config URL → download → decode → parse → dependency resolve →
/// validate → commit. A failed refresh leaves the last good snapshot intact.
class TvBoxConfigRepository {
  TvBoxConfigRepository({
    TvBoxHttpClient? client,
    ConfigCacheStore? cache,
    SpiderExtResolver? extResolver,
    this.fetcher,
  }) : client = client ?? TvBoxHttpClient(),
       cache = cache ?? MemoryConfigCacheStore(),
       extResolver =
           extResolver ??
           SpiderExtResolver(client: client ?? TvBoxHttpClient());

  final TvBoxHttpClient client;
  final ConfigCacheStore cache;
  final SpiderExtResolver extResolver;
  final ConfigFetcher? fetcher;

  ConfigSnapshot? _active;
  final Map<String, Future<void>> _urlLocks = <String, Future<void>>{};
  final Map<String, ({String digest, DateTime at})> _dependencyCache =
      <String, ({String digest, DateTime at})>{};

  ConfigSnapshot? get active => _active;
  String? get activeVersion => _active?.version;

  /// Load with conditional requests. If refresh fails and a cached snapshot
  /// exists, returns it flagged stale instead of destroying a working config.
  ///
  /// Serializes refreshes of the same URL so an older download can never
  /// overwrite a newer one. [expectedSha256] pins the raw response body;
  /// [verifyDependencies] additionally verifies declared JAR checksums before
  /// the snapshot is committed.
  Future<ConfigLoadResult> load(
    String url, {
    bool force = false,
    String? expectedSha256,
    bool verifyDependencies = false,
  }) async {
    final String normalizedUrl = url.trim();
    final Future<void>? previous = _urlLocks[normalizedUrl];
    final Completer<void> done = Completer<void>();
    final Future<void> gate = done.future;
    _urlLocks[normalizedUrl] = gate;
    if (previous != null) {
      await previous;
    }
    try {
      return await _loadNow(
        normalizedUrl,
        force: force,
        expectedSha256: expectedSha256,
        verifyDependencies: verifyDependencies,
      );
    } finally {
      done.complete();
      if (identical(_urlLocks[normalizedUrl], gate)) {
        final Future<void>? _ = _urlLocks.remove(normalizedUrl);
      }
    }
  }

  Future<ConfigLoadResult> _loadNow(
    String normalizedUrl, {
    required bool force,
    String? expectedSha256,
    required bool verifyDependencies,
  }) async {
    final Uri? uri = Uri.tryParse(normalizedUrl);
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
      throw const ConfigLoadException('invalidUrl', '配置地址仅支持 http/https');
    }
    final String? expected = expectedSha256?.trim().toLowerCase();
    if (expected != null &&
        expected.isNotEmpty &&
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(expected)) {
      throw const ConfigLoadException('invalidSha256', 'expectedSha256 必须为 64 位十六进制');
    }
    final ConfigSnapshot? cached = force
        ? null
        : await cache.read(normalizedUrl);
    try {
      final Map<String, String> headers = <String, String>{};
      if (cached != null && cached.etag.isNotEmpty) {
        headers['if-none-match'] = cached.etag;
      }
      if (cached != null && cached.lastModified.isNotEmpty) {
        headers['if-modified-since'] = cached.lastModified;
      }
      final ConfigFetchResponse response = await _fetch(
        uri,
        headers,
        normalizedUrl,
      );
      if (response.statusCode == 304 && cached != null) {
        final ConfigSnapshot current = await _migrateCached(cached);
        if (verifyDependencies) {
          await _verifyDependencies(current.config);
        }
        _active = current;
        return ConfigLoadResult(
          snapshot: current,
          fromCache: true,
          stale: false,
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ConfigLoadException('http', '配置源 HTTP ${response.statusCode}');
      }
      if (expected != null && expected.isNotEmpty) {
        final String actual = sha256.convert(response.bytes).toString();
        if (actual != expected) {
          throw const ConfigLoadException('checksum', '配置正文 SHA-256 校验失败');
        }
      }
      String body;
      try {
        body = decodeSubscriptionBytes(response.bytes);
      } on SubscriptionEnvelopeException catch (error) {
        throw ConfigLoadException('decode', error.toString());
      }
      final TvBoxConfig parsed = _parse(body, response.uri.toString());
      final List<ConfigDependency> dependencies = _resolveDependencies(
        parsed,
        response.uri.toString(),
      );
      if (verifyDependencies) {
        await _verifyDependencies(parsed);
      }
      final String version = sha256
          .convert(utf8.encode(jsonEncode(parsed.toJson())))
          .toString();
      final ConfigSnapshot snapshot = ConfigSnapshot(
        url: normalizedUrl,
        config: parsed,
        version: version,
        fetchedAt: DateTime.now().toUtc(),
        etag: response.headers['etag'] ?? '',
        lastModified: response.headers['last-modified'] ?? '',
        dependencies: dependencies,
      );
      // Commit only after parse + dependency normalization + validation succeed.
      await cache.write(snapshot);
      _active = snapshot;
      return ConfigLoadResult(
        snapshot: snapshot,
        fromCache: false,
        stale: false,
      );
    } on Object catch (error) {
      final ConfigSnapshot? previousRaw = await cache.read(normalizedUrl);
      if (previousRaw != null) {
        final ConfigSnapshot previous = await _migrateCached(previousRaw);
        _active = previous;
        return ConfigLoadResult(
          snapshot: previous,
          fromCache: true,
          stale: true,
          error: error.toString(),
        );
      }
      if (error is ConfigLoadException) rethrow;
      throw ConfigLoadException('fetch', error.toString());
    }
  }

  Future<ConfigFetchResponse> _fetch(
    Uri uri,
    Map<String, String> headers,
    String siteKey,
  ) async {
    final ConfigFetcher? fetcher = this.fetcher;
    if (fetcher != null) {
      return fetcher(uri, headers, const Duration(seconds: 20));
    }
    final HttpResponseData response = await client.get(
      uri,
      siteKey: 'config:$siteKey',
      headers: <String, String>{
        'User-Agent': 'okhttp/3.15',
        'Accept': '*/*',
        ...headers,
      },
      timeout: const Duration(seconds: 20),
      maxBytes: 8 * 1024 * 1024,
    );
    final Map<String, String> out = <String, String>{};
    final String? etag = response.headers.value('etag');
    final String? modified = response.headers.value('last-modified');
    if (etag != null && etag.isNotEmpty) out['etag'] = etag;
    if (modified != null && modified.isNotEmpty) {
      out['last-modified'] = modified;
    }
    return ConfigFetchResponse(
      statusCode: response.statusCode,
      bytes: response.bytes,
      uri: response.uri,
      headers: out,
    );
  }

  Future<void> _verifyDependencies(TvBoxConfig config) async {
    final List<String> specs = <String>[
      ...?config.spider?.toString().split('|'),
      for (final TvBoxSite site in config.sites)
        ...?site.jar?.split('|'),
    ];
    final Set<String> checked = <String>{};
    for (final String raw in specs) {
      final String spec = raw.trim();
      if (spec.isEmpty || !checked.add(spec)) continue;
      final List<String> parts = spec.split(';');
      final String url = parts.first.trim();
      String? md5Expected;
      String? sha256Expected;
      for (int i = 1; i + 1 < parts.length; i += 2) {
        final String key = parts[i].trim().toLowerCase();
        final String value = parts[i + 1].trim().toLowerCase();
        if (key == 'md5') md5Expected = value;
        if (key == 'sha256') sha256Expected = value;
      }
      if (md5Expected == null && sha256Expected == null) continue;
      final Uri? uri = Uri.tryParse(url);
      if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
        throw const ConfigLoadException('dependency', '依赖 JAR 地址无效');
      }
      final String cacheKey = '$url|${md5Expected ?? ''}|${sha256Expected ?? ''}';
      final ({String digest, DateTime at})? cached = _dependencyCache[cacheKey];
      String? actualSha = cached != null &&
              DateTime.now().difference(cached.at) < const Duration(minutes: 10)
          ? cached.digest
          : null;
      List<int>? bytes;
      if (actualSha == null) {
        final HttpResponseData response;
        try {
          response = await client.get(
            uri,
            siteKey: 'dependency:${uri.host}',
            headers: const <String, String>{
              'User-Agent': 'okhttp/3.15',
              'Accept': '*/*',
            },
            timeout: const Duration(seconds: 25),
            maxBytes: 16 * 1024 * 1024,
          );
        } on Object catch (error) {
          throw ConfigLoadException('dependency', '依赖下载失败 ${uri.host}: $error');
        }
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw ConfigLoadException(
            'dependency',
            '依赖 JAR HTTP ${response.statusCode}: ${uri.host}',
          );
        }
        bytes = response.bytes;
        actualSha = sha256.convert(bytes).toString();
      }
      if (sha256Expected != null && actualSha != sha256Expected) {
        throw ConfigLoadException(
          'dependency',
          '依赖 JAR SHA-256 校验失败: ${uri.host}',
        );
      }
      if (md5Expected != null) {
        bytes ??= const <int>[];
        // A cached entry stores only the SHA-256; fetch once when MD5 is also
        // pinned so both checks are performed against the same bytes.
        if (bytes.isEmpty) {
          final HttpResponseData response = await client.get(
            uri,
            siteKey: 'dependency:${uri.host}',
            timeout: const Duration(seconds: 25),
            maxBytes: 16 * 1024 * 1024,
          );
          if (response.statusCode < 200 || response.statusCode >= 300) {
            throw ConfigLoadException(
              'dependency',
              '依赖 JAR HTTP ${response.statusCode}: ${uri.host}',
            );
          }
          bytes = response.bytes;
        }
        final String actualMd5 = md5.convert(bytes).toString();
        if (actualMd5 != md5Expected) {
          throw ConfigLoadException(
            'dependency',
            '依赖 JAR MD5 校验失败: ${uri.host}',
          );
        }
      }
      _dependencyCache[cacheKey] = (
        digest: actualSha,
        at: DateTime.now(),
      );
    }
  }

  /// Re-apply URL normalization to old cached snapshots. Relative site APIs
  /// added in P10-E (`.xml`, `.py`, playlist files) must not stay unresolved
  /// merely because a conditional refresh returned 304.
  Future<ConfigSnapshot> _migrateCached(ConfigSnapshot snapshot) async {
    final TvBoxConfig normalized = normalizeConfig(
      snapshot.config,
      snapshot.url,
    );
    if (jsonEncode(normalized.toJson()) ==
        jsonEncode(snapshot.config.toJson())) {
      return snapshot;
    }
    final ConfigSnapshot migrated = ConfigSnapshot(
      url: snapshot.url,
      config: normalized,
      version: sha256
          .convert(utf8.encode(jsonEncode(normalized.toJson())))
          .toString(),
      fetchedAt: snapshot.fetchedAt,
      etag: snapshot.etag,
      lastModified: snapshot.lastModified,
      dependencies: _resolveDependencies(normalized, snapshot.url),
    );
    await cache.write(migrated);
    return migrated;
  }

  /// Roll back to the previous retained version without touching the network.
  Future<ConfigSnapshot?> rollback(String url) async {
    final List<ConfigSnapshot> list = await cache.history(url);
    if (list.length < 2) return null;
    final ConfigSnapshot previous = list[list.length - 2];
    await cache.setActive(url, previous.version);
    _active = previous;
    return previous;
  }

  TvBoxConfig _parse(String body, String baseUrl) {
    String text = body.trim();
    final int start = text.indexOf('{');
    final int end = text.lastIndexOf('}');
    if (start < 0 || end <= start) {
      throw const ConfigLoadException('format', '配置正文没有 JSON 对象');
    }
    text = text.substring(start, end + 1);
    final Object? decoded;
    try {
      decoded = jsonDecode(text);
    } on Object catch (error) {
      throw ConfigLoadException('json', error.toString());
    }
    if (decoded is! Map) {
      throw const ConfigLoadException('format', '配置 JSON 顶层不是对象');
    }
    final TvBoxConfig config = TvBoxConfig.fromJson(
      decoded.cast<String, dynamic>(),
    );
    if (!config.isValid) {
      throw const ConfigLoadException('empty', '配置中没有 sites/parses/lives');
    }
    return normalizeConfig(config, baseUrl);
  }

  static TvBoxConfig normalizeConfig(TvBoxConfig config, String baseUrl) {
    final String? spider = _resolveJar(config.spider?.toString(), baseUrl);
    final List<TvBoxSite> sites = <TvBoxSite>[];
    for (final TvBoxSite site in config.sites) {
      String? api = site.api?.trim();
      String? ext = site.ext?.trim();
      if (api != null && api.isNotEmpty) {
        final String path = api.split(';').first;
        final Uri? parsedApi = Uri.tryParse(path);
        final bool relativeLike =
            parsedApi != null &&
            !parsedApi.hasScheme &&
            !path.startsWith('csp_') &&
            (path.startsWith('./') ||
                path.startsWith('../') ||
                path.startsWith('/') ||
                path.endsWith('.js') ||
                path.endsWith('.json') ||
                path.endsWith('.php') ||
                path.endsWith('.txt') ||
                path.endsWith('.xml') ||
                path.endsWith('.py') ||
                path.endsWith('.m3u') ||
                path.endsWith('.m3u8') ||
                path.endsWith('.html') ||
                path.contains('/') ||
                path.contains('?'));
        if (api.startsWith('js:') || relativeLike) {
          final bool jsPrefix = api.startsWith('js:');
          final String raw = jsPrefix ? api.substring(3) : api;
          final String resolved = SpiderExtResolver.resolveUrl(baseUrl, raw);
          api = jsPrefix ? 'js:$resolved' : resolved;
        }
      }
      if (ext != null &&
          ext.isNotEmpty &&
          !ext.startsWith('{') &&
          !ext.startsWith('[')) {
        ext = _resolveExtIfPath(ext, baseUrl);
      }
      final String? jar = _resolveJar(site.jar, baseUrl);
      sites.add(site.withApi(api ?? '').withExt(ext).copyWithJar(jar));
    }
    final List<TvBoxParse> parses = <TvBoxParse>[
      for (final TvBoxParse p in config.parses)
        TvBoxParse(
          name: p.name,
          type: p.type,
          url: _resolveIfUrl(p.url, baseUrl),
          host: p.host,
          flag: p.flag,
          ext: p.ext,
          header: p.header,
          extra: p.extra,
        ),
    ];
    final List<TvBoxLive> lives = <TvBoxLive>[
      for (final TvBoxLive l in config.lives)
        TvBoxLive(
          name: l.name,
          url: _resolveIfUrl(l.url, baseUrl),
          type: l.type,
          api: _resolveIfUrl(l.api, baseUrl),
          epg: l.epg.isEmpty
              ? l.epg
              : SpiderExtResolver.resolveUrl(baseUrl, l.epg),
          ua: l.ua,
          origin: l.origin,
          referer: l.referer,
          header: l.header,
          ext: l.ext,
          groups: l.groups,
          timeout: l.timeout,
          extra: l.extra,
        ),
    ];
    final TvBoxConfig normalized = TvBoxConfig(
      spider: spider,
      wallpaper: config.wallpaper,
      logo: config.logo,
      sites: sites,
      parses: parses,
      lives: lives,
      hosts: config.hosts,
      headers: config.headers,
      doh: config.doh,
      rules: config.rules,
      ads: config.ads,
      flags: config.flags,
      extra: config.extra,
    );
    return normalized;
  }

  static String _resolveIfUrl(String raw, String baseUrl) {
    final String value = raw.trim();
    if (value.isEmpty) return value;
    final Uri? uri = Uri.tryParse(value);
    if (uri == null) return value;
    if (uri.hasScheme) return value;
    final bool looksPath =
        value.startsWith('./') ||
        value.startsWith('../') ||
        value.startsWith('/') ||
        value.contains('/') ||
        value.contains('?') ||
        value.endsWith('.json') ||
        value.endsWith('.txt') ||
        value.endsWith('.xml') ||
        value.endsWith('.m3u') ||
        value.endsWith('.m3u8') ||
        value.endsWith('.html') ||
        value.endsWith('.js') ||
        value.endsWith('.php') ||
        value.endsWith('.py');
    return looksPath ? SpiderExtResolver.resolveUrl(baseUrl, value) : value;
  }

  static String? _resolveJar(String? raw, String baseUrl) {
    if (raw == null || raw.trim().isEmpty) return raw;
    final List<String> segments = raw.trim().split('|');
    if (segments.length > 1) {
      return segments
          .map((String segment) => _resolveJarSegment(segment, baseUrl))
          .join('|');
    }
    return _resolveJarSegment(raw, baseUrl);
  }

  static String _resolveJarSegment(String segment, String baseUrl) {
    final List<String> parts = segment.split(';');
    final String first = parts.first.trim();
    if (first.isEmpty) return segment;
    final String resolved = SpiderExtResolver.resolveUrl(baseUrl, first);
    return parts.length == 1
        ? resolved
        : '$resolved;${parts.skip(1).join(';')}';
  }

  static String _resolveExtIfPath(String ext, String baseUrl) {
    final List<String> parts = ext.split(';');
    final String head = parts.first.trim();
    final Uri? uri = Uri.tryParse(head);
    if (uri != null && uri.hasScheme) return ext;
    final bool looksPath =
        head.startsWith('./') ||
        head.startsWith('../') ||
        head.startsWith('/') ||
        head.endsWith('.js') ||
        head.endsWith('.json') ||
        head.endsWith('.txt') ||
        head.endsWith('.xml') ||
        head.endsWith('.m3u') ||
        head.endsWith('.m3u8') ||
        head.endsWith('.html');
    if (!looksPath) return ext;
    final String resolved = SpiderExtResolver.resolveUrl(baseUrl, head);
    return parts.length == 1
        ? resolved
        : '$resolved;${parts.skip(1).join(';')}';
  }

  List<ConfigDependency> _resolveDependencies(
    TvBoxConfig config,
    String baseUrl,
  ) {
    final List<ConfigDependency> out = <ConfigDependency>[];
    if (config.spider != null && config.spider!.trim().isNotEmpty) {
      out.add(
        ConfigDependency(
          siteKey: '*',
          kind: 'spider-jar',
          reference: config.spider!,
          resolved: config.spider!,
        ),
      );
    }
    for (final TvBoxSite site in config.sites) {
      if (site.jar != null && site.jar!.trim().isNotEmpty) {
        out.add(
          ConfigDependency(
            siteKey: site.key,
            kind: 'site-jar',
            reference: site.jar!,
            resolved: site.jar!,
          ),
        );
      }
      final String api = site.api ?? '';
      if (api.endsWith('.js') || api.startsWith('js:')) {
        out.add(
          ConfigDependency(
            siteKey: site.key,
            kind: 'js-spider',
            reference: api,
            resolved: api,
          ),
        );
      }
      final String ext = site.ext ?? '';
      if (ext.startsWith('http://') || ext.startsWith('https://')) {
        out.add(
          ConfigDependency(
            siteKey: site.key,
            kind: 'ext',
            reference: ext,
            resolved: ext,
          ),
        );
      }
    }
    return out;
  }
}
