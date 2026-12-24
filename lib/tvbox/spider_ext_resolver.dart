import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/tvbox/tvbox_http_runtime.dart';
import 'package:m3_catvod/tvbox/tvbox_persistent_cache.dart';

/// Resolved ext kept together with the URL context it was authored against.
class ResolvedSpiderExt {
  const ResolvedSpiderExt({
    required this.value,
    required this.text,
    this.map = const <String, dynamic>{},
    this.sourceUrl = '',
    this.dependencies = const <String>[],
    this.fetched = false,
  });

  final Object? value;
  final String text;
  final Map<String, dynamic> map;
  final String sourceUrl;
  final List<String> dependencies;
  final bool fetched;

  Map<String, dynamic> get asMap => map;
}

/// P10-E4: one resolver for every `ext` shape TVBox configs use in the wild.
///
/// The resolver never guesses a working directory: relative references are
/// resolved against the original config URL (or the site API as a fallback).
class SpiderExtResolver {
  SpiderExtResolver({
    TvBoxHttpClient? client,
    this.maxBytes = 2 * 1024 * 1024,
    this.persistentCache,
  }) : _client = client ?? TvBoxHttpClient();

  final TvBoxHttpClient _client;
  final int maxBytes;
  final TvBoxPersistentCache? persistentCache;
  static const Duration _cacheTtl = Duration(minutes: 5);
  final Map<String, _ExtCacheEntry> _httpCache = <String, _ExtCacheEntry>{};
  final Map<String, Future<String>> _inflight = <String, Future<String>>{};

  /// Drop resolved HTTP ext documents (tests and explicit config reload).
  void clearCache() {
    _httpCache.clear();
  }

  /// P10-F F5: also remove disk-backed ext entries.
  Future<void> clearPersistentCache() async {
    _httpCache.clear();
    await persistentCache?.clearNamespace(TvBoxCacheNamespaces.ext);
  }

  Future<ResolvedSpiderExt> resolve(TvBoxSite site, {String? configUrl}) async {
    final String base = _baseUrl(configUrl, site.api);
    final String raw = site.ext?.trim() ?? '';
    if (raw.isEmpty) {
      return ResolvedSpiderExt(value: null, text: '', sourceUrl: base);
    }
    return _resolveText(raw, base, depth: 0, dependencies: <String>[]);
  }

  Future<ResolvedSpiderExt> _resolveText(
    String raw,
    String base, {
    required int depth,
    required List<String> dependencies,
  }) async {
    if (depth > 2) {
      throw const FormatException('ext 嵌套层级过深');
    }
    final String text = raw.trim();

    // data:application/json;base64,...
    if (text.startsWith('data:')) {
      final int comma = text.indexOf(',');
      if (comma > 0) {
        final String header = text.substring(0, comma).toLowerCase();
        final String body = text.substring(comma + 1);
        if (header.contains('base64')) {
          return _fromDecoded(
            utf8.decode(base64Decode(body), allowMalformed: true),
            base,
            depth: depth,
            dependencies: dependencies,
          );
        }
        return _fromDecoded(
          Uri.decodeComponent(body),
          base,
          depth: depth,
          dependencies: dependencies,
        );
      }
    }

    // base64://...
    if (text.startsWith('base64://')) {
      return _fromDecoded(
        utf8.decode(base64Decode(text.substring(9)), allowMalformed: true),
        base,
        depth: depth,
        dependencies: dependencies,
      );
    }

    // JSON inline (object or array). Parse before URL/base64 heuristics.
    if ((text.startsWith('{') && text.endsWith('}')) ||
        (text.startsWith('[') && text.endsWith(']'))) {
      final Object? decoded = jsonDecode(text);
      return _resolved(decoded, base, dependencies, fetched: false);
    }

    final Uri? uri = Uri.tryParse(text);
    final bool explicitUrl =
        uri != null &&
        (uri.scheme == 'http' ||
            uri.scheme == 'https' ||
            uri.scheme == 'file' ||
            text.startsWith('./') ||
            text.startsWith('../') ||
            text.startsWith('/'));
    final bool looksLikeJsonPath =
        text.endsWith('.json') || text.endsWith('.txt') || text.endsWith('.js');
    if (explicitUrl || looksLikeJsonPath) {
      final String resolved = resolveUrl(base, text);
      final Uri? target = Uri.tryParse(resolved);
      if (target == null) {
        throw const FormatException('ext 地址无效');
      }
      String body;
      if (target.scheme == 'file') {
        final File file = File.fromUri(target);
        final Uint8List bytes = await file.readAsBytes();
        if (bytes.length > maxBytes) {
          throw const FormatException('ext 文件超过大小限制');
        }
        body = utf8.decode(bytes, allowMalformed: true);
      } else if (target.scheme == 'http' || target.scheme == 'https') {
        body = await _fetchHttpBody(target, resolved);
      } else {
        throw const FormatException('ext 仅支持 http/https/file 或内联 JSON');
      }
      dependencies.add(resolved);
      return _fromDecoded(
        body,
        resolved,
        depth: depth + 1,
        dependencies: dependencies,
      );
    }

    // A short bare base64 JSON document. Require decoded JSON to be an object
    // or array to avoid treating ordinary site ids as base64 by accident.
    if (text.length >= 8 && RegExp(r'^[A-Za-z0-9+/=_-]+$').hasMatch(text)) {
      try {
        final String decoded = utf8.decode(
          base64Url.decode(base64Url.normalize(text)),
          allowMalformed: true,
        );
        final Object? value = jsonDecode(decoded);
        if (value is Map || value is List) {
          return _resolved(value, base, dependencies, fetched: false);
        }
      } on Object {
        // Not base64 JSON — fall through to plain string ext.
      }
    }

    return ResolvedSpiderExt(
      value: text,
      text: text,
      sourceUrl: base,
      dependencies: List<String>.unmodifiable(dependencies),
    );
  }

  Future<String> _fetchHttpBody(Uri target, String resolved) {
    final _ExtCacheEntry? cached = _httpCache[resolved];
    if (cached != null &&
        DateTime.now().difference(cached.savedAt) < _cacheTtl) {
      return Future<String>.value(cached.body);
    }
    final Future<String>? pending = _inflight[resolved];
    if (pending != null) return pending;
    final Future<String> fetch = _fetchHttpBodyUncached(target, resolved);
    _inflight[resolved] = fetch;
    return fetch.whenComplete(() {
      _inflight.remove(resolved);
    });
  }

  Future<String> _fetchHttpBodyUncached(Uri target, String resolved) async {
    final TvBoxPersistentCache? cache = persistentCache;
    if (cache != null) {
      final TvBoxCacheRead? cached = await cache.read(
        TvBoxCacheNamespaces.ext,
        resolved,
      );
      if (cached != null && cached.fresh) {
        _remember(resolved, cached.entry.value);
        return cached.entry.value;
      }
    }
    try {
      final HttpResponseData response = await _client.get(
        target,
        siteKey: 'ext:${target.host}',
        headers: const <String, String>{
          'Accept': 'application/json, text/plain, */*',
        },
        timeout: const Duration(seconds: 30),
        maxBytes: maxBytes,
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('ext HTTP ${response.statusCode}', uri: target);
      }
      final String body = decodeExtBytes(response.bytes);
      _remember(resolved, body);
      if (cache != null) {
        try {
          await cache.write(
            TvBoxCacheNamespaces.ext,
            resolved,
            body,
            ttl: _cacheTtl,
          );
        } on Object {
          // A cache write failure must not discard a valid network response.
        }
      }
      return body;
    } on Object {
      if (cache != null) {
        final TvBoxCacheRead? stale = await cache.read(
          TvBoxCacheNamespaces.ext,
          resolved,
          allowExpired: true,
        );
        if (stale != null) {
          _remember(resolved, stale.entry.value);
          return stale.entry.value;
        }
      }
      rethrow;
    }
  }

  void _remember(String resolved, String body) {
    _httpCache[resolved] = _ExtCacheEntry(body, DateTime.now());
    if (_httpCache.length > 256) {
      _httpCache.remove(_httpCache.keys.first);
    }
  }

  Future<ResolvedSpiderExt> _fromDecoded(
    String body,
    String source, {
    required int depth,
    required List<String> dependencies,
  }) {
    final String trimmed = body.trim();
    if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
      final Object? value = jsonDecode(trimmed);
      return Future<ResolvedSpiderExt>.value(
        _resolved(value, source, dependencies, fetched: true),
      );
    }
    // An ext endpoint can itself point to another ext document.
    if (trimmed.startsWith('http') ||
        trimmed.startsWith('./') ||
        trimmed.startsWith('../') ||
        trimmed.startsWith('/')) {
      return _resolveText(
        trimmed,
        source,
        depth: depth,
        dependencies: dependencies,
      );
    }
    return Future<ResolvedSpiderExt>.value(
      ResolvedSpiderExt(
        value: trimmed,
        text: trimmed,
        sourceUrl: source,
        dependencies: List<String>.unmodifiable(dependencies),
        fetched: true,
      ),
    );
  }

  ResolvedSpiderExt _resolved(
    Object? value,
    String source,
    List<String> dependencies, {
    required bool fetched,
  }) {
    final Map<String, dynamic> map = value is Map
        ? value.cast<String, dynamic>()
        : <String, dynamic>{};
    return ResolvedSpiderExt(
      value: value,
      text: value is String ? value : jsonEncode(value),
      map: map,
      sourceUrl: source,
      dependencies: List<String>.unmodifiable(dependencies),
      fetched: fetched,
    );
  }

  String _baseUrl(String? configUrl, String? siteApi) {
    if (configUrl != null && configUrl.trim().isNotEmpty) {
      return configUrl.trim();
    }
    if (siteApi != null && siteApi.trim().isNotEmpty) {
      return siteApi.trim();
    }
    return '';
  }

  /// Resolve [ref] against [base]; absolute http(s)/file URLs are returned as-is.
  static String resolveUrl(String base, String ref) {
    final String value = ref.trim();
    final Uri? refUri = Uri.tryParse(value);
    if (refUri != null && refUri.hasScheme) {
      return refUri.toString();
    }
    if (base.trim().isEmpty) {
      return value;
    }
    final Uri? baseUri = Uri.tryParse(base.trim());
    if (baseUri == null || !baseUri.hasScheme) {
      return value;
    }
    // RFC 3986 resolution uses the base document's directory for relative refs.
    return baseUri.resolve(value).toString();
  }

  static String decodeExtBytes(List<int> bytes) {
    if (bytes.isEmpty) return '';
    try {
      final String decoded = utf8.decode(bytes);
      return decoded.startsWith('\uFEFF') ? decoded.substring(1) : decoded;
    } on FormatException {
      return latin1.decode(bytes, allowInvalid: true);
    }
  }
}

class _ExtCacheEntry {
  const _ExtCacheEntry(this.body, this.savedAt);

  final String body;
  final DateTime savedAt;
}
