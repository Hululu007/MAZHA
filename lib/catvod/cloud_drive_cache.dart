// P10-F F5：网盘账号隔离的持久化缓存装饰器。
//
// 只缓存文件列表和短时播放地址，缓存键/作用域不包含 Token、Cookie、
// 分享密码或签名 URL 的明文；分享令牌（如夸克 stoken）只保留在内存模型。
import 'dart:convert';

import 'package:m3_catvod/catvod/cloud_drive_provider.dart';
import 'package:m3_catvod/tvbox/tvbox_persistent_cache.dart';

class CachedCloudDriveProvider implements CloudDriveProvider {
  CachedCloudDriveProvider(
    this.delegate,
    this.cache, {
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final CloudDriveProvider delegate;
  final TvBoxPersistentCache cache;
  final DateTime Function() _clock;

  @override
  String get providerId => delegate.providerId;

  Future<String?> _scopeOrNull() async {
    try {
      final CloudDriveSession? session = await delegate.currentSession();
      final String account = (session?.accountId ?? '').trim();
      if (account.isEmpty) return null;
      return '$providerId:$account';
    } on Object {
      return null;
    }
  }

  String _shareFingerprint(CloudDriveShare share) =>
      TvBoxPersistentCache.sha256Hex(
        '${share.providerId}|${share.shareId}|${share.url}|${share.passcode}',
      );

  String _listKey(
    CloudDriveShare share,
    String parentId,
    int page,
    int pageSize,
    String sort,
  ) {
    final String query = TvBoxPersistentCache.sha256Hex(
      '$parentId|$page|$pageSize|$sort',
    );
    return 'list:${_shareFingerprint(share)}:$query';
  }

  String _downloadKey(String fingerprint, String fileId) =>
      'download:$fingerprint:${TvBoxPersistentCache.sha256Hex(fileId)}';

  Future<void> _write(
    String namespace,
    String key,
    String scope,
    Object value, {
    Duration? ttl,
  }) async {
    try {
      await cache.write(
        namespace,
        key,
        jsonEncode(value),
        scope: scope,
        ttl: ttl,
      );
    } on Object {
      // A cache write must never turn a successful provider operation into a
      // failure (for example when storage is full or unavailable).
    }
  }

  static List<CloudDriveFile>? _decodeFiles(String value) {
    try {
      final Object? decoded = jsonDecode(value);
      if (decoded is! List) return null;
      final List<CloudDriveFile> out = <CloudDriveFile>[];
      for (final Object? item in decoded) {
        if (item is! Map) continue;
        final Map<String, dynamic> m = item.cast<String, dynamic>();
        final String id = '${m['id'] ?? ''}';
        final String name = '${m['name'] ?? ''}';
        if (id.isEmpty || name.isEmpty) continue;
        out.add(
          CloudDriveFile(
            providerId: '${m['providerId'] ?? ''}',
            id: id,
            name: name,
            isDir: m['isDir'] == true,
            size: (m['size'] as num?)?.toInt() ?? 0,
            parentId: '${m['parentId'] ?? ''}',
          ),
        );
      }
      return out;
    } on Object {
      return null;
    }
  }

  static List<Map<String, Object?>> _encodeFiles(List<CloudDriveFile> files) =>
      files
          .map(
            (CloudDriveFile file) => <String, Object?>{
              'providerId': file.providerId,
              'id': file.id,
              'name': file.name,
              'isDir': file.isDir,
              'size': file.size,
              'parentId': file.parentId,
            },
          )
          .toList(growable: false);

  static CloudDriveDownload? _decodeDownload(String value) {
    try {
      final Object? decoded = jsonDecode(value);
      if (decoded is! Map) return null;
      final Map<String, dynamic> m = decoded.cast<String, dynamic>();
      final String url = '${m['url'] ?? ''}';
      final String fileId = '${m['fileId'] ?? ''}';
      if (url.isEmpty || fileId.isEmpty) return null;
      final Map<String, String> headers = <String, String>{};
      bool strippedCredential = false;
      final Object? rawHeaders = m['headers'];
      if (rawHeaders is Map) {
        for (final MapEntry<dynamic, dynamic> item in rawHeaders.entries) {
          final String key = '${item.key}';
          if (_isSensitiveHeader(key)) {
            strippedCredential = true;
            continue;
          }
          headers[key] = '${item.value}';
        }
      }
      final Map<String, Object?> extra = <String, Object?>{};
      final Object? rawExtra = m['extra'];
      if (rawExtra is Map) {
        for (final MapEntry<dynamic, dynamic> item in rawExtra.entries) {
          extra['${item.key}'] = item.value;
        }
      }
      final DateTime? fetchedAt = DateTime.tryParse('${m['fetchedAt'] ?? ''}');
      final DateTime? expiresAt = DateTime.tryParse('${m['expiresAt'] ?? ''}');
      if (fetchedAt == null) return null;
      return CloudDriveDownload(
        providerId: '${m['providerId'] ?? ''}',
        fileId: fileId,
        savedFileId: '${m['savedFileId'] ?? ''}',
        url: url,
        headers: headers,
        fetchedAt: fetchedAt,
        // Legacy cache files may contain auth headers. Force a fresh provider
        // resolve instead of playing with a stripped credential.
        expiresAt: strippedCredential ? fetchedAt : expiresAt,
        extra: extra,
      );
    } on Object {
      return null;
    }
  }

  static bool _isSensitiveHeader(String key) {
    final String lower = key.toLowerCase();
    return lower == 'cookie' ||
        lower == 'authorization' ||
        lower == 'proxy-authorization' ||
        lower == 'set-cookie';
  }

  static bool _hasSensitiveHeaders(Map<String, String> headers) =>
      headers.keys.any(_isSensitiveHeader);

  /// Returns null when the download carries credentials in headers: those
  /// values belong in the session store, never in the playback URL cache.
  static Map<String, Object?>? _encodeDownload(CloudDriveDownload download) {
    if (_hasSensitiveHeaders(download.headers)) return null;
    return <String, Object?>{
      'providerId': download.providerId,
      'fileId': download.fileId,
      'savedFileId': download.savedFileId,
      'url': download.url,
      'headers': download.headers,
      'fetchedAt': download.fetchedAt.toIso8601String(),
      'expiresAt': download.expiresAt?.toIso8601String(),
      'extra': download.extra,
    };
  }

  @override
  Future<CloudDriveAccount> authenticate({Map<String, String>? options}) =>
      delegate.authenticate(options: options);

  @override
  Future<CloudDriveSession?> currentSession() => delegate.currentSession();

  @override
  Future<CloudDriveSession> refreshToken() => delegate.refreshToken();

  @override
  Future<void> validateSession() => delegate.validateSession();

  @override
  Future<void> logout() async {
    final String? scope = await _scopeOrNull();
    await delegate.logout();
    await _clearScope(scope);
  }

  @override
  Future<void> revokeSession() async {
    final String? scope = await _scopeOrNull();
    await delegate.revokeSession();
    await _clearScope(scope);
  }

  Future<void> _clearScope(String? scope) async {
    if (scope == null) return;
    try {
      await cache.clearScope(
        scope,
        namespaces: <String>{
          TvBoxCacheNamespaces.cloudMetadata,
          TvBoxCacheNamespaces.shareList,
          TvBoxCacheNamespaces.playbackUrl,
        },
      );
    } on Object {
      // Best effort: the credential itself is already cleared by the provider.
    }
  }

  @override
  Future<CloudDriveShare> resolveShare(String link, {String passcode = ''}) =>
      delegate.resolveShare(link, passcode: passcode);

  @override
  Future<List<CloudDriveFile>> listFiles(
    CloudDriveShare share, {
    String parentId = 'root',
    int page = 1,
    int pageSize = 50,
    String sort = '',
  }) async {
    final String? scope = await _scopeOrNull();
    if (scope == null) {
      return delegate.listFiles(
        share,
        parentId: parentId,
        page: page,
        pageSize: pageSize,
        sort: sort,
      );
    }
    final String key = _listKey(share, parentId, page, pageSize, sort);
    TvBoxCacheRead? cached;
    try {
      final TvBoxCacheRead? read = await cache.read(
        TvBoxCacheNamespaces.shareList,
        key,
        scope: scope,
      );
      cached = read;
      if (read != null && read.fresh) {
        final List<CloudDriveFile>? files = _decodeFiles(read.entry.value);
        if (files != null) return files;
      }
    } on Object {
      cached = null;
    }
    try {
      final List<CloudDriveFile> files = await delegate.listFiles(
        share,
        parentId: parentId,
        page: page,
        pageSize: pageSize,
        sort: sort,
      );
      await _write(
        TvBoxCacheNamespaces.shareList,
        key,
        scope,
        _encodeFiles(files),
      );
      return files;
    } on Object {
      final TvBoxCacheRead? stale = cached;
      if (stale != null) {
        final List<CloudDriveFile>? files = _decodeFiles(stale.entry.value);
        if (files != null) return files;
      }
      rethrow;
    }
  }

  @override
  Future<CloudDriveFile?> selectFile(String fileId) =>
      delegate.selectFile(fileId);

  @override
  Future<CloudDriveDownload> resolveDownload(
    CloudDriveShare share,
    CloudDriveFile file, {
    bool persistToDrive = false,
  }) async {
    if (file.isDir) {
      return delegate.resolveDownload(
        share,
        file,
        persistToDrive: persistToDrive,
      );
    }
    final String? scope = await _scopeOrNull();
    if (scope == null) {
      return delegate.resolveDownload(
        share,
        file,
        persistToDrive: persistToDrive,
      );
    }
    final String fingerprint = _shareFingerprint(share);
    final String key = _downloadKey(fingerprint, file.id);
    CloudDriveDownload? cached;
    try {
      final TvBoxCacheRead? read = await cache.read(
        TvBoxCacheNamespaces.playbackUrl,
        key,
        scope: scope,
      );
      if (read != null) cached = _decodeDownload(read.entry.value);
    } on Object {
      cached = null;
    }
    if (cached != null && !cached.needsRefresh(_clock())) return cached;
    if (cached != null && cached.savedFileId.isNotEmpty) {
      try {
        final CloudDriveDownload refreshed = await delegate.refreshDownloadUrl(
          cached,
        );
        final Map<String, Object?>? encoded = _encodeDownload(refreshed);
        if (encoded != null) {
          await _write(TvBoxCacheNamespaces.playbackUrl, key, scope, encoded);
        }
        return refreshed;
      } on Object {
        // Refresh is best effort; fall through to a fresh provider resolve.
      }
    }
    final CloudDriveDownload download = await delegate.resolveDownload(
      share,
      file,
      persistToDrive: persistToDrive,
    );
    final Map<String, Object?>? encoded = _encodeDownload(download);
    if (encoded != null) {
      await _write(
        TvBoxCacheNamespaces.playbackUrl,
        key,
        scope,
        encoded,
        ttl: const Duration(minutes: 5),
      );
    }
    return download;
  }

  @override
  Future<CloudDriveDownload> refreshDownloadUrl(CloudDriveDownload previous) =>
      delegate.refreshDownloadUrl(previous);

  @override
  Future<Map<String, String>> getPlaybackHeaders(String url) =>
      delegate.getPlaybackHeaders(url);
}
