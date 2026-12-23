import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/tvbox/config_source_manager.dart';
import 'package:m3_catvod/tvbox/tvbox_config_repository.dart';
import 'package:m3_catvod/tvbox/tvbox_http_runtime.dart';
import 'package:m3_catvod/tvbox/tvbox_network_guard.dart';
import 'package:m3_catvod/tvbox/trusted_proxy_policy.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _configJson(String siteKey, {String extra = ''}) => jsonEncode(
  <String, dynamic>{
    'sites': <Map<String, dynamic>>[
      <String, dynamic>{
        'key': siteKey,
        'name': '源 $siteKey',
        'type': 3,
        'api': 'csp_Test',
      },
    ],
    if (extra.isNotEmpty) 'spider': extra,
  },
);

ConfigFetchResponse _ok(Uri uri, String body) => ConfigFetchResponse(
  statusCode: 200,
  bytes: utf8.encode(body),
  uri: uri,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('repository serializes concurrent refreshes and last writer wins', () async {
    int active = 0;
    int maxActive = 0;
    final Completer<ConfigFetchResponse> first = Completer<ConfigFetchResponse>();
    int calls = 0;
    final TvBoxConfigRepository repo = TvBoxConfigRepository(
      cache: MemoryConfigCacheStore(),
      fetcher: (Uri uri, Map<String, String> headers, Duration timeout) async {
        calls++;
        active++;
        if (active > maxActive) maxActive = active;
        try {
          if (calls == 1) return await first.future;
          return _ok(uri, _configJson('second'));
        } finally {
          active--;
        }
      },
    );
    final Future<ConfigLoadResult> a = repo.load(
      'https://example.test/config.json',
      force: true,
    );
    final Future<ConfigLoadResult> b = repo.load(
      'https://example.test/config.json',
      force: true,
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(calls, 1);
    expect(maxActive, 1);
    first.complete(_ok(Uri.parse('https://example.test/config.json'), _configJson('first')));
    final List<ConfigLoadResult> results = await Future.wait(<Future<ConfigLoadResult>>[a, b]);
    expect(calls, 2);
    expect(maxActive, 1);
    expect(results[0].snapshot.config.sites.single.key, 'first');
    expect(results[1].snapshot.config.sites.single.key, 'second');
    expect(repo.active?.config.sites.single.key, 'second');
  });

  test('repository pins raw SHA-256 and keeps old snapshot on mismatch', () async {
    bool fail = false;
    final TvBoxConfigRepository repo = TvBoxConfigRepository(
      cache: MemoryConfigCacheStore(),
      fetcher: (Uri uri, Map<String, String> headers, Duration timeout) async {
        if (fail) {
          return _ok(uri, _configJson('v2'));
        }
        return _ok(uri, _configJson('v1'));
      },
    );
    final String good = sha256.convert(utf8.encode(_configJson('v1'))).toString();
    final ConfigLoadResult loaded = await repo.load(
      'https://example.test/config.json',
      expectedSha256: good,
    );
    expect(loaded.stale, false);
    fail = true;
    final ConfigLoadResult stale = await repo.load(
      'https://example.test/config.json',
      force: true,
      expectedSha256: good,
    );
    expect(stale.stale, true);
    expect(stale.snapshot.config.sites.single.key, 'v1');
    expect(stale.error, contains('checksum'));
  });

  test('repository verifies declared JAR checksums before commit', () async {
    final List<int> jar = utf8.encode('fake-jar-bytes');
    final String md5Good = md5.convert(jar).toString();
    final String shaGood = sha256.convert(jar).toString();
    final HttpServer server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() async => server.close(force: true));
    server.listen((HttpRequest req) async {
      req.response.statusCode = 200;
      req.response.add(jar);
      await req.response.close();
    });
    final String base = 'http://127.0.0.1:${server.port}';
    final String spiderGood = '$base/spider.jar;md5;$md5Good;sha256;$shaGood';
    final String spiderBad = '$base/spider.jar;md5;00000000000000000000000000000000;sha256;$shaGood';
    String spider = spiderGood;
    final TvBoxConfigRepository repo = TvBoxConfigRepository(
      client: TvBoxHttpClient(guard: const TvBoxNetworkGuard(allowPrivate: true)),
      cache: MemoryConfigCacheStore(),
      fetcher: (Uri uri, Map<String, String> headers, Duration timeout) async =>
          _ok(uri, _configJson('k', extra: spider)),
    );
    final ConfigLoadResult good = await repo.load(
      'https://example.test/config.json',
      verifyDependencies: true,
    );
    expect(good.snapshot.dependencies.single.kind, 'spider-jar');
    spider = spiderBad;
    final ConfigLoadResult stale = await repo.load(
      'https://example.test/config.json',
      force: true,
      verifyDependencies: true,
    );
    expect(stale.stale, true);
    expect(stale.error, contains('dependency'));
    expect(stale.snapshot.config.spider, spiderGood);
  });

  test('manager persists primary/backup and validates entries', () async {
    const ConfigSourceStore store = ConfigSourceStore();
    final ConfigSourceManager manager = ConfigSourceManager(
      repository: TvBoxConfigRepository(cache: MemoryConfigCacheStore()),
      store: store,
    );
    final List<ConfigSourceEntry> boot = await manager.loadSources(
      activeUrl: 'https://example.test/primary.json',
    );
    expect(boot.single.role, ConfigSourceRole.primary);
    await manager.saveSources(<ConfigSourceEntry>[
      ...boot,
      const ConfigSourceEntry(
        id: 'backup',
        name: '备用',
        url: 'https://example.test/backup.json',
        role: ConfigSourceRole.backup,
        priority: 10,
      ),
    ]);
    expect((await store.readSources()).length, 2);
    expect(
      () => manager.saveSources(<ConfigSourceEntry>[
        const ConfigSourceEntry(
          id: 'bad',
          name: 'bad',
          url: 'ftp://example.test/x',
          role: ConfigSourceRole.mirror,
        ),
      ]),
      throwsA(isA<ConfigLoadException>()),
    );
  });

  test('manager connection diagnostic follows redirects and redacts query', () async {
    final HttpServer server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() async => server.close(force: true));
    server.listen((HttpRequest req) async {
      if (req.uri.path == '/start') {
        req.response.statusCode = 302;
        req.response.headers.set('location', '/config.json?t=abc');
      } else {
        req.response.statusCode = 200;
        req.response.headers.set('content-type', 'application/json; charset=utf-8');
        req.response.headers.set('etag', '"v1"');
        req.response.write(_configJson('cfg'));
      }
      await req.response.close();
    });
    final TvBoxConfigRepository repo = TvBoxConfigRepository(
      cache: MemoryConfigCacheStore(),
      fetcher: (Uri uri, Map<String, String> headers, Duration timeout) async =>
          _ok(uri, _configJson('cfg')),
    );
    final ConfigSourceManager manager = ConfigSourceManager(
      repository: repo,
      guard: const TvBoxNetworkGuard(allowPrivate: true),
    );
    final ConfigSourceEntry entry = ConfigSourceEntry(
      id: 'local',
      name: 'local',
      url: 'http://127.0.0.1:${server.port}/start?token=secret',
      role: ConfigSourceRole.primary,
    );
    final ConfigConnectionDiagnostic diagnostic = await manager.testSource(entry);
    expect(diagnostic.ok, isTrue);
    expect(diagnostic.httpStatus, 200);
    expect(diagnostic.jsonValid, isTrue);
    expect(diagnostic.redirects.length, 2);
    expect(diagnostic.dnsAddresses, contains('127.0.0.1'));
    expect(diagnostic.url, contains('token=***'));
    expect(diagnostic.url, isNot(contains('secret')));
    expect(diagnostic.configVersion, isNotEmpty);
    expect(diagnostic.contentType, contains('application/json'));
  });

  test('manager diagnostic fails closed on fake-IP without trusted rule', () async {
    final ConfigSourceManager manager = ConfigSourceManager(
      repository: TvBoxConfigRepository(cache: MemoryConfigCacheStore()),
      guard: TvBoxNetworkGuard(
        allowPrivate: false,
        lookup: (String host) async => <InternetAddress>[
          InternetAddress('198.18.0.6'),
        ],
      ),
    );
    final ConfigConnectionDiagnostic diagnostic = await manager.testSource(
      const ConfigSourceEntry(
        id: 'fake',
        name: 'fake',
        url: 'https://raw.example/config.json',
        role: ConfigSourceRole.primary,
      ),
    );
    expect(diagnostic.ok, isFalse);
    expect(diagnostic.errorStage, 'security');
    expect(diagnostic.errorClass, 'blocked_address');
    expect(diagnostic.dnsAddresses, contains('198.18.0.6'));
    expect(diagnostic.httpStatus, isNull);
  });

  test('manager fails over to backup and persists statuses', () async {
    final ConfigSourceManager manager = ConfigSourceManager(
      repository: TvBoxConfigRepository(
        cache: MemoryConfigCacheStore(),
        fetcher: (Uri uri, Map<String, String> headers, Duration timeout) async {
          if (uri.host == 'bad.example') {
            throw const SocketException('primary down');
          }
          return _ok(uri, _configJson('backup-site'));
        },
      ),
    );
    await manager.saveSources(<ConfigSourceEntry>[
      const ConfigSourceEntry(
        id: 'p',
        name: '主',
        url: 'https://bad.example/config.json',
        role: ConfigSourceRole.primary,
        priority: 0,
      ),
      const ConfigSourceEntry(
        id: 'b',
        name: '备',
        url: 'https://good.example/config.json',
        role: ConfigSourceRole.backup,
        priority: 1,
      ),
    ]);
    final ConfigRefreshOutcome outcome = await manager.refresh(force: true);
    expect(outcome.entry.id, 'b');
    expect(outcome.snapshot.config.sites.single.key, 'backup-site');
    expect(outcome.triedUrls.length, 2);
    final Map<String, ConfigSourceStatus> statuses = await manager.readStatuses();
    expect(statuses['https://bad.example/config.json']?.lastError, isNotEmpty);
    expect(statuses['https://good.example/config.json']?.ok, isTrue);
  });

  test('stale snapshot retained and rollback returns previous version', () async {
    int calls = 0;
    final TvBoxConfigRepository repo = TvBoxConfigRepository(
      cache: MemoryConfigCacheStore(),
      fetcher: (Uri uri, Map<String, String> headers, Duration timeout) async {
        calls++;
        if (calls == 1) return _ok(uri, _configJson('v1'));
        if (calls == 2) return _ok(uri, _configJson('v2'));
        throw const SocketException('offline');
      },
    );
    final ConfigSourceManager manager = ConfigSourceManager(repository: repo);
    await manager.saveSources(const <ConfigSourceEntry>[
      ConfigSourceEntry(
        id: 'p',
        name: '主',
        url: 'https://example.test/config.json',
        role: ConfigSourceRole.primary,
      ),
    ]);
    expect((await manager.refresh(force: true)).snapshot.config.sites.single.key, 'v1');
    expect((await manager.refresh(force: true)).snapshot.config.sites.single.key, 'v2');
    final ConfigRefreshOutcome stale = await manager.refresh(force: true);
    expect(stale.stale, isTrue);
    expect(stale.snapshot.config.sites.single.key, 'v2');
    final ConfigSnapshot? rolled = await manager.rollback('https://example.test/config.json');
    expect(rolled?.config.sites.single.key, 'v1');
  });

  test('auto refresher waits for recovery then refreshes once online', () async {
    int calls = 0;
    bool online = false;
    final TvBoxConfigRepository repo = TvBoxConfigRepository(
      cache: MemoryConfigCacheStore(),
      fetcher: (Uri uri, Map<String, String> headers, Duration timeout) async {
        calls++;
        return _ok(uri, _configJson('auto'));
      },
    );
    final ConfigSourceManager manager = ConfigSourceManager(repository: repo);
    await manager.saveSources(const <ConfigSourceEntry>[
      ConfigSourceEntry(
        id: 'p',
        name: '主',
        url: 'https://example.test/config.json',
        role: ConfigSourceRole.primary,
      ),
    ]);
    final ConfigSourceAutoRefresher refresher = ConfigSourceAutoRefresher(
      manager,
      interval: const Duration(hours: 1),
      onlineProbe: (String host) async => online,
    );
    await refresher.tick();
    expect(calls, 0);
    expect(refresher.lastOutcome, 'offline');
    online = true;
    await refresher.tick();
    expect(calls, 1);
    expect(refresher.lastOutcome, 'ok');
  });
}
