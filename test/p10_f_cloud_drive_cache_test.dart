import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/cloud_drive_cache.dart';
import 'package:m3_catvod/catvod/cloud_drive_provider.dart';
import 'package:m3_catvod/tvbox/tvbox_persistent_cache.dart';

class _FakeCachedProvider implements CloudDriveProvider {
  _FakeCachedProvider({required this.clock});

  final DateTime Function() clock;
  String accountId = 'acct-a';
  bool loggedIn = true;
  bool failList = false;
  int listCalls = 0;
  int resolveCalls = 0;
  int refreshCalls = 0;

  @override
  String get providerId => 'fake';

  @override
  Future<CloudDriveAccount> authenticate({Map<String, String>? options}) async {
    loggedIn = true;
    return CloudDriveAccount(
      providerId: providerId,
      accountId: accountId,
      displayName: 'Fake',
    );
  }

  @override
  Future<CloudDriveSession?> currentSession() async => loggedIn
      ? CloudDriveSession(providerId: providerId, accountId: accountId)
      : null;

  @override
  Future<CloudDriveSession> refreshToken() async => (await currentSession())!;

  @override
  Future<void> validateSession() async {}

  @override
  Future<void> logout() async {
    loggedIn = false;
  }

  @override
  Future<void> revokeSession() async {
    loggedIn = false;
  }

  @override
  Future<CloudDriveShare> resolveShare(
    String link, {
    String passcode = '',
  }) async => CloudDriveShare(
    providerId: providerId,
    shareId: 'share1',
    url: link,
    passcode: passcode,
    title: 'Fixture',
  );

  @override
  Future<List<CloudDriveFile>> listFiles(
    CloudDriveShare share, {
    String parentId = 'root',
    int page = 1,
    int pageSize = 50,
    String sort = '',
  }) async {
    listCalls++;
    if (failList) {
      throw const CloudDriveException(
        'fake',
        'network',
        'offline',
        retryable: true,
      );
    }
    return <CloudDriveFile>[
      CloudDriveFile(
        providerId: providerId,
        id: 'video-1',
        name: 'Episode.mp4',
        isDir: false,
        size: 1234,
        parentId: parentId,
      ),
    ];
  }

  @override
  Future<CloudDriveFile?> selectFile(String fileId) async => null;

  @override
  Future<CloudDriveDownload> resolveDownload(
    CloudDriveShare share,
    CloudDriveFile file, {
    bool persistToDrive = false,
  }) async {
    resolveCalls++;
    final DateTime now = clock();
    return CloudDriveDownload(
      providerId: providerId,
      fileId: file.id,
      savedFileId: 'saved-${file.id}',
      url: 'https://cdn.example/initial-$resolveCalls.mp4',
      headers: const <String, String>{'User-Agent': 'test'},
      fetchedAt: now,
      expiresAt: now.add(const Duration(minutes: 20)),
      extra: const <String, Object?>{'driveId': 'drive1'},
    );
  }

  @override
  Future<CloudDriveDownload> refreshDownloadUrl(
    CloudDriveDownload previous,
  ) async {
    refreshCalls++;
    final DateTime now = clock();
    return CloudDriveDownload(
      providerId: providerId,
      fileId: previous.fileId,
      savedFileId: previous.savedFileId,
      url: 'https://cdn.example/refresh-$refreshCalls.mp4',
      headers: previous.headers,
      fetchedAt: now,
      expiresAt: now.add(const Duration(minutes: 20)),
      extra: previous.extra,
    );
  }

  @override
  Future<Map<String, String>> getPlaybackHeaders(String url) async =>
      const <String, String>{'User-Agent': 'test'};
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<Directory> tempDir() async {
    final Directory dir = await Directory.systemTemp.createTemp(
      'm3cloudcache_',
    );
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    return dir;
  }

  test(
    'share file list is cached per account and serves stale offline',
    () async {
      final Directory dir = await tempDir();
      DateTime now = DateTime.utc(2026, 1, 1);
      final TvBoxPersistentCache cache = TvBoxPersistentCache(
        root: dir,
        clock: () => now,
      );
      final _FakeCachedProvider fake = _FakeCachedProvider(clock: () => now);
      final CachedCloudDriveProvider provider = CachedCloudDriveProvider(
        fake,
        cache,
        clock: () => now,
      );
      const CloudDriveShare share = CloudDriveShare(
        providerId: 'fake',
        shareId: 'share1',
        url: 'https://example.test/s/share1',
        passcode: 'secret-pass',
      );

      final List<CloudDriveFile> first = await provider.listFiles(share);
      expect(first.single.name, 'Episode.mp4');
      expect(fake.listCalls, 1);
      final List<CloudDriveFile> second = await provider.listFiles(share);
      expect(second.single.name, 'Episode.mp4');
      expect(fake.listCalls, 1, reason: 'fresh share list must hit the cache');

      fake.accountId = 'acct-b';
      final List<CloudDriveFile> otherAccount = await provider.listFiles(share);
      expect(otherAccount.single.name, 'Episode.mp4');
      expect(fake.listCalls, 2, reason: 'another account must not reuse files');
      final List<TvBoxCacheEntry> entries = await cache.entries();
      expect(
        entries
            .where(
              (TvBoxCacheEntry e) =>
                  e.namespace == TvBoxCacheNamespaces.shareList,
            )
            .map((TvBoxCacheEntry e) => e.scope)
            .toSet(),
        <String>{'fake:acct-a', 'fake:acct-b'},
      );

      fake.accountId = 'acct-a';
      fake.failList = true;
      now = now.add(const Duration(minutes: 31));
      final List<CloudDriveFile> stale = await provider.listFiles(share);
      expect(stale.single.name, 'Episode.mp4');
      expect(
        fake.listCalls,
        3,
        reason: 'expired entry retries the provider once',
      );
    },
  );

  test(
    'playback download is cached, refreshed on expiry, and cleared on logout',
    () async {
      final Directory dir = await tempDir();
      DateTime now = DateTime.utc(2026, 1, 1);
      final TvBoxPersistentCache cache = TvBoxPersistentCache(
        root: dir,
        clock: () => now,
      );
      final _FakeCachedProvider fake = _FakeCachedProvider(clock: () => now);
      CachedCloudDriveProvider wrapper() =>
          CachedCloudDriveProvider(fake, cache, clock: () => now);
      const CloudDriveShare share = CloudDriveShare(
        providerId: 'fake',
        shareId: 'share1',
        url: 'https://example.test/s/share1',
        passcode: 'secret-pass',
      );
      const CloudDriveFile file = CloudDriveFile(
        providerId: 'fake',
        id: 'video-1',
        name: 'Episode.mp4',
        isDir: false,
      );

      final CloudDriveDownload first = await wrapper().resolveDownload(
        share,
        file,
        persistToDrive: true,
      );
      expect(first.url, 'https://cdn.example/initial-1.mp4');
      expect(fake.resolveCalls, 1);
      final CloudDriveDownload second = await wrapper().resolveDownload(
        share,
        file,
        persistToDrive: true,
      );
      expect(second.url, first.url);
      expect(fake.resolveCalls, 1, reason: 'fresh URL must avoid another copy');
      expect(fake.refreshCalls, 0);

      now = now.add(const Duration(minutes: 19));
      final CloudDriveDownload refreshed = await wrapper().resolveDownload(
        share,
        file,
        persistToDrive: true,
      );
      expect(refreshed.url, 'https://cdn.example/refresh-1.mp4');
      expect(fake.resolveCalls, 1);
      expect(fake.refreshCalls, 1);

      await wrapper().logout();
      final List<TvBoxCacheEntry> entries = await cache.entries();
      expect(
        entries.where((TvBoxCacheEntry e) => e.scope == 'fake:acct-a'),
        isEmpty,
        reason: 'logout must clear metadata, file lists, and URL cache',
      );
    },
  );
}
