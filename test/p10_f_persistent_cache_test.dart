import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/js/js_script_cache.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/tvbox/live_source_manager.dart';
import 'package:m3_catvod/tvbox/spider_ext_resolver.dart';
import 'package:m3_catvod/tvbox/tvbox_http_runtime.dart';
import 'package:m3_catvod/tvbox/tvbox_network_guard.dart';
import 'package:m3_catvod/tvbox/tvbox_persistent_cache.dart';

class _ScriptFetcher implements JsScriptFetcher {
  _ScriptFetcher(this.body);

  final String body;
  int calls = 0;
  bool fail = false;

  @override
  Future<String> get(String url, int timeoutSeconds) async {
    calls++;
    if (fail) throw StateError('offline');
    return body;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    // Flutter's test harness installs an HttpOverrides that returns 400 for
    // every request. Real loopback servers in these tests need the real client.
    HttpOverrides.global = null;
  });

  Future<Directory> tempDir() async {
    final Directory dir = await Directory.systemTemp.createTemp('m3cache_');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    return dir;
  }

  test('writes, verifies SHA-256, reloads across cache instances', () async {
    final Directory dir = await tempDir();
    final TvBoxPersistentCache first = TvBoxPersistentCache(root: dir);
    await first.write(
      TvBoxCacheNamespaces.ext,
      'https://example.test/ext.json',
      '{"source":"disk"}',
    );
    final TvBoxPersistentCache second = TvBoxPersistentCache(root: dir);
    final TvBoxCacheRead? read = await second.read(
      TvBoxCacheNamespaces.ext,
      'https://example.test/ext.json',
    );
    expect(read, isNotNull);
    expect(read!.fresh, isTrue);
    expect(read.entry.value, '{"source":"disk"}');
    expect(
      read.entry.sha256,
      TvBoxPersistentCache.sha256Hex('{"source":"disk"}'),
    );

    // Tampering with the bytes without updating the digest must be rejected.
    final String id = TvBoxPersistentCache.entryId(
      TvBoxCacheNamespaces.ext,
      'https://example.test/ext.json',
      'default',
    );
    final File file = File('${dir.path}${Platform.pathSeparator}$id.json');
    final Map<String, dynamic> json =
        (jsonDecode(await file.readAsString()) as Map).cast<String, dynamic>();
    json['value'] = '{"source":"tampered"}';
    await file.writeAsString(jsonEncode(json), flush: true);
    expect(
      await second.read(
        TvBoxCacheNamespaces.ext,
        'https://example.test/ext.json',
      ),
      isNull,
    );
  });

  test(
    'expired entries become stale and account namespaces require scope',
    () async {
      final Directory dir = await tempDir();
      DateTime now = DateTime.utc(2026, 1, 1);
      final TvBoxPersistentCache cache = TvBoxPersistentCache(
        root: dir,
        clock: () => now,
      );
      await expectLater(
        cache.read(TvBoxCacheNamespaces.cloudMetadata, 'file:1'),
        throwsArgumentError,
      );
      await cache.write(
        TvBoxCacheNamespaces.cloudMetadata,
        'file:1',
        '{"name":"alice-video"}',
        scope: 'quark:alice',
        ttl: const Duration(seconds: 60),
      );
      await cache.write(
        TvBoxCacheNamespaces.cloudMetadata,
        'file:1',
        '{"name":"bob-video"}',
        scope: 'quark:bob',
      );
      now = now.add(const Duration(seconds: 61));
      final TvBoxCacheRead? stale = await cache.read(
        TvBoxCacheNamespaces.cloudMetadata,
        'file:1',
        scope: 'quark:alice',
      );
      expect(stale, isNotNull);
      expect(stale!.fresh, isFalse);
      expect(stale.entry.value, contains('alice-video'));
      expect(
        await cache.read(
          TvBoxCacheNamespaces.cloudMetadata,
          'file:1',
          scope: 'quark:alice',
          allowExpired: false,
        ),
        isNull,
      );
      final TvBoxCacheRead? bob = await cache.read(
        TvBoxCacheNamespaces.cloudMetadata,
        'file:1',
        scope: 'quark:bob',
      );
      expect(bob!.fresh, isTrue);
      expect(bob.entry.value, contains('bob-video'));
    },
  );

  test('getOrFetch dedupes concurrent reads and honors 304 refresh', () async {
    final Directory dir = await tempDir();
    DateTime now = DateTime.utc(2026, 1, 1);
    final TvBoxPersistentCache cache = TvBoxPersistentCache(
      root: dir,
      clock: () => now,
    );
    int calls = 0;
    Future<TvBoxCacheFetchResult> fetch(TvBoxCacheEntry? cached) async {
      calls++;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      return const TvBoxCacheFetchResult(body: 'v1', etag: 'e1');
    }

    final List<TvBoxCacheRead?> both = await Future.wait(
      <Future<TvBoxCacheRead?>>[
        cache.getOrFetch(
          namespace: TvBoxCacheNamespaces.ext,
          key: 'k',
          fetch: fetch,
        ),
        cache.getOrFetch(
          namespace: TvBoxCacheNamespaces.ext,
          key: 'k',
          fetch: fetch,
        ),
      ],
    );
    expect(calls, 1);
    expect(both[0]!.entry.value, 'v1');
    expect(both[1]!.entry.value, 'v1');

    final TvBoxCacheRead? hit = await cache.getOrFetch(
      namespace: TvBoxCacheNamespaces.ext,
      key: 'k',
      fetch: fetch,
    );
    expect(calls, 1);
    expect(hit!.fresh, isTrue);

    now = now.add(const Duration(minutes: 6));
    String? seenEtag;
    final TvBoxCacheRead? refreshed = await cache.getOrFetch(
      namespace: TvBoxCacheNamespaces.ext,
      key: 'k',
      fetch: (TvBoxCacheEntry? cached) async {
        calls++;
        seenEtag = cached?.etag;
        return const TvBoxCacheFetchResult(etag: 'e2');
      },
    );
    expect(calls, 2);
    expect(seenEtag, 'e1');
    expect(refreshed!.fresh, isTrue);
    expect(refreshed.entry.value, 'v1');
    expect(refreshed.entry.etag, 'e2');
  });

  test('network failure serves stale, backs off, and recovers', () async {
    final Directory dir = await tempDir();
    DateTime now = DateTime.utc(2026, 1, 1);
    final TvBoxPersistentCache cache = TvBoxPersistentCache(
      root: dir,
      clock: () => now,
    );
    await cache.write(
      TvBoxCacheNamespaces.lives,
      'k',
      'old',
      ttl: const Duration(seconds: 1),
    );
    now = now.add(const Duration(seconds: 2));
    int calls = 0;
    Future<TvBoxCacheFetchResult> fail(TvBoxCacheEntry? cached) async {
      calls++;
      throw StateError('offline');
    }

    final TvBoxCacheRead? first = await cache.getOrFetch(
      namespace: TvBoxCacheNamespaces.lives,
      key: 'k',
      fetch: fail,
    );
    expect(first!.staleFallback, isTrue);
    expect(first.entry.value, 'old');
    expect(first.lastError, contains('offline'));
    expect(calls, 1);

    final TvBoxCacheRead? duringBackoff = await cache.getOrFetch(
      namespace: TvBoxCacheNamespaces.lives,
      key: 'k',
      fetch: fail,
    );
    expect(duringBackoff!.staleFallback, isTrue);
    expect(calls, 1, reason: '30s backoff must not hammer a failing upstream');

    now = now.add(const Duration(seconds: 31));
    await cache.getOrFetch(
      namespace: TvBoxCacheNamespaces.lives,
      key: 'k',
      fetch: fail,
    );
    expect(calls, 2);

    // The second failure doubles the backoff; an explicit force refresh can
    // still recover immediately.
    final TvBoxCacheRead? recovered = await cache.getOrFetch(
      namespace: TvBoxCacheNamespaces.lives,
      key: 'k',
      force: true,
      fetch: (TvBoxCacheEntry? cached) async {
        calls++;
        return const TvBoxCacheFetchResult(body: 'new');
      },
    );
    expect(calls, 3);
    expect(recovered!.entry.value, 'new');
    expect(recovered.fresh, isTrue);
    expect(cache.diagnostics().staleFallbacks, greaterThanOrEqualTo(2));
  });

  test('rejects an older writer and evicts the oldest entries', () async {
    final Directory dir = await tempDir();
    DateTime now = DateTime.utc(2026, 1, 1);
    final TvBoxPersistentCache cache = TvBoxPersistentCache(
      root: dir,
      maxEntries: 2,
      clock: () => now,
    );
    await cache.write(TvBoxCacheNamespaces.ext, 'k', 'new', sourceVersion: now);
    now = now.add(const Duration(seconds: 1));
    final TvBoxCacheRead older = await cache.write(
      TvBoxCacheNamespaces.ext,
      'k',
      'old',
      sourceVersion: now.subtract(const Duration(minutes: 5)),
    );
    expect(older.entry.value, 'new');
    final TvBoxCacheRead forced = await cache.write(
      TvBoxCacheNamespaces.ext,
      'k',
      'forced',
      sourceVersion: now.subtract(const Duration(minutes: 5)),
      force: true,
    );
    expect(forced.entry.value, 'forced');

    now = now.add(const Duration(seconds: 1));
    await cache.write(TvBoxCacheNamespaces.ext, 'k2', 'two');
    now = now.add(const Duration(seconds: 1));
    await cache.write(TvBoxCacheNamespaces.ext, 'k3', 'three');
    final List<TvBoxCacheEntry> entries = await cache.entries();
    expect(entries.length, lessThanOrEqualTo(2));
    expect(entries.any((TvBoxCacheEntry e) => e.key == 'k3'), isTrue);
    expect(entries.any((TvBoxCacheEntry e) => e.key == 'k'), isFalse);
  });

  test(
    'ext resolver persists HTTP ext and serves stale when offline',
    () async {
      final Directory dir = await tempDir();
      DateTime now = DateTime.utc(2026, 1, 1);
      final TvBoxPersistentCache cache = TvBoxPersistentCache(
        root: dir,
        clock: () => now,
      );
      int hits = 0;
      final HttpServer server = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      server.listen((HttpRequest request) async {
        if (request.uri.path == '/ext.json') {
          hits++;
          request.response.headers.contentType = ContentType.json;
          request.response.write('{"source":"v1"}');
        } else {
          request.response.statusCode = 404;
        }
        await request.response.close();
      });
      final int port = server.port;
      SpiderExtResolver resolver() => SpiderExtResolver(
        client: TvBoxHttpClient(
          guard: const TvBoxNetworkGuard(allowPrivate: true),
        ),
        persistentCache: cache,
      );
      const TvBoxSite site = TvBoxSite(key: 's', name: 'S', type: 3);
      final ResolvedSpiderExt first = await resolver().resolve(
        site.withExt('http://127.0.0.1:$port/ext.json'),
        configUrl: 'http://127.0.0.1:$port/tv.json',
      );
      expect(first.map['source'], 'v1');
      expect(hits, 1);

      await server.close(force: true);
      now = now.add(const Duration(minutes: 6));
      final ResolvedSpiderExt stale = await resolver().resolve(
        site.withExt('http://127.0.0.1:$port/ext.json'),
        configUrl: 'http://127.0.0.1:$port/tv.json',
      );
      expect(stale.map['source'], 'v1');
      expect(
        hits,
        1,
        reason: 'stale disk data is served after network failure',
      );
    },
  );

  test(
    'live playlist and EPG persist, reload, and fall back when offline',
    () async {
      final Directory dir = await tempDir();
      DateTime now = DateTime.utc(2026, 1, 1);
      final TvBoxPersistentCache cache = TvBoxPersistentCache(
        root: dir,
        clock: () => now,
      );
      int liveHits = 0;
      int epgHits = 0;
      final HttpServer server = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      final int port = server.port;
      server.listen((HttpRequest request) async {
        if (request.uri.path == '/live.m3u') {
          liveHits++;
          request.response.write(
            '#EXTM3U\n'
            '#EXTINF:-1 tvg-id="c1" group-title="Test",CCTV1\n'
            'http://127.0.0.1:$port/live.ts\n',
          );
        } else if (request.uri.path == '/epg.xml') {
          epgHits++;
          request.response.write(
            '<tv>'
            '<channel id="c1"><display-name>CCTV1</display-name></channel>'
            '<programme channel="c1" start="20260101080000 +0000" '
            'stop="20260101090000 +0000"><title>Morning</title></programme>'
            '</tv>',
          );
        } else {
          request.response.statusCode = 404;
        }
        await request.response.close();
      });
      TvBoxLive live() => TvBoxLive(
        name: 'Cache Live',
        url: 'http://127.0.0.1:$port/live.m3u',
        epg: 'http://127.0.0.1:$port/epg.xml',
      );
      LiveSourceManager manager() => LiveSourceManager(
        client: TvBoxHttpClient(
          guard: const TvBoxNetworkGuard(allowPrivate: true),
        ),
        persistentCache: cache,
      );

      final LiveLoadResult first = await manager().load(live());
      expect(first.playlist.channelCount, 1);
      expect(first.epg.isEmpty, isFalse);
      expect(liveHits, 1);
      expect(epgHits, 1);

      final LiveLoadResult second = await manager().load(live());
      expect(second.fromCache, isTrue);
      expect(second.playlist.channelCount, 1);
      expect(second.epg.isEmpty, isFalse);
      expect(liveHits, 1);
      expect(epgHits, 1);

      await server.close(force: true);
      now = now.add(const Duration(hours: 7));
      final LiveSourceManager offline = manager();
      final LiveLoadResult stale = await offline.load(live(), force: true);
      expect(stale.fromCache, isTrue);
      expect(stale.playlist.channelCount, 1);
      expect(stale.epg.isEmpty, isFalse);
      expect(liveHits, 1);
      expect(epgHits, 1);
    },
  );

  test(
    'JS script cache persists to the shared cache and falls back to stale',
    () async {
      final Directory dir = await tempDir();
      DateTime now = DateTime.utc(2026, 12, 24, 8);
      final TvBoxPersistentCache cache = TvBoxPersistentCache(
        root: dir,
        clock: () => now,
      );
      final _ScriptFetcher fetcher = _ScriptFetcher('var a = 1;');
      JsScriptCache scriptCache() => JsScriptCache(
        fetcher: fetcher,
        cacheDir: dir,
        clock: () => now,
        persistentCache: cache,
      );

      expect(
        await scriptCache().load('https://example.test/spider.js'),
        'var a = 1;',
      );
      expect(fetcher.calls, 1);

      expect(
        await scriptCache().load('https://example.test/spider.js'),
        'var a = 1;',
      );
      expect(fetcher.calls, 1);

      now = now.add(const Duration(hours: 7));
      fetcher.fail = true;
      expect(
        await scriptCache().load('https://example.test/spider.js'),
        'var a = 1;',
      );
      expect(fetcher.calls, 2);

      await dir.delete(recursive: true);
    },
  );
}
