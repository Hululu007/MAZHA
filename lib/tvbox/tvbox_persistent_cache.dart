import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

/// P10-F F5: shared persistent cache namespaces. Each namespace has its own
/// default TTL; account-bound namespaces require an explicit non-default scope
/// so one signed-in drive account can never read another account's metadata.
class TvBoxCacheNamespaces {
  const TvBoxCacheNamespaces._();

  static const String config = 'config';
  static const String ext = 'ext';
  static const String epg = 'epg';
  static const String lives = 'lives';
  static const String jarMetadata = 'jar-meta';
  static const String js = 'js';
  static const String cloudMetadata = 'cloud-meta';
  static const String shareList = 'share-list';
  static const String playbackUrl = 'playback-url';

  static const List<String> all = <String>[
    config,
    ext,
    epg,
    lives,
    jarMetadata,
    js,
    cloudMetadata,
    shareList,
    playbackUrl,
  ];

  static Duration ttlFor(String namespace) {
    switch (namespace) {
      case config:
        return const Duration(minutes: 30);
      case ext:
        return const Duration(minutes: 5);
      case epg:
        return const Duration(hours: 6);
      case lives:
        return const Duration(minutes: 10);
      case jarMetadata:
        return const Duration(hours: 24);
      case js:
        return const Duration(minutes: 30);
      case cloudMetadata:
        return const Duration(minutes: 5);
      case shareList:
        return const Duration(minutes: 2);
      case playbackUrl:
        return const Duration(minutes: 10);
      default:
        return const Duration(minutes: 5);
    }
  }

  static bool requiresAccountScope(String namespace) =>
      namespace == cloudMetadata ||
      namespace == shareList ||
      namespace == playbackUrl;
}

class TvBoxCacheEntry {
  const TvBoxCacheEntry({
    required this.namespace,
    required this.key,
    required this.scope,
    required this.value,
    required this.sha256,
    required this.createdAt,
    required this.expiresAt,
    this.etag,
    this.lastModified,
  });

  final String namespace;
  final String key;
  final String scope;
  final String value;
  final String sha256;
  final DateTime createdAt;
  final DateTime expiresAt;
  final String? etag;
  final String? lastModified;

  bool isFresh(DateTime now) => now.isBefore(expiresAt);

  int get bytes => utf8.encode(value).length;

  Map<String, Object?> toJson() => <String, Object?>{
    'schema': 1,
    'namespace': namespace,
    'key': key,
    'scope': scope,
    'value': value,
    'sha256': sha256,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'expiresAt': expiresAt.toUtc().toIso8601String(),
    if (etag != null) 'etag': etag,
    if (lastModified != null) 'lastModified': lastModified,
  };

  static TvBoxCacheEntry? fromJson(Map<String, dynamic> json) {
    try {
      final String namespace = (json['namespace'] ?? '').toString();
      final String key = (json['key'] ?? '').toString();
      final String scope = (json['scope'] ?? '').toString();
      final String value = (json['value'] ?? '').toString();
      final String digest = (json['sha256'] ?? '').toString();
      final DateTime? created = DateTime.tryParse(
        (json['createdAt'] ?? '').toString(),
      );
      final DateTime? expires = DateTime.tryParse(
        (json['expiresAt'] ?? '').toString(),
      );
      if (namespace.isEmpty ||
          key.isEmpty ||
          digest.isEmpty ||
          created == null ||
          expires == null) {
        return null;
      }
      if (TvBoxPersistentCache.sha256Hex(value) != digest) return null;
      return TvBoxCacheEntry(
        namespace: namespace,
        key: key,
        scope: scope,
        value: value,
        sha256: digest,
        createdAt: created.toUtc(),
        expiresAt: expires.toUtc(),
        etag: json['etag']?.toString(),
        lastModified: json['lastModified']?.toString(),
      );
    } on Object {
      return null;
    }
  }
}

class TvBoxCacheRead {
  const TvBoxCacheRead({
    required this.entry,
    required this.fresh,
    this.staleFallback = false,
    this.lastError,
    this.cachedAt,
  });

  final TvBoxCacheEntry entry;
  final bool fresh;
  final bool staleFallback;
  final String? lastError;

  /// Present when the entry was validated against a conditional request.
  final DateTime? cachedAt;

  Duration get age => DateTime.now().toUtc().difference(entry.createdAt);
}

class TvBoxCacheFetchResult {
  const TvBoxCacheFetchResult({
    this.body,
    this.etag,
    this.lastModified,
    this.sourceVersion,
  });

  /// `null` means the upstream answered 304 Not Modified.
  final String? body;
  final String? etag;
  final String? lastModified;

  /// Upstream document version used to reject an older concurrent write.
  final DateTime? sourceVersion;
}

class TvBoxCacheException implements Exception {
  const TvBoxCacheException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'TvBoxCacheException($code): $message';
}

class TvBoxCacheDiagnostics {
  const TvBoxCacheDiagnostics({
    required this.hits,
    required this.misses,
    required this.writes,
    required this.staleFallbacks,
    required this.failures,
    required this.evictions,
    required this.hitsByNamespace,
    required this.lastErrors,
    required this.retryAt,
  });

  final int hits;
  final int misses;
  final int writes;
  final int staleFallbacks;
  final int failures;
  final int evictions;
  final Map<String, int> hitsByNamespace;
  final Map<String, String> lastErrors;
  final Map<String, DateTime> retryAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'hits': hits,
    'misses': misses,
    'writes': writes,
    'staleFallbacks': staleFallbacks,
    'failures': failures,
    'evictions': evictions,
    'hitsByNamespace': hitsByNamespace,
    'lastErrors': lastErrors,
  };
}

typedef TvBoxCacheFetcher = Future<TvBoxCacheFetchResult> Function(
  TvBoxCacheEntry? cached,
);

/// P10-F F5: one disk-backed cache service with:
/// - SHA-256 content verification and namespaced keys;
/// - fresh/stale reads and stale-on-error fallback;
/// - per-key in-flight de-duplication and exponential failure backoff;
/// - atomic temp-file writes and a bounded LRU/expiry eviction policy;
/// - account scoping for cloud metadata, share listings and signed URLs.
///
/// When path_provider is unavailable (widget/headless tests), it degrades to an
/// in-memory map with the same semantics so callers keep a single code path.
class TvBoxPersistentCache {
  TvBoxPersistentCache({
    Directory? root,
    this.maxBytes = 48 * 1024 * 1024,
    this.maxEntryBytes = 16 * 1024 * 1024,
    this.maxEntries = 600,
    this.maxStaleAge = const Duration(days: 30),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now {
    _root = root;
  }

  Directory? _root;
  bool _rootResolved = false;
  final DateTime Function() _clock;
  final int maxBytes;
  final int maxEntryBytes;
  final int maxEntries;
  final Duration maxStaleAge;
  final Map<String, String> _memory = <String, String>{};
  final Map<String, Future<void>> _locks = <String, Future<void>>{};
  final Map<String, Future<TvBoxCacheRead?>> _inflight =
      <String, Future<TvBoxCacheRead?>>{};
  final Map<String, int> _failures = <String, int>{};
  final Map<String, DateTime> _retryAt = <String, DateTime>{};
  final Map<String, DateTime> _lastFailureAt = <String, DateTime>{};
  final Map<String, int> _hitsByNamespace = <String, int>{};
  final Map<String, String> _lastErrors = <String, String>{};

  int _hits = 0;
  int _misses = 0;
  int _writes = 0;
  int _staleFallbacks = 0;
  int _failuresCount = 0;
  int _evictions = 0;

  static String sha256Hex(String value) =>
      sha256.convert(utf8.encode(value)).toString();

  static String entryId(String namespace, String key, String scope) =>
      sha256Hex('$namespace|$scope|$key');

  static void _validate(String namespace, String key, String scope) {
    if (namespace.trim().isEmpty || key.trim().isEmpty) {
      throw const TvBoxCacheException('invalid_key', '缓存 namespace 与 key 必须非空');
    }
    if (TvBoxCacheNamespaces.requiresAccountScope(namespace) &&
        (scope.trim().isEmpty || scope.trim() == 'default')) {
      throw ArgumentError('缓存 $namespace 必须使用账号隔离的 scope');
    }
  }

  /// Resolve the cache directory once. [root] passed by tests takes priority.
  Future<Directory?> _directory() async {
    if (_rootResolved) return _root;
    _rootResolved = true;
    try {
      if (_root == null) {
        final Directory support = await getApplicationSupportDirectory();
        _root = Directory(
          '${support.path}${Platform.pathSeparator}tvbox_cache_v1',
        );
      }
      if (!await _root!.exists()) {
        await _root!.create(recursive: true);
      }
    } on Object {
      _root = null;
    }
    return _root;
  }

  Future<String?> _rawRead(String id) async {
    final Directory? dir = await _directory();
    if (dir == null) return _memory[id];
    final File file = File('${dir.path}${Platform.pathSeparator}$id.json');
    try {
      if (!await file.exists()) return null;
      return await file.readAsString();
    } on Object {
      return null;
    }
  }

  Future<void> _rawDelete(String id) async {
    _memory.remove(id);
    final Directory? dir = await _directory();
    if (dir == null) return;
    final File file = File('${dir.path}${Platform.pathSeparator}$id.json');
    try {
      if (await file.exists()) await file.delete();
    } on Object {
      // A failed unlink is repaired by the next write/prune.
    }
  }

  Future<void> _atomicWrite(String id, String raw) async {
    final Directory? dir = await _directory();
    if (dir == null) {
      _memory[id] = raw;
      return;
    }
    final File target = File('${dir.path}${Platform.pathSeparator}$id.json');
    final String tempName = '$id.tmp-$pid-${_clock().microsecondsSinceEpoch}';
    final File tmpFile = File('${dir.path}${Platform.pathSeparator}$tempName');
    try {
      await tmpFile.writeAsString(raw, flush: true);
      try {
        await tmpFile.rename(target.path);
      } on FileSystemException {
        // Windows cannot replace an existing file atomically via rename.
        if (await target.exists()) await target.delete();
        await tmpFile.rename(target.path);
      }
    } on Object {
      if (await tmpFile.exists()) {
        try {
          await tmpFile.delete();
        } on Object {
          // best-effort temp cleanup
        }
      }
      rethrow;
    }
  }

  Future<T> _synchronized<T>(String id, Future<T> Function() task) async {
    final Future<void> previous = _locks[id] ?? Future<void>.value();
    final Completer<void> gate = Completer<void>();
    _locks[id] = gate.future;
    try {
      await previous;
      return await task();
    } finally {
      gate.complete();
      if (identical(_locks[id], gate.future)) {
        // ignore: unawaited_futures
        _locks.remove(id);
      }
    }
  }

  Future<TvBoxCacheEntry?> _readEntry(String id) async {
    final String? raw = await _rawRead(id);
    if (raw == null) return null;
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final Map<String, dynamic> map = decoded.cast<String, dynamic>();
      return TvBoxCacheEntry.fromJson(map);
    } on Object {
      return null;
    }
  }

  /// Returns a fresh or stale entry. An expired entry is still returned when
  /// [allowExpired] is true, with `fresh=false`, so callers can serve it as a
  /// last-known-good fallback or inspect its age in diagnostics.
  Future<TvBoxCacheRead?> read(
    String namespace,
    String key, {
    String scope = 'default',
    bool allowExpired = true,
  }) async {
    _validate(namespace, key, scope);
    final String id = entryId(namespace, key, scope);
    final TvBoxCacheEntry? entry = await _readEntry(id);
    if (entry == null) return null;
    final bool fresh = entry.isFresh(_clock());
    if (!fresh && !allowExpired) {
      _misses++;
      return null;
    }
    return TvBoxCacheRead(
      entry: entry,
      fresh: fresh,
      cachedAt: entry.createdAt,
    );
  }

  Future<TvBoxCacheRead> write(
    String namespace,
    String key,
    String value, {
    String scope = 'default',
    Duration? ttl,
    String? etag,
    String? lastModified,
    DateTime? sourceVersion,
    bool force = false,
  }) async {
    _validate(namespace, key, scope);
    final String id = entryId(namespace, key, scope);
    final int byteCount = utf8.encode(value).length;
    if (byteCount > maxEntryBytes) {
      throw TvBoxCacheException(
        'too_large',
        '缓存条目 ${byteCount}B 超过上限 ${maxEntryBytes}B',
      );
    }
    return _synchronized<TvBoxCacheRead>(id, () async {
      final TvBoxCacheEntry? existing = await _readEntry(id);
      final DateTime now = _clock().toUtc();
      if (!force && existing != null) {
        final DateTime incoming = sourceVersion?.toUtc() ?? now;
        final bool staleWriter = incoming.isBefore(existing.createdAt);
        final bool sameSecondOlder =
            incoming.isAtSameMomentAs(existing.createdAt) &&
            existing.sha256 != sha256Hex(value);
        if (staleWriter || sameSecondOlder) {
          _misses++;
          return TvBoxCacheRead(
            entry: existing,
            fresh: existing.isFresh(now),
            cachedAt: existing.createdAt,
          );
        }
      }
      final DateTime expires = now.add(
        ttl ?? TvBoxCacheNamespaces.ttlFor(namespace),
      );
      final TvBoxCacheEntry entry = TvBoxCacheEntry(
        namespace: namespace,
        key: key,
        scope: scope,
        value: value,
        sha256: sha256Hex(value),
        createdAt: now,
        expiresAt: expires,
        etag: etag,
        lastModified: lastModified,
      );
      await _atomicWrite(id, jsonEncode(entry.toJson()));
      _writes++;
      _failures.remove(id);
      _retryAt.remove(id);
      await _evictIfNeeded();
      return TvBoxCacheRead(
        entry: entry,
        fresh: true,
        cachedAt: entry.createdAt,
      );
    });
  }

  /// Cache-through read used by network clients.
  ///
  /// - fresh entries return immediately unless [force] is set;
  /// - concurrent readers for the same key share one fetcher invocation;
  /// - 304 (`body == null`) refreshes the existing entry's TTL;
  /// - failures back off exponentially and serve a stale entry when allowed;
  /// - [fetch] never runs for a default scope on account-bound namespaces.
  Future<TvBoxCacheRead?> getOrFetch({
    required String namespace,
    required String key,
    String scope = 'default',
    required TvBoxCacheFetcher fetch,
    Duration? ttl,
    bool force = false,
    bool allowStale = true,
    Duration? maxStaleAge,
  }) async {
    _validate(namespace, key, scope);
    final String id = entryId(namespace, key, scope);
    final TvBoxCacheRead? existing = await read(
      namespace,
      key,
      scope: scope,
      allowExpired: true,
    );
    final DateTime now = _clock().toUtc();
    if (!force && existing != null && existing.fresh) {
      _hits++;
      _hitsByNamespace[namespace] = (_hitsByNamespace[namespace] ?? 0) + 1;
      return existing;
    }
    if (!force) {
      final DateTime? retry = _retryAt[id];
      if (retry != null &&
          now.isBefore(retry) &&
          allowStale &&
          existing != null) {
        _staleFallbacks++;
        return TvBoxCacheRead(
          entry: existing.entry,
          fresh: false,
          staleFallback: true,
          lastError: _lastErrors[id],
          cachedAt: existing.entry.createdAt,
        );
      }
    }
    final Future<TvBoxCacheRead?>? pending = _inflight[id];
    if (pending != null) return pending;

    final Future<TvBoxCacheRead?> run = _runFetch(
      id: id,
      namespace: namespace,
      key: key,
      scope: scope,
      existing: existing,
      fetch: fetch,
      ttl: ttl,
      force: force,
      allowStale: allowStale,
      maxStaleAge: maxStaleAge,
    );
    _inflight[id] = run;
    try {
      return await run;
    } finally {
      if (identical(_inflight[id], run)) {
        // ignore: unawaited_futures
        _inflight.remove(id);
      }
    }
  }

  Future<TvBoxCacheRead?> _runFetch({
    required String id,
    required String namespace,
    required String key,
    required String scope,
    required TvBoxCacheRead? existing,
    required TvBoxCacheFetcher fetch,
    Duration? ttl,
    required bool force,
    required bool allowStale,
    Duration? maxStaleAge,
  }) async {
    final DateTime started = _clock().toUtc();
    try {
      final TvBoxCacheFetchResult result = await fetch(
        force ? null : existing?.entry,
      );
      if (result.body == null) {
        if (existing == null) {
          throw const TvBoxCacheException(
            'not_modified_without_cache',
            '上游返回 304 但没有可用缓存',
          );
        }
        final TvBoxCacheEntry entry = TvBoxCacheEntry(
          namespace: namespace,
          key: key,
          scope: scope,
          value: existing.entry.value,
          sha256: existing.entry.sha256,
          createdAt: started,
          expiresAt: started.add(ttl ?? TvBoxCacheNamespaces.ttlFor(namespace)),
          etag: result.etag ?? existing.entry.etag,
          lastModified: result.lastModified ?? existing.entry.lastModified,
        );
        await _atomicWrite(id, jsonEncode(entry.toJson()));
        _writes++;
        _failures.remove(id);
        _retryAt.remove(id);
        _hits++;
        _hitsByNamespace[namespace] = (_hitsByNamespace[namespace] ?? 0) + 1;
        return TvBoxCacheRead(
          entry: entry,
          fresh: true,
          cachedAt: entry.createdAt,
        );
      }
      final TvBoxCacheRead written = await write(
        namespace,
        key,
        result.body!,
        scope: scope,
        ttl: ttl,
        etag: result.etag,
        lastModified: result.lastModified,
        sourceVersion: result.sourceVersion ?? started,
        force: force,
      );
      return written;
    } on Object catch (error) {
      _failuresCount++;
      _lastErrors[id] = error.toString();
      _lastFailureAt[id] = started;
      final int failures = (_failures[id] ?? 0) + 1;
      _failures[id] = failures;
      final int exp = failures > 6 ? 6 : failures - 1;
      _retryAt[id] = started.add(Duration(seconds: 30 * (1 << exp)));
      final TvBoxCacheRead? stale = await read(
        namespace,
        key,
        scope: scope,
        allowExpired: true,
      );
      final Duration staleAge = maxStaleAge ?? this.maxStaleAge;
      if (allowStale &&
          stale != null &&
          started.difference(stale.entry.createdAt) <= staleAge) {
        _staleFallbacks++;
        return TvBoxCacheRead(
          entry: stale.entry,
          fresh: false,
          staleFallback: true,
          lastError: error.toString(),
          cachedAt: stale.entry.createdAt,
        );
      }
      rethrow;
    }
  }

  Future<void> invalidate(
    String namespace,
    String key, {
    String scope = 'default',
  }) async {
    _validate(namespace, key, scope);
    final String id = entryId(namespace, key, scope);
    await _synchronized<void>(id, () async {
      await _rawDelete(id);
      _failures.remove(id);
      _retryAt.remove(id);
    });
  }

  Future<int> clearNamespace(String namespace) async {
    final List<TvBoxCacheEntry> entries = await _listEntries();
    int removed = 0;
    for (final TvBoxCacheEntry entry in entries) {
      if (entry.namespace != namespace) continue;
      await _rawDelete(entryId(entry.namespace, entry.key, entry.scope));
      removed++;
    }
    return removed;
  }

  /// Removes entries for one account scope, optionally only within the given
  /// namespaces. Used when a cloud-drive account logs out so cached metadata,
  /// file lists and short-lived playback URLs do not survive the session.
  Future<int> clearScope(String scope, {Set<String>? namespaces}) async {
    final List<TvBoxCacheEntry> entries = await _listEntries();
    int removed = 0;
    for (final TvBoxCacheEntry entry in entries) {
      if (entry.scope != scope) continue;
      if (namespaces != null && !namespaces.contains(entry.namespace)) continue;
      await _rawDelete(entryId(entry.namespace, entry.key, entry.scope));
      removed++;
    }
    return removed;
  }

  Future<void> clearAll() async {
    final List<TvBoxCacheEntry> entries = await _listEntries();
    for (final TvBoxCacheEntry entry in entries) {
      await _rawDelete(entryId(entry.namespace, entry.key, entry.scope));
    }
    _memory.clear();
    _failures.clear();
    _retryAt.clear();
  }

  Future<int> prune({bool force = false}) async {
    final DateTime now = _clock().toUtc();
    final List<TvBoxCacheEntry> entries = await _listEntries();
    int removed = 0;
    final List<TvBoxCacheEntry> live = <TvBoxCacheEntry>[];
    for (final TvBoxCacheEntry entry in entries) {
      final bool tooOld =
          now.isAfter(entry.expiresAt) &&
          now.difference(entry.expiresAt) > maxStaleAge;
      if (tooOld) {
        await _rawDelete(entryId(entry.namespace, entry.key, entry.scope));
        removed++;
      } else {
        live.add(entry);
      }
    }
    final int total = live.fold<int>(0, (int sum, e) => sum + e.bytes);
    if (!force && live.length <= maxEntries && total <= maxBytes) {
      if (removed > 0) _evictions += removed;
      return removed;
    }
    live.sort((TvBoxCacheEntry a, TvBoxCacheEntry b) {
      return a.createdAt.compareTo(b.createdAt);
    });
    int bytes = total;
    int count = live.length;
    for (final TvBoxCacheEntry entry in live) {
      if (count <= maxEntries && bytes <= maxBytes) break;
      await _rawDelete(entryId(entry.namespace, entry.key, entry.scope));
      bytes -= entry.bytes;
      count--;
      removed++;
    }
    _evictions += removed;
    return removed;
  }

  Future<void> _evictIfNeeded() async {
    final List<TvBoxCacheEntry> entries = await _listEntries();
    int bytes = entries.fold<int>(0, (int sum, e) => sum + e.bytes);
    int count = entries.length;
    if (count <= maxEntries && bytes <= maxBytes) return;
    entries.sort((TvBoxCacheEntry a, TvBoxCacheEntry b) {
      return a.createdAt.compareTo(b.createdAt);
    });
    for (final TvBoxCacheEntry entry in entries) {
      if (count <= maxEntries && bytes <= maxBytes) break;
      final String id = entryId(entry.namespace, entry.key, entry.scope);
      await _rawDelete(id);
      bytes -= entry.bytes;
      count--;
      _evictions++;
    }
  }

  Future<List<TvBoxCacheEntry>> _listEntries() async {
    final List<TvBoxCacheEntry> entries = <TvBoxCacheEntry>[];
    final Directory? dir = await _directory();
    if (dir == null) {
      for (final String raw in _memory.values) {
        try {
          final Object? decoded = jsonDecode(raw);
          if (decoded is Map) {
            final TvBoxCacheEntry? entry = TvBoxCacheEntry.fromJson(
              decoded.cast<String, dynamic>(),
            );
            if (entry != null) entries.add(entry);
          }
        } on Object {
          // ignore corrupt memory entry
        }
      }
      return entries;
    }
    try {
      await for (final FileSystemEntity item in dir.list()) {
        if (item is! File || !item.path.endsWith('.json')) continue;
        try {
          final String raw = await item.readAsString();
          final Object? decoded = jsonDecode(raw);
          if (decoded is! Map) continue;
          final TvBoxCacheEntry? entry = TvBoxCacheEntry.fromJson(
            decoded.cast<String, dynamic>(),
          );
          if (entry != null) entries.add(entry);
        } on Object {
          // corrupt or concurrently removed entry — skip it
        }
      }
    } on Object {
      // directory disappeared: treat as empty
    }
    return entries;
  }

  Future<List<TvBoxCacheEntry>> entries() => _listEntries();

  TvBoxCacheDiagnostics diagnostics() => TvBoxCacheDiagnostics(
    hits: _hits,
    misses: _misses,
    writes: _writes,
    staleFallbacks: _staleFallbacks,
    failures: _failuresCount,
    evictions: _evictions,
    hitsByNamespace: Map<String, int>.unmodifiable(_hitsByNamespace),
    lastErrors: Map<String, String>.unmodifiable(_lastErrors),
    retryAt: Map<String, DateTime>.unmodifiable(_retryAt),
  );

  void resetDiagnostics() {
    _hits = 0;
    _misses = 0;
    _writes = 0;
    _staleFallbacks = 0;
    _failuresCount = 0;
    _evictions = 0;
    _hitsByNamespace.clear();
    _lastErrors.clear();
  }
}
