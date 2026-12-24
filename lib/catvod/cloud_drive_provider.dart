// P10-F F3：统一网盘 Provider 契约与真实适配器。
//
// 设计原则：
//   · 令牌/Cookie 只在 Provider 内部流动，不写日志、不进异常消息、不进持久化明文；
//   · 需要转存才能取直链的网盘（夸克/阿里）必须由调用方显式确认 persistToDrive=true；
//   · 分享直链接口已下线时如实报错，不构造伪造地址；
//   · 账号、分享与文件缓存按 provider + share 隔离，不跨账号复用。
import 'package:m3_catvod/catvod/aliyun_auth.dart';
import 'package:m3_catvod/catvod/aliyun_pan.dart';
import 'package:m3_catvod/catvod/aliyun_token_store.dart';
import 'package:m3_catvod/catvod/baidu_pan.dart';
import 'package:m3_catvod/catvod/baidu_session.dart';
import 'package:m3_catvod/catvod/cloud_drive_cache.dart';
import 'package:m3_catvod/catvod/cloud_http.dart';
import 'package:m3_catvod/catvod/quark_pan.dart';
import 'package:m3_catvod/catvod/quark_tv_api.dart';
import 'package:m3_catvod/catvod/uc_pan.dart';
import 'package:m3_catvod/catvod/uc_session.dart';
import 'package:m3_catvod/tvbox/tvbox_persistent_cache.dart';

class CloudDriveException implements Exception {
  const CloudDriveException(
    this.providerId,
    this.code,
    this.message, {
    this.needsAuth = false,
    this.retryable = false,
  });

  final String providerId;
  final String code;
  final String message;
  final bool needsAuth;
  final bool retryable;

  @override
  String toString() => 'CloudDriveException($providerId/$code): $message';
}

class CloudDriveAccount {
  const CloudDriveAccount({
    required this.providerId,
    required this.accountId,
    this.displayName = '',
  });

  final String providerId;
  final String accountId;
  final String displayName;

  @override
  String toString() =>
      'CloudDriveAccount($providerId, id=${accountId.isEmpty ? '-' : accountId}, '
      'name=$displayName)';
}

class CloudDriveSession {
  const CloudDriveSession({
    required this.providerId,
    required this.accountId,
    this.accessToken = '',
    this.refreshToken = '',
    this.expiresAt,
  });

  final String providerId;
  final String accountId;
  final String accessToken;
  final String refreshToken;
  final DateTime? expiresAt;

  bool get hasAccessToken => accessToken.trim().isNotEmpty;
  bool get hasRefreshToken => refreshToken.trim().isNotEmpty;

  bool isExpired(DateTime now, {Duration skew = const Duration(seconds: 60)}) {
    final DateTime? at = expiresAt;
    if (at == null) return false;
    return !now.isBefore(at.subtract(skew));
  }

  /// Never expose token values through logs/diagnostics.
  @override
  String toString() =>
      'CloudDriveSession($providerId, account=$accountId, '
      'hasAccess=$hasAccessToken, hasRefresh=$hasRefreshToken, '
      'expiresAt=$expiresAt)';
}

class CloudDriveShare {
  const CloudDriveShare({
    required this.providerId,
    required this.shareId,
    required this.url,
    this.passcode = '',
    this.title = '',
    this.extra = const <String, Object?>{},
  });

  final String providerId;
  final String shareId;
  final String url;
  final String passcode;
  final String title;

  /// Provider-private state such as Quark's share token. Never log this map.
  final Map<String, Object?> extra;

  @override
  String toString() =>
      'CloudDriveShare($providerId, id=${shareId.isEmpty ? '-' : shareId}, '
      'hasPasscode=${passcode.isNotEmpty}, title=$title)';
}

class CloudDriveFile {
  const CloudDriveFile({
    required this.providerId,
    required this.id,
    required this.name,
    required this.isDir,
    this.size = 0,
    this.parentId = '',
  });

  final String providerId;
  final String id;
  final String name;
  final bool isDir;
  final int size;
  final String parentId;

  bool get isVideo {
    if (isDir) return false;
    final String lower = name.toLowerCase();
    const List<String> exts = <String>[
      '.mp4',
      '.mkv',
      '.mov',
      '.m4v',
      '.avi',
      '.ts',
      '.webm',
      '.flv',
      '.rmvb',
      '.m3u8',
    ];
    return exts.any(lower.endsWith);
  }

  @override
  String toString() =>
      'CloudDriveFile($providerId, id=$id, name=$name, dir=$isDir)';
}

class CloudDriveDownload {
  const CloudDriveDownload({
    required this.providerId,
    required this.fileId,
    required this.url,
    required this.headers,
    required this.fetchedAt,
    this.savedFileId = '',
    this.expiresAt,
    this.extra = const <String, Object?>{},
  });

  final String providerId;

  /// Original share file id.
  final String fileId;

  /// File id in the user's own drive (after an authorized copy), when needed.
  final String savedFileId;

  final String url;
  final Map<String, String> headers;
  final DateTime fetchedAt;
  final DateTime? expiresAt;

  /// Private state such as Aliyun drive_id. Never log this map.
  final Map<String, Object?> extra;

  bool needsRefresh(
    DateTime now, {
    Duration skew = const Duration(minutes: 2),
  }) {
    final DateTime? at = expiresAt;
    if (at == null) return false;
    return !now.isBefore(at.subtract(skew));
  }

  @override
  String toString() =>
      'CloudDriveDownload($providerId, file=$fileId, saved=$savedFileId, '
      'expiresAt=$expiresAt, urlLen=${url.length})';
}

class CloudDrivePlaybackSource {
  const CloudDrivePlaybackSource({
    required this.providerId,
    required this.fileId,
    required this.url,
    required this.headers,
    this.expiresAt,
  });

  final String providerId;
  final String fileId;
  final String url;
  final Map<String, String> headers;
  final DateTime? expiresAt;

  bool needsRefresh(
    DateTime now, {
    Duration skew = const Duration(minutes: 2),
  }) {
    final DateTime? at = expiresAt;
    if (at == null) return false;
    return !now.isBefore(at.subtract(skew));
  }

  @override
  String toString() =>
      'CloudDrivePlaybackSource($providerId, file=$fileId, urlLen=${url.length})';
}

/// Unified cloud-drive provider contract (P10-F F3).
abstract class CloudDriveProvider {
  String get providerId;

  /// Authorize from caller-supplied material (for example refresh_token).
  /// Interactive QR/OAuth flows stay in the existing login pages and call
  /// [currentSession] afterwards.
  Future<CloudDriveAccount> authenticate({Map<String, String>? options});

  Future<CloudDriveSession?> currentSession();

  Future<CloudDriveSession> refreshToken();

  Future<void> validateSession();

  Future<void> logout();

  Future<void> revokeSession();

  Future<CloudDriveShare> resolveShare(String link, {String passcode = ''});

  Future<List<CloudDriveFile>> listFiles(
    CloudDriveShare share, {
    String parentId = 'root',
    int page = 1,
    int pageSize = 50,
    String sort = '',
  });

  /// Resolve a file previously returned by [listFiles].
  Future<CloudDriveFile?> selectFile(String fileId);

  /// Resolve a playback URL. [persistToDrive] must be explicitly true because
  /// some providers only allow playback after copying the share to the user's
  /// own drive (a real state change on the account).
  Future<CloudDriveDownload> resolveDownload(
    CloudDriveShare share,
    CloudDriveFile file, {
    bool persistToDrive = false,
  });

  Future<CloudDriveDownload> refreshDownloadUrl(CloudDriveDownload previous);

  Future<Map<String, String>> getPlaybackHeaders(String url);
}

String _classify(CloudDriveProviderRef provider, Object error) {
  final String raw = error.toString().toLowerCase();
  if (raw.contains('unauthenticated') ||
      raw.contains('not logged') ||
      raw.contains('require login') ||
      raw.contains('accesstokeninvalid') ||
      raw.contains('refreshtoken')) {
    return 'auth_required';
  }
  if (raw.contains('timeout') || raw.contains('network')) return 'network';
  if (raw.contains('pwd') ||
      raw.contains('passcode') ||
      raw.contains('password')) {
    return 'passcode_required';
  }
  return 'upstream_error';
}

// A tiny helper type so _classify stays provider-agnostic without extra imports.
typedef CloudDriveProviderRef = String;

CloudDriveException _wrap(String providerId, Object error) {
  if (error is CloudDriveException) return error;
  final String code = _classify(providerId, error);
  final String message = error is AliyunPanException
      ? '${error.code}: ${error.message}'
      : error is AliyunAuthException
      ? '${error.code}: ${error.message}'
      : error is StateError
      ? error.message
      : '上游请求失败（${error.runtimeType}）';
  return CloudDriveException(
    providerId,
    code,
    message,
    needsAuth: code == 'auth_required',
    retryable: code == 'network',
  );
}

const String _quarkUa =
    'Mozilla/5.0 (Linux; Android 15; M3CatVod) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

/// Stable opaque cache scope for the current Quark cookie. The raw Cookie is
/// never written to the cache directory or shown in diagnostics.
String _quarkAccountId() {
  final String cookie = QuarkCredential.cookie.trim();
  if (cookie.isEmpty) return 'anonymous';
  return 'q_${TvBoxPersistentCache.sha256Hex(cookie).substring(0, 16)}';
}

/// Real Quark adapter built on the existing [QuarkPan] protocol client.
class QuarkCloudDriveProvider implements CloudDriveProvider {
  QuarkCloudDriveProvider({QuarkPan? pan}) : _injectedPan = pan;

  QuarkPan? _injectedPan;
  final Map<String, CloudDriveFile> _selected = <String, CloudDriveFile>{};

  @override
  String get providerId => 'quark';

  Future<QuarkPan> _client({bool requireLogin = false}) async {
    await QuarkCredential.load();
    if (requireLogin && !QuarkCredential.isLoggedIn) {
      throw const CloudDriveException(
        'quark',
        'auth_required',
        '请先在「网盘账号」完成夸克扫码登录',
        needsAuth: true,
      );
    }
    final QuarkPan pan = _injectedPan ??= QuarkPan();
    if (QuarkCredential.isLoggedIn) pan.adoptCookie(QuarkCredential.cookie);
    return pan;
  }

  @override
  Future<CloudDriveAccount> authenticate({Map<String, String>? options}) async {
    final String supplied = (options?['cookie'] ?? '').trim();
    if (supplied.isNotEmpty) {
      final QuarkPan pan = _injectedPan ??= QuarkPan();
      pan.adoptCookie(supplied);
      final Map<String, dynamic> info = await pan.sessionInfo();
      if (info['code']?.toString() != '0') {
        throw const CloudDriveException(
          'quark',
          'auth_required',
          '夸克会话校验失败，请重新扫码授权',
          needsAuth: true,
        );
      }
      await QuarkCredential.save(supplied);
      return CloudDriveAccount(
        providerId: providerId,
        accountId: _quarkAccountId(),
        displayName: '${info['nick'] ?? ''}',
      );
    }
    final QuarkPan pan = await _client();
    if (!QuarkCredential.isLoggedIn) {
      throw const CloudDriveException(
        'quark',
        'auth_required',
        '请先在「网盘账号」完成夸克扫码登录',
        needsAuth: true,
      );
    }
    final Map<String, dynamic> info = await pan.sessionInfo();
    if (info['code']?.toString() != '0') {
      throw const CloudDriveException(
        'quark',
        'auth_required',
        '夸克会话已失效，请重新扫码授权',
        needsAuth: true,
      );
    }
    return CloudDriveAccount(
      providerId: providerId,
      accountId: _quarkAccountId(),
      displayName: '${info['nick'] ?? ''}',
    );
  }

  @override
  Future<CloudDriveSession?> currentSession() async {
    await QuarkCredential.load();
    if (!QuarkCredential.isLoggedIn) return null;
    return CloudDriveSession(
      providerId: providerId,
      accountId: _quarkAccountId(),
      accessToken: QuarkCredential.cookie,
    );
  }

  @override
  Future<CloudDriveSession> refreshToken() async {
    await validateSession();
    return (await currentSession())!;
  }

  @override
  Future<void> validateSession() async {
    final QuarkPan pan = await _client(requireLogin: true);
    final Map<String, dynamic> info = await pan.sessionInfo();
    if (info['code']?.toString() != '0') {
      throw const CloudDriveException(
        'quark',
        'auth_required',
        '夸克会话已失效，请重新扫码授权',
        needsAuth: true,
      );
    }
  }

  @override
  Future<void> logout() async {
    await revokeSession();
  }

  @override
  Future<void> revokeSession() async {
    await QuarkCredential.clear();
    _selected.clear();
    try {
      await quarkTvApi.logout();
    } on Object {
      // Local credential is already gone; TV channel may be absent in tests.
    }
  }

  @override
  Future<CloudDriveShare> resolveShare(
    String link, {
    String passcode = '',
  }) async {
    try {
      final ({String pwdId, String passcode}) parsed = QuarkPan.parseShare(
        link,
      );
      if (parsed.pwdId.isEmpty) {
        throw const CloudDriveException('quark', 'invalid_share', '无法识别夸克分享链接');
      }
      final String code = passcode.trim().isEmpty
          ? parsed.passcode
          : passcode.trim();
      final QuarkPan pan = await _client();
      final String stoken = await pan.shareToken(parsed.pwdId, code);
      final CloudDriveShare share = CloudDriveShare(
        providerId: providerId,
        shareId: parsed.pwdId,
        url: link,
        passcode: code,
        extra: <String, Object?>{'stoken': stoken},
      );
      return share;
    } on Object catch (error) {
      throw _wrap(providerId, error);
    }
  }

  @override
  Future<List<CloudDriveFile>> listFiles(
    CloudDriveShare share, {
    String parentId = 'root',
    int page = 1,
    int pageSize = 50,
    String sort = '',
  }) async {
    try {
      final String stoken = '${share.extra['stoken'] ?? ''}';
      if (stoken.isEmpty) {
        throw const CloudDriveException(
          'quark',
          'share_token_missing',
          '分享令牌缺失，请重新解析分享链接',
        );
      }
      // Public share listing works without a Quark account; only download /
      // transfer requires one. Keeping this step anonymous preserves the
      // detail-page behavior where episodes are visible before login.
      final QuarkPan pan = await _client(requireLogin: false);
      final List<QuarkFile> files = await pan.listShare(
        share.shareId,
        stoken,
        pdirFid: parentId == 'root' ? '0' : parentId,
        page: page,
        pageSize: pageSize,
        sort: sort,
      );
      final List<CloudDriveFile> out = files
          .map(
            (QuarkFile f) => CloudDriveFile(
              providerId: providerId,
              id: f.fid,
              name: f.name,
              isDir: f.isDir,
              size: f.size,
              parentId: parentId,
            ),
          )
          .toList(growable: false);
      for (final CloudDriveFile f in out) {
        _selected[f.id] = f;
      }
      return out;
    } on Object catch (error) {
      throw _wrap(providerId, error);
    }
  }

  @override
  Future<CloudDriveFile?> selectFile(String fileId) async => _selected[fileId];

  @override
  Future<CloudDriveDownload> resolveDownload(
    CloudDriveShare share,
    CloudDriveFile file, {
    bool persistToDrive = false,
  }) async {
    if (file.isDir) {
      throw const CloudDriveException('quark', 'not_a_file', '请选择视频文件，而不是文件夹');
    }
    if (!persistToDrive) {
      throw const CloudDriveException(
        'quark',
        'persist_required',
        '夸克分享需先转存到本人网盘，再获取播放地址',
      );
    }
    try {
      final QuarkPan pan = await _client(requireLogin: true);
      final String stoken = '${share.extra['stoken'] ?? ''}';
      if (stoken.isEmpty) {
        throw const CloudDriveException(
          'quark',
          'share_token_missing',
          '分享令牌缺失，请重新解析分享链接',
        );
      }
      final String saved = await pan.saveToMyDrive(
        share.shareId,
        stoken,
        <String>[file.id],
        '0',
      );
      if (saved.trim().isEmpty) {
        throw const CloudDriveException(
          'quark',
          'copy_failed',
          '转存完成但未返回目标文件 ID',
        );
      }
      final String url = await pan.downloadUrl(saved);
      if (url.trim().isEmpty) {
        throw const CloudDriveException(
          'quark',
          'download_url_empty',
          '上游未返回播放地址',
        );
      }
      final DateTime now = DateTime.now();
      final CloudDriveDownload download = CloudDriveDownload(
        providerId: providerId,
        fileId: file.id,
        savedFileId: saved,
        url: url,
        headers: await getPlaybackHeaders(url),
        fetchedAt: now,
        expiresAt: now.add(const Duration(minutes: 20)),
      );
      return download;
    } on Object catch (error) {
      throw _wrap(providerId, error);
    }
  }

  @override
  Future<CloudDriveDownload> refreshDownloadUrl(
    CloudDriveDownload previous,
  ) async {
    try {
      final String saved = previous.savedFileId.trim().isEmpty
          ? previous.fileId
          : previous.savedFileId;
      final QuarkPan pan = await _client(requireLogin: true);
      final String url = await pan.downloadUrl(saved);
      if (url.trim().isEmpty) {
        throw const CloudDriveException(
          'quark',
          'download_url_empty',
          '上游未返回播放地址',
        );
      }
      final DateTime now = DateTime.now();
      return CloudDriveDownload(
        providerId: providerId,
        fileId: previous.fileId,
        savedFileId: saved,
        url: url,
        headers: await getPlaybackHeaders(url),
        fetchedAt: now,
        expiresAt: now.add(const Duration(minutes: 20)),
      );
    } on Object catch (error) {
      throw _wrap(providerId, error);
    }
  }

  @override
  Future<Map<String, String>> getPlaybackHeaders(String url) async {
    return <String, String>{
      'User-Agent': _quarkUa,
      'Referer': 'https://pan.quark.cn/',
      'Accept': '*/*',
    };
  }
}

/// Real Aliyun adapter built on [AliyunAuth] + [AliyunTokenStore] + [AliyunPan].
class AliyunCloudDriveProvider implements CloudDriveProvider {
  AliyunCloudDriveProvider({
    AliyunAuth? auth,
    AliyunPan? pan,
    AliyunTokenStore? store,
  }) : _auth = auth ?? AliyunAuth(),
       _pan = pan ?? AliyunPan(),
       _store = store ?? AliyunTokenStore();

  final AliyunAuth _auth;
  final AliyunPan _pan;
  final AliyunTokenStore _store;
  AliyunSession? _memory;
  final Map<String, CloudDriveFile> _selected = <String, CloudDriveFile>{};
  final Map<String, String> _driveIds = <String, String>{};

  @override
  String get providerId => 'aliyun';

  Future<AliyunSession> _session({bool forceRefresh = false}) async {
    AliyunSession? current = _memory;
    if (current == null || forceRefresh) {
      final AliyunSession stored = await _store.loadSession();
      if (!stored.hasRefreshToken) {
        throw const CloudDriveException(
          'aliyun',
          'auth_required',
          '请先在「网盘账号」完成阿里云盘授权',
          needsAuth: true,
        );
      }
      current = stored.hasAccessToken && !stored.expiredAt(DateTime.now())
          ? stored
          : await _auth.refresh(stored);
      await _store.saveSession(current);
      _memory = current;
    } else if (current.expiredAt(DateTime.now())) {
      current = await _auth.refresh(current);
      await _store.saveSession(current);
      _memory = current;
    }
    if (!current.hasAccessToken) {
      throw const CloudDriveException(
        'aliyun',
        'auth_required',
        '阿里云盘会话无效，请重新授权',
        needsAuth: true,
      );
    }
    return current;
  }

  @override
  Future<CloudDriveAccount> authenticate({Map<String, String>? options}) async {
    final String refresh = (options?['refresh_token'] ?? '').trim();
    if (refresh.isEmpty) {
      final CloudDriveSession? existing = await currentSession();
      if (existing == null) {
        throw const CloudDriveException(
          'aliyun',
          'auth_required',
          '请在「网盘账号」完成阿里云盘授权',
          needsAuth: true,
        );
      }
      return const CloudDriveAccount(
        providerId: 'aliyun',
        accountId: 'default',
        displayName: '阿里云盘',
      );
    }
    final AliyunSession session = await _auth.loginWithRefreshToken(refresh);
    await _store.saveSession(session);
    _memory = session;
    return const CloudDriveAccount(
      providerId: 'aliyun',
      accountId: 'default',
      displayName: '阿里云盘',
    );
  }

  @override
  Future<CloudDriveSession?> currentSession() async {
    final AliyunSession s = _memory ?? await _store.loadSession();
    if (!s.hasRefreshToken && !s.hasAccessToken) return null;
    return CloudDriveSession(
      providerId: providerId,
      accountId: 'default',
      accessToken: s.accessToken,
      refreshToken: s.refreshToken,
      expiresAt: s.expiresAt,
    );
  }

  @override
  Future<CloudDriveSession> refreshToken() async {
    final AliyunSession stored = await _store.loadSession();
    if (!stored.hasRefreshToken) {
      throw const CloudDriveException(
        'aliyun',
        'auth_required',
        '阿里云盘 refresh_token 缺失，请重新授权',
        needsAuth: true,
      );
    }
    final AliyunSession fresh = await _auth.refresh(stored);
    await _store.saveSession(fresh);
    _memory = fresh;
    return CloudDriveSession(
      providerId: providerId,
      accountId: 'default',
      accessToken: fresh.accessToken,
      refreshToken: fresh.refreshToken,
      expiresAt: fresh.expiresAt,
    );
  }

  @override
  Future<void> validateSession() async {
    final AliyunSession s = await _session();
    await _pan.defaultDriveIdOpen(session: s);
  }

  @override
  Future<void> logout() async {
    await revokeSession();
  }

  @override
  Future<void> revokeSession() async {
    _memory = null;
    _selected.clear();
    _driveIds.clear();
    await _store.clear();
  }

  @override
  Future<CloudDriveShare> resolveShare(
    String link, {
    String passcode = '',
  }) async {
    try {
      final String? id = AliyunPan.shareIdOf(link);
      if (id == null || id.isEmpty) {
        throw const CloudDriveException(
          'aliyun',
          'invalid_share',
          '无法识别阿里云盘分享链接',
        );
      }
      if (passcode.trim().isNotEmpty) {
        throw const CloudDriveException(
          'aliyun',
          'passcode_unsupported',
          '当前官方接口未提供带提取码分享的匿名令牌接口',
        );
      }
      final AliyunShareInfo info = await _pan.shareByAnonymous(id);
      if (info.hasPwd) {
        throw const CloudDriveException(
          'aliyun',
          'passcode_required',
          '该分享需要提取码，当前接口暂不支持提取码校验',
        );
      }
      return CloudDriveShare(
        providerId: providerId,
        shareId: id,
        url: link,
        passcode: passcode,
        title: info.shareName,
        extra: <String, Object?>{
          'fileCount': info.fileCount,
          'expiration': info.expiration,
        },
      );
    } on Object catch (error) {
      throw _wrap(providerId, error);
    }
  }

  @override
  Future<List<CloudDriveFile>> listFiles(
    CloudDriveShare share, {
    String parentId = 'root',
    int page = 1,
    int pageSize = 50,
    String sort = '',
  }) async {
    try {
      final AliyunSession session = await _session();
      final List<AliyunShareFile> files = await _pan.listShareWithSession(
        session: session,
        shareId: share.shareId,
        parentFileId: parentId,
        limit: pageSize.clamp(1, 100),
      );
      final List<CloudDriveFile> all = files
          .map(
            (AliyunShareFile f) => CloudDriveFile(
              providerId: providerId,
              id: f.fileId,
              name: f.name,
              isDir: f.isFolder,
              parentId: parentId,
            ),
          )
          .toList(growable: false);
      if (sort.toLowerCase().contains('name')) {
        all.sort(
          (CloudDriveFile a, CloudDriveFile b) =>
              sort.toLowerCase().contains('desc')
              ? b.name.compareTo(a.name)
              : a.name.compareTo(b.name),
        );
      }
      final int start = (page - 1) < 0 ? 0 : (page - 1) * pageSize;
      final List<CloudDriveFile> out = start >= all.length
          ? const <CloudDriveFile>[]
          : all.sublist(start, (start + pageSize).clamp(0, all.length));
      for (final CloudDriveFile f in out) {
        _selected[f.id] = f;
      }
      return out;
    } on Object catch (error) {
      throw _wrap(providerId, error);
    }
  }

  @override
  Future<CloudDriveFile?> selectFile(String fileId) async => _selected[fileId];

  @override
  Future<CloudDriveDownload> resolveDownload(
    CloudDriveShare share,
    CloudDriveFile file, {
    bool persistToDrive = false,
  }) async {
    if (file.isDir) {
      throw const CloudDriveException('aliyun', 'not_a_file', '请选择视频文件，而不是文件夹');
    }
    if (!persistToDrive) {
      throw const CloudDriveException(
        'aliyun',
        'persist_required',
        '阿里云盘分享直链接口已下线，需先转存到本人网盘',
      );
    }
    try {
      final AliyunSession session = await _session();
      final AliyunCopyResult copied = await _pan.copyShareFile(
        session: session,
        shareId: share.shareId,
        fileId: file.id,
      );
      final AliyunDownloadTarget target = await _pan.downloadUrlOfOwnFile(
        session: session,
        driveId: copied.driveId,
        fileId: copied.fileId,
      );
      final Map<String, String> headers = await getPlaybackHeaders(target.url);
      final DateTime now = DateTime.now();
      _driveIds[file.id] = copied.driveId;
      return CloudDriveDownload(
        providerId: providerId,
        fileId: file.id,
        savedFileId: copied.fileId,
        url: target.url,
        headers: headers,
        fetchedAt: now,
        expiresAt: target.expiresAt ?? now.add(const Duration(minutes: 15)),
        extra: <String, Object?>{'driveId': copied.driveId},
      );
    } on Object catch (error) {
      throw _wrap(providerId, error);
    }
  }

  @override
  Future<CloudDriveDownload> refreshDownloadUrl(
    CloudDriveDownload previous,
  ) async {
    try {
      final AliyunSession session = await _session();
      final String driveId = '${previous.extra['driveId'] ?? ''}'.trim();
      if (driveId.isEmpty || previous.savedFileId.isEmpty) {
        throw const CloudDriveException(
          'aliyun',
          'refresh_not_possible',
          '缺少转存后的 drive_id/file_id，请重新解析该文件',
        );
      }
      final AliyunDownloadTarget target = await _pan.downloadUrlOfOwnFile(
        session: session,
        driveId: driveId,
        fileId: previous.savedFileId,
      );
      final DateTime now = DateTime.now();
      return CloudDriveDownload(
        providerId: providerId,
        fileId: previous.fileId,
        savedFileId: previous.savedFileId,
        url: target.url,
        headers: await getPlaybackHeaders(target.url),
        fetchedAt: now,
        expiresAt: target.expiresAt ?? now.add(const Duration(minutes: 15)),
        extra: previous.extra,
      );
    } on Object catch (error) {
      throw _wrap(providerId, error);
    }
  }

  @override
  Future<Map<String, String>> getPlaybackHeaders(String url) async {
    return <String, String>{
      'User-Agent':
          'Mozilla/5.0 (Linux; Android 15; M3CatVod) '
          'AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
      'Referer': 'https://www.alipan.com/',
      'Accept': '*/*',
    };
  }
}

String _driveAccountId(String prefix, String cookie) {
  final String raw = cookie.trim();
  if (raw.isEmpty) return 'anonymous';
  return '${prefix}_${TvBoxPersistentCache.sha256Hex(raw).substring(0, 16)}';
}

CloudDriveException _cloudDriveError(String providerId, Object error) {
  if (error is CloudDriveException) return error;
  if (error is CloudPanException) {
    return CloudDriveException(
      providerId,
      error.code,
      error.message,
      needsAuth: error.needsAuth,
      retryable: error.retryable,
    );
  }
  return _wrap(providerId, error);
}

/// P11: real Baidu Pan adapter built on [BaiduPanClient].
///
/// Share links can be browsed anonymously; obtaining a signed download URL
/// requires a logged-in Baidu cookie (BDUSS). Direct share playback does not
/// copy the file into the user's drive.
class BaiduCloudDriveProvider implements CloudDriveProvider {
  BaiduCloudDriveProvider({
    BaiduPanClient? pan,
    BaiduCredential? credential,
    DateTime Function()? clock,
  }) : _pan = pan ?? BaiduPanClient(),
       _credential = credential ?? BaiduCredential(),
       _clock = clock ?? DateTime.now;

  final BaiduPanClient _pan;
  final BaiduCredential _credential;
  final DateTime Function() _clock;
  final Map<String, CloudDriveFile> _selected = <String, CloudDriveFile>{};

  @override
  String get providerId => 'baidu';

  Future<String> _cookie() async {
    await _credential.load();
    return BaiduCredential.cookie;
  }

  Map<String, Object?> _shareExtra(BaiduShareInfo info) => <String, Object?>{
    'short': info.short,
    'surl': info.surl,
    'shareId': info.shareId,
    'uk': info.uk,
    'sekey': info.sekey,
    'shareCookie': info.shareCookie,
    'sharePasscode': info.passcode,
  };

  BaiduShareInfo? _infoOf(Map<String, Object?> extra) {
    final String short = '${extra['short'] ?? ''}';
    final String shareId = '${extra['shareId'] ?? ''}';
    final String uk = '${extra['uk'] ?? ''}';
    final String sekey = '${extra['sekey'] ?? ''}';
    if (short.isEmpty || shareId.isEmpty || uk.isEmpty) return null;
    return BaiduShareInfo(
      short: short,
      surl: '${extra['surl'] ?? verifySurl(short)}',
      passcode: '${extra['sharePasscode'] ?? ''}',
      shareId: shareId,
      uk: uk,
      sekey: sekey,
      shareCookie: '${extra['shareCookie'] ?? ''}',
    );
  }

  Future<BaiduShareInfo> _ensureInfo(CloudDriveShare share) async {
    final BaiduShareInfo? existing = _infoOf(share.extra);
    if (existing != null) return existing;
    final BaiduShareInfo info = await _pan.resolveShare(
      share.url,
      passcode: share.passcode,
      accountCookie: await _cookie(),
    );
    return info;
  }

  @override
  Future<CloudDriveAccount> authenticate({Map<String, String>? options}) async {
    try {
      final String supplied = (options?['cookie'] ?? '').trim();
      final String cookie = supplied.isNotEmpty ? supplied : await _cookie();
      if (cookie.isEmpty || !BaiduCredential.isSessionCookie(cookie)) {
        throw const CloudDriveException(
          'baidu',
          'auth_required',
          '请先在「网盘账号」完成百度网盘登录',
          needsAuth: true,
        );
      }
      final BaiduSessionResult result = await refreshBaiduSession(cookie);
      if (result.changed) await _credential.save(result.cookie);
      if (!result.loggedIn) {
        if (result.unknown) {
          throw const CloudDriveException(
            'baidu',
            'validation_unknown',
            '暂时无法确认百度网盘会话状态',
            retryable: true,
          );
        }
        throw const CloudDriveException(
          'baidu',
          'auth_required',
          '百度网盘会话已失效，请重新登录',
          needsAuth: true,
        );
      }
      return CloudDriveAccount(
        providerId: providerId,
        accountId: _driveAccountId('b', result.cookie),
        displayName: '百度网盘',
      );
    } on Object catch (error) {
      throw _cloudDriveError(providerId, error);
    }
  }

  @override
  Future<CloudDriveSession?> currentSession() async {
    final String cookie = await _cookie();
    if (!BaiduCredential.isSessionCookie(cookie)) return null;
    return CloudDriveSession(
      providerId: providerId,
      accountId: _driveAccountId('b', cookie),
      accessToken: cookie,
    );
  }

  @override
  Future<CloudDriveSession> refreshToken() async {
    await validateSession();
    return (await currentSession())!;
  }

  @override
  Future<void> validateSession() async {
    try {
      final String cookie = await _cookie();
      if (cookie.isEmpty || !BaiduCredential.isSessionCookie(cookie)) {
        throw const CloudDriveException(
          'baidu',
          'auth_required',
          '请先登录百度网盘',
          needsAuth: true,
        );
      }
      final BaiduSessionResult result = await refreshBaiduSession(cookie);
      if (result.changed) await _credential.save(result.cookie);
      if (!result.loggedIn) {
        if (result.unknown) {
          throw const CloudDriveException(
            'baidu',
            'validation_unknown',
            '暂时无法确认百度网盘会话状态',
            retryable: true,
          );
        }
        throw const CloudDriveException(
          'baidu',
          'auth_required',
          '百度网盘会话已失效，请重新登录',
          needsAuth: true,
        );
      }
    } on Object catch (error) {
      throw _cloudDriveError(providerId, error);
    }
  }

  @override
  Future<void> logout() => revokeSession();

  @override
  Future<void> revokeSession() async {
    await _credential.clear();
    _selected.clear();
  }

  @override
  Future<CloudDriveShare> resolveShare(
    String link, {
    String passcode = '',
  }) async {
    try {
      final BaiduShareInfo info = await _pan.resolveShare(
        link,
        passcode: passcode,
        accountCookie: await _cookie(),
      );
      return CloudDriveShare(
        providerId: providerId,
        shareId: info.shareId,
        url: link,
        passcode: info.passcode,
        title: '百度网盘',
        extra: _shareExtra(info),
      );
    } on Object catch (error) {
      throw _cloudDriveError(providerId, error);
    }
  }

  @override
  Future<List<CloudDriveFile>> listFiles(
    CloudDriveShare share, {
    String parentId = 'root',
    int page = 1,
    int pageSize = 50,
    String sort = '',
  }) async {
    try {
      final BaiduShareInfo info = await _ensureInfo(share);
      final List<BaiduPanFile> files = await _pan.listShare(
        info,
        parentId: parentId,
        page: page,
        pageSize: pageSize,
        accountCookie: await _cookie(),
      );
      final List<CloudDriveFile> out = <CloudDriveFile>[];
      for (final BaiduPanFile item in files) {
        final String id = item.isDir
            ? (item.path.isNotEmpty ? item.path : item.fsId)
            : item.fsId;
        final CloudDriveFile file = CloudDriveFile(
          providerId: providerId,
          id: id,
          name: item.name,
          isDir: item.isDir,
          size: item.size,
          parentId: parentId,
        );
        _selected[id] = file;
        if (item.fsId != id) _selected[item.fsId] = file;
        out.add(file);
      }
      return out;
    } on Object catch (error) {
      throw _cloudDriveError(providerId, error);
    }
  }

  @override
  Future<CloudDriveFile?> selectFile(String fileId) async => _selected[fileId];

  Future<CloudDriveDownload> _download(
    CloudDriveShare share,
    BaiduShareInfo info,
    CloudDriveFile file,
  ) async {
    if (file.isDir) {
      throw const CloudDriveException('baidu', 'not_a_file', '目录没有可播放的下载地址');
    }
    final BaiduDownloadTarget target = await _pan.resolveDownload(
      info,
      BaiduPanFile(
        fsId: file.id,
        name: file.name,
        isDir: file.isDir,
        size: file.size,
        path: '',
      ),
      accountCookie: await _cookie(),
    );
    final DateTime now = _clock();
    _selected[file.id] = file;
    return CloudDriveDownload(
      providerId: providerId,
      fileId: file.id,
      url: target.url,
      headers: target.headers,
      fetchedAt: now,
      expiresAt: now.add(const Duration(minutes: 15)),
      extra: <String, Object?>{
        'shareUrl': share.url,
        'sharePasscode': share.passcode,
        'fileParentId': file.parentId,
      },
    );
  }

  @override
  Future<CloudDriveDownload> resolveDownload(
    CloudDriveShare share,
    CloudDriveFile file, {
    bool persistToDrive = false,
  }) async {
    try {
      final BaiduShareInfo info = await _ensureInfo(share);
      return await _download(share, info, file);
    } on Object catch (error) {
      throw _cloudDriveError(providerId, error);
    }
  }

  @override
  Future<CloudDriveDownload> refreshDownloadUrl(
    CloudDriveDownload previous,
  ) async {
    try {
      final String url = '${previous.extra['shareUrl'] ?? ''}';
      final String passcode = '${previous.extra['sharePasscode'] ?? ''}';
      if (url.isEmpty) {
        throw const CloudDriveException(
          'baidu',
          'refresh_not_possible',
          '缺少分享地址，请重新解析该文件',
        );
      }
      final CloudDriveShare share = await resolveShare(url, passcode: passcode);
      final CloudDriveFile file = CloudDriveFile(
        providerId: providerId,
        id: previous.fileId,
        name: '',
        isDir: false,
        parentId: '${previous.extra['fileParentId'] ?? ''}',
      );
      return await _download(share, await _ensureInfo(share), file);
    } on Object catch (error) {
      throw _cloudDriveError(providerId, error);
    }
  }

  @override
  Future<Map<String, String>> getPlaybackHeaders(String url) async =>
      <String, String>{
        'User-Agent': baiduPanDownloadUa,
        'Referer': 'https://pan.baidu.com/',
        'Accept': '*/*',
      };
}

/// P11: real UC drive adapter built on [UcPanClient].
class UcCloudDriveProvider implements CloudDriveProvider {
  UcCloudDriveProvider({
    UcPanClient? pan,
    UcCredential? credential,
    DateTime Function()? clock,
  }) : _pan = pan ?? UcPanClient(),
       _credential = credential ?? UcCredential(),
       _clock = clock ?? DateTime.now;

  final UcPanClient _pan;
  final UcCredential _credential;
  final DateTime Function() _clock;
  final Map<String, UcPanFile> _files = <String, UcPanFile>{};
  final Map<String, CloudDriveFile> _selected = <String, CloudDriveFile>{};

  @override
  String get providerId => 'uc';

  Future<String> _cookie() async {
    await _credential.load();
    return UcCredential.cookie;
  }

  Map<String, Object?> _shareExtra(UcShareInfo info) => <String, Object?>{
    'pwdId': info.pwdId,
    'stoken': info.stoken,
    'shareCookie': info.shareCookie,
    'sharePasscode': info.passcode,
  };

  UcShareInfo? _infoOf(Map<String, Object?> extra) {
    final String pwdId = '${extra['pwdId'] ?? ''}';
    final String stoken = '${extra['stoken'] ?? ''}';
    if (pwdId.isEmpty || stoken.isEmpty) return null;
    return UcShareInfo(
      pwdId: pwdId,
      passcode: '${extra['sharePasscode'] ?? ''}',
      stoken: stoken,
      shareCookie: '${extra['shareCookie'] ?? ''}',
    );
  }

  Future<UcShareInfo> _ensureInfo(CloudDriveShare share) async {
    final UcShareInfo? existing = _infoOf(share.extra);
    if (existing != null) return existing;
    return _pan.resolveShare(share.url, passcode: share.passcode);
  }

  @override
  Future<CloudDriveAccount> authenticate({Map<String, String>? options}) async {
    try {
      final String supplied = (options?['cookie'] ?? '').trim();
      final String cookie = supplied.isNotEmpty ? supplied : await _cookie();
      if (cookie.isEmpty || !UcCredential.isSessionCookie(cookie)) {
        throw const CloudDriveException(
          'uc',
          'auth_required',
          '请先在「网盘账号」完成 UC 网盘登录',
          needsAuth: true,
        );
      }
      final UcSessionResult result = await refreshUcSession(cookie);
      if (result.changed) await _credential.save(result.cookie);
      if (!result.loggedIn) {
        if (result.unknown) {
          throw const CloudDriveException(
            'uc',
            'validation_unknown',
            '暂时无法确认 UC 网盘会话状态',
            retryable: true,
          );
        }
        throw const CloudDriveException(
          'uc',
          'auth_required',
          'UC 网盘会话已失效，请重新登录',
          needsAuth: true,
        );
      }
      return CloudDriveAccount(
        providerId: providerId,
        accountId: _driveAccountId('u', result.cookie),
        displayName: result.nickname.isNotEmpty ? result.nickname : 'UC 网盘',
      );
    } on Object catch (error) {
      throw _cloudDriveError(providerId, error);
    }
  }

  @override
  Future<CloudDriveSession?> currentSession() async {
    final String cookie = await _cookie();
    if (!UcCredential.isSessionCookie(cookie)) return null;
    return CloudDriveSession(
      providerId: providerId,
      accountId: _driveAccountId('u', cookie),
      accessToken: cookie,
    );
  }

  @override
  Future<CloudDriveSession> refreshToken() async {
    await validateSession();
    return (await currentSession())!;
  }

  @override
  Future<void> validateSession() async {
    try {
      final String cookie = await _cookie();
      if (cookie.isEmpty || !UcCredential.isSessionCookie(cookie)) {
        throw const CloudDriveException(
          'uc',
          'auth_required',
          '请先登录 UC 网盘',
          needsAuth: true,
        );
      }
      final UcSessionResult result = await refreshUcSession(cookie);
      if (result.changed) await _credential.save(result.cookie);
      if (!result.loggedIn) {
        if (result.unknown) {
          throw const CloudDriveException(
            'uc',
            'validation_unknown',
            '暂时无法确认 UC 网盘会话状态',
            retryable: true,
          );
        }
        throw const CloudDriveException(
          'uc',
          'auth_required',
          'UC 网盘会话已失效，请重新登录',
          needsAuth: true,
        );
      }
    } on Object catch (error) {
      throw _cloudDriveError(providerId, error);
    }
  }

  @override
  Future<void> logout() => revokeSession();

  @override
  Future<void> revokeSession() async {
    await _credential.clear();
    _files.clear();
    _selected.clear();
  }

  @override
  Future<CloudDriveShare> resolveShare(
    String link, {
    String passcode = '',
  }) async {
    try {
      final UcShareInfo info = await _pan.resolveShare(
        link,
        passcode: passcode,
      );
      return CloudDriveShare(
        providerId: providerId,
        shareId: info.pwdId,
        url: link,
        passcode: info.passcode,
        title: 'UC 网盘',
        extra: _shareExtra(info),
      );
    } on Object catch (error) {
      throw _cloudDriveError(providerId, error);
    }
  }

  @override
  Future<List<CloudDriveFile>> listFiles(
    CloudDriveShare share, {
    String parentId = 'root',
    int page = 1,
    int pageSize = 50,
    String sort = '',
  }) async {
    try {
      final UcShareInfo info = await _ensureInfo(share);
      final List<UcPanFile> files = await _pan.listShare(
        info,
        parentId: parentId,
        page: page,
        pageSize: pageSize,
        cookie: await _cookie(),
      );
      final List<CloudDriveFile> out = <CloudDriveFile>[];
      for (final UcPanFile item in files) {
        final CloudDriveFile file = CloudDriveFile(
          providerId: providerId,
          id: item.fid,
          name: item.name,
          isDir: item.isDir,
          size: item.size,
          parentId: parentId,
        );
        _files[item.fid] = item;
        _selected[item.fid] = file;
        out.add(file);
      }
      return out;
    } on Object catch (error) {
      throw _cloudDriveError(providerId, error);
    }
  }

  @override
  Future<CloudDriveFile?> selectFile(String fileId) async => _selected[fileId];

  Future<UcPanFile?> _findFile(UcShareInfo info, CloudDriveFile file) async {
    final UcPanFile? known = _files[file.id];
    if (known != null) return known;
    final String parentId = file.parentId.isEmpty ? 'root' : file.parentId;
    for (int page = 1; page <= 20; page++) {
      final List<UcPanFile> files = await _pan.listShare(
        info,
        parentId: parentId,
        page: page,
        pageSize: 100,
        cookie: await _cookie(),
      );
      for (final UcPanFile item in files) {
        _files[item.fid] = item;
      }
      final UcPanFile? hit = _files[file.id];
      if (hit != null) return hit;
      if (files.length < 100) break;
    }
    return null;
  }

  Future<CloudDriveDownload> _download(
    CloudDriveShare share,
    UcShareInfo info,
    CloudDriveFile file,
  ) async {
    if (file.isDir) {
      throw const CloudDriveException('uc', 'not_a_file', '目录没有可播放的下载地址');
    }
    final UcPanFile? uf = await _findFile(info, file);
    if (uf == null) {
      throw const CloudDriveException(
        'uc',
        'file_token_missing',
        '分享文件令牌缺失，请重新加载文件列表后再试',
      );
    }
    final UcDownloadTarget target = await _pan.resolveDownload(
      info,
      uf,
      cookie: await _cookie(),
    );
    final DateTime now = _clock();
    _selected[file.id] = file;
    return CloudDriveDownload(
      providerId: providerId,
      fileId: file.id,
      url: target.url,
      headers: target.headers,
      fetchedAt: now,
      expiresAt: now.add(const Duration(minutes: 10)),
      extra: <String, Object?>{
        'shareUrl': share.url,
        'sharePasscode': share.passcode,
        'fileParentId': file.parentId,
      },
    );
  }

  @override
  Future<CloudDriveDownload> resolveDownload(
    CloudDriveShare share,
    CloudDriveFile file, {
    bool persistToDrive = false,
  }) async {
    try {
      final UcShareInfo info = await _ensureInfo(share);
      return await _download(share, info, file);
    } on Object catch (error) {
      throw _cloudDriveError(providerId, error);
    }
  }

  @override
  Future<CloudDriveDownload> refreshDownloadUrl(
    CloudDriveDownload previous,
  ) async {
    try {
      final String url = '${previous.extra['shareUrl'] ?? ''}';
      final String passcode = '${previous.extra['sharePasscode'] ?? ''}';
      if (url.isEmpty) {
        throw const CloudDriveException(
          'uc',
          'refresh_not_possible',
          '缺少分享地址，请重新解析该文件',
        );
      }
      final CloudDriveShare share = await resolveShare(url, passcode: passcode);
      final CloudDriveFile file = CloudDriveFile(
        providerId: providerId,
        id: previous.fileId,
        name: '',
        isDir: false,
        parentId: '${previous.extra['fileParentId'] ?? ''}',
      );
      return await _download(share, await _ensureInfo(share), file);
    } on Object catch (error) {
      throw _cloudDriveError(providerId, error);
    }
  }

  @override
  Future<Map<String, String>> getPlaybackHeaders(String url) async =>
      <String, String>{
        'User-Agent': ucPanUa,
        'Referer': 'https://drive.uc.cn/',
        'Accept': '*/*',
      };
}

class CloudDriveProviderRegistry {
  CloudDriveProviderRegistry({
    Map<String, CloudDriveProvider>? providers,
    TvBoxPersistentCache? cache,
  }) {
    final Map<String, CloudDriveProvider> base =
        providers ??
        <String, CloudDriveProvider>{
          'quark': QuarkCloudDriveProvider(),
          'aliyun': AliyunCloudDriveProvider(),
          'baidu': BaiduCloudDriveProvider(),
          'uc': UcCloudDriveProvider(),
        };
    for (final MapEntry<String, CloudDriveProvider> item in base.entries) {
      final String id = item.key.trim().toLowerCase();
      _providers[id] = cache == null
          ? item.value
          : CachedCloudDriveProvider(item.value, cache);
    }
  }

  final Map<String, CloudDriveProvider> _providers =
      <String, CloudDriveProvider>{};

  CloudDriveProvider? operator [](String id) =>
      _providers[id.trim().toLowerCase()];

  List<String> get ids => _providers.keys.toList(growable: false);

  Map<String, CloudDriveProvider> get all =>
      Map<String, CloudDriveProvider>.unmodifiable(_providers);
}

final CloudDriveProviderRegistry cloudDriveProviders =
    CloudDriveProviderRegistry(cache: TvBoxPersistentCache());
