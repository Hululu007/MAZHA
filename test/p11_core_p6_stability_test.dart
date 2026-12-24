import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/cloud_drive_cache.dart';
import 'package:m3_catvod/catvod/cloud_drive_provider.dart';
import 'package:m3_catvod/catvod/js/js_script_cache.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/tvbox/live_source_manager.dart';
import 'package:m3_catvod/tvbox/site_registry.dart';
import 'package:m3_catvod/tvbox/tvbox_persistent_cache.dart';

class _MapFetcher implements JsScriptFetcher {
  _MapFetcher(this.contents);

  final Map<String, String> contents;
  final Map<String, int> calls = <String, int>{};

  @override
  Future<String> get(String url, int timeoutSeconds) async {
    calls[url] = (calls[url] ?? 0) + 1;
    return contents[url] ?? '';
  }
}

class _DownloadOnlyProvider extends CloudDriveProvider {
  _DownloadOnlyProvider(this.headers, {required this.now});

  final Map<String, String> headers;
  final DateTime Function() now;
  int calls = 0;

  @override
  String get providerId => 'fake';

  @override
  Future<CloudDriveSession?> currentSession() async =>
      const CloudDriveSession(providerId: 'fake', accountId: 'acct-a');

  @override
  Future<CloudDriveDownload> resolveDownload(
    CloudDriveShare share,
    CloudDriveFile file, {
    bool persistToDrive = false,
  }) async {
    calls++;
    final DateTime fetched = now();
    return CloudDriveDownload(
      providerId: 'fake',
      fileId: file.id,
      url: 'https://media.example.test/$calls.mp4',
      headers: headers,
      fetchedAt: fetched,
      expiresAt: fetched.add(const Duration(minutes: 10)),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'JsScriptCache keeps an LRU bound and reloads evicted scripts',
    () async {
      final Directory dir = Directory.systemTemp.createTempSync(
        'm3_p11_js_cache_',
      );
      addTearDown(() => dir.deleteSync(recursive: true));
      DateTime now = DateTime.now();
      final _MapFetcher fetcher = _MapFetcher(<String, String>{
        'https://a.example.test/a.js': 'var a = 1;',
        'https://b.example.test/b.js': 'var b = 2;',
        'https://c.example.test/c.js': 'var c = 3;',
      });
      final JsScriptCache cache = JsScriptCache(
        fetcher: fetcher,
        cacheDir: dir,
        clock: () => now,
        ttl: const Duration(hours: 1),
        maxMemoryEntries: 2,
      );

      await cache.load('https://a.example.test/a.js');
      await cache.load('https://b.example.test/b.js');
      await cache.load('https://c.example.test/c.js');
      now = now.add(const Duration(hours: 2));

      await cache.load('https://a.example.test/a.js');
      expect(fetcher.calls['https://a.example.test/a.js'], 2);
    },
  );

  test('SiteRegistry acquires a slot after a waiter times out', () async {
    final SiteRegistry registry = SiteRegistry(
      maxConcurrent: 1,
      acquireTimeout: const Duration(milliseconds: 60),
    );
    registry.update(const <TvBoxSite>[
      TvBoxSite(key: 'a', name: 'A', type: 0, api: 'http://a.example.test'),
      TvBoxSite(key: 'b', name: 'B', type: 0, api: 'http://b.example.test'),
    ]);
    final Completer<void> gate = Completer<void>();
    final Completer<void> started = Completer<void>();
    final Future<void> first = registry.run<void>('a', (_) {
      started.complete();
      return gate.future;
    });
    await started.future;

    await expectLater(
      registry.run<int>('b', (_) async => 7),
      throwsA(isA<TimeoutException>()),
    );
    gate.complete();
    await first;
    expect(await registry.run<int>('b', (_) async => 7), 7);
  });

  test('LiveHeaderRegistry stays bounded', () {
    LiveHeaderRegistry.clear();
    addTearDown(LiveHeaderRegistry.clear);
    for (int i = 0; i < LiveHeaderRegistry.maxEntries + 5; i++) {
      LiveHeaderRegistry.register(
        'https://live.example.test/$i',
        <String, String>{'X-Test': '$i'},
      );
    }
    expect(LiveHeaderRegistry.count, LiveHeaderRegistry.maxEntries);
    expect(LiveHeaderRegistry.of('https://live.example.test/0'), isEmpty);
    expect(
      LiveHeaderRegistry.of(
        'https://live.example.test/${LiveHeaderRegistry.maxEntries + 4}',
      )['X-Test'],
      '${LiveHeaderRegistry.maxEntries + 4}',
    );
  });

  test(
    'LiveSourceManager reports an error when serving stale disk cache',
    () async {
      final Directory dir = Directory.systemTemp.createTempSync('m3_p11_live_');
      addTearDown(() => dir.deleteSync(recursive: true));
      DateTime now = DateTime.utc(2026, 1, 1);
      final TvBoxPersistentCache cache = TvBoxPersistentCache(
        root: dir,
        clock: () => now,
      );
      const String url = 'http://127.0.0.1/live.m3u';
      await cache.write(
        TvBoxCacheNamespaces.lives,
        url,
        '#EXTM3U\n#EXTINF:-1,Test\nhttp://channel.example.test/live.m3u8\n',
        ttl: const Duration(hours: 1),
      );
      now = now.add(const Duration(hours: 2));
      final LiveSourceManager manager = LiveSourceManager(
        persistentCache: cache,
      );

      final LiveLoadResult result = await manager.load(
        const TvBoxLive(name: 'L', url: url),
      );
      expect(result.fromCache, isTrue);
      expect(result.error, isNotNull);
      expect(result.playlist.channelCount, 1);
    },
  );

  test(
    'CachedCloudDriveProvider does not persist credentialed download headers',
    () async {
      final Directory dir = Directory.systemTemp.createTempSync('m3_p11_dl_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final TvBoxPersistentCache cache = TvBoxPersistentCache(root: dir);
      const CloudDriveShare share = CloudDriveShare(
        providerId: 'fake',
        shareId: 'share-1',
        url: 'https://pan.quark.cn/s/fixture',
        title: 'Fixture',
      );
      const CloudDriveFile file = CloudDriveFile(
        providerId: 'fake',
        id: 'file-1',
        name: 'episode.mp4',
        isDir: false,
        parentId: 'root',
      );

      final _DownloadOnlyProvider sensitive = _DownloadOnlyProvider(
        <String, String>{'Cookie': 'BDUSS=fixture-secret'},
        now: DateTime.now,
      );
      final CachedCloudDriveProvider sensitiveWrapper =
          CachedCloudDriveProvider(sensitive, cache);
      await sensitiveWrapper.resolveDownload(share, file);
      await sensitiveWrapper.resolveDownload(share, file);
      expect(sensitive.calls, 2);

      final _DownloadOnlyProvider safe = _DownloadOnlyProvider(<String, String>{
        'User-Agent': 'okhttp/3.15',
      }, now: DateTime.now);
      final CachedCloudDriveProvider safeWrapper = CachedCloudDriveProvider(
        safe,
        cache,
      );
      await safeWrapper.resolveDownload(share, file);
      await safeWrapper.resolveDownload(share, file);
      expect(safe.calls, 1);
    },
  );
}
