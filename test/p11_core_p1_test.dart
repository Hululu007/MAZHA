import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/catvod_repository.dart';
import 'package:m3_catvod/catvod/kernel_route.dart';
import 'package:m3_catvod/catvod/quark_pan.dart';
import 'package:m3_catvod/catvod/secure_store.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/tvbox/tvbox_config_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemoryStore implements SecureKeyValueStore {
  String? value;

  @override
  bool get isHardwareBacked => true;

  @override
  Future<void> delete(String key) async {
    value = null;
  }

  @override
  Future<String?> read(String key) async => value;

  @override
  Future<void> write(String key, String value) async {
    this.value = value;
  }
}

TvBoxConfig _config() => TvBoxConfig.fromJson(<String, dynamic>{
  'sites': <Map<String, dynamic>>[
    <String, dynamic>{
      'key': 'alpha',
      'name': 'Alpha',
      'type': 3,
      'api': 'csp_Alpha',
    },
  ],
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    QuarkCredential.debugResetForTest();
  });

  tearDown(() {
    QuarkCredential.debugResetForTest();
  });

  test('parse carries stale cache metadata instead of discarding it', () async {
    final MemoryConfigCacheStore cache = MemoryConfigCacheStore();
    await cache.write(
      ConfigSnapshot(
        url: 'https://example.test/tv.json',
        config: _config(),
        version: 'v1',
        fetchedAt: DateTime.utc(2026, 1, 1),
      ),
    );
    final TvBoxConfigRepository configRepo = TvBoxConfigRepository(
      cache: cache,
      fetcher: (Uri uri, Map<String, String> headers, Duration timeout) async {
        return ConfigFetchResponse(
          statusCode: 503,
          bytes: const <int>[],
          uri: uri,
        );
      },
    );
    final CatVodRepository repo = CatVodRepository(
      configRepository: configRepo,
      routeMode: RouteMode.off,
    );

    final ParsedConfig parsed = await repo.parse(
      'https://example.test/tv.json',
      verifyDependencies: true,
    );

    expect(parsed.config.sites.single.key, 'alpha');
    expect(parsed.fromCache, isTrue);
    expect(parsed.stale, isTrue);
    expect(parsed.error, isNotEmpty);
    expect(parsed.version, 'v1');
    expect(parsed.hasTrustWarning, isTrue);
  });

  test('parse forwards expected sha toward the config repository', () async {
    final MemoryConfigCacheStore cache = MemoryConfigCacheStore();
    await cache.write(
      ConfigSnapshot(
        url: 'https://example.test/tv.json',
        config: _config(),
        version: 'v1',
        fetchedAt: DateTime.utc(2026, 1, 1),
      ),
    );
    final String body = jsonEncode(_config().toJson());
    final TvBoxConfigRepository configRepo = TvBoxConfigRepository(
      cache: cache,
      fetcher: (Uri uri, Map<String, String> headers, Duration timeout) async {
        return ConfigFetchResponse(
          statusCode: 200,
          bytes: utf8.encode(body),
          uri: uri,
        );
      },
    );
    final CatVodRepository repo = CatVodRepository(
      configRepository: configRepo,
      routeMode: RouteMode.off,
    );

    final ParsedConfig parsed = await repo.parse(
      'https://example.test/tv.json',
      expectedSha256: '0' * 64,
    );

    // A mismatched pin must never be reported as fresh: the verified cache
    // snapshot is returned as stale with the checksum failure retained.
    expect(parsed.stale, isTrue);
    expect(parsed.error, contains('checksum'));
    expect(parsed.fromCache, isTrue);
  });

  test('closeSession releases session even when route mode is off', () async {
    final CatVodRepository repo = CatVodRepository(routeMode: RouteMode.off);
    expect(repo.sessionOpen, isTrue);
    await repo.closeSession('p11_test');
    expect(repo.sessionOpen, isFalse);
  });

  test(
    'Quark session probe keeps stored cookie on transient failures',
    () async {
      final _MemoryStore store = _MemoryStore()
        ..value = '__pus=kept; __puus=kept';
      QuarkCredential.debugStore = store;
      QuarkCredential.debugSessionProbe = (String cookie) async {
        throw StateError('offline');
      };

      await QuarkCredential.load();
      expect(QuarkCredential.isLoggedIn, isTrue);

      final bool ok = await QuarkCredential.validateSession();
      expect(ok, isTrue);
      expect(QuarkCredential.isLoggedIn, isTrue);
      expect(store.value, '__pus=kept; __puus=kept');
    },
  );

  test(
    'Quark session probe clears cookie only on explicit auth failure',
    () async {
      final _MemoryStore store = _MemoryStore()
        ..value = '__pus=expired; __puus=expired';
      QuarkCredential.debugStore = store;
      QuarkCredential.debugSessionProbe = (String cookie) async {
        return <String, dynamic>{'http': 401, 'code': '401'};
      };

      await QuarkCredential.load();
      final bool ok = await QuarkCredential.validateSession();
      expect(ok, isFalse);
      expect(QuarkCredential.isLoggedIn, isFalse);
      expect(store.value, isNull);
    },
  );

  test('Quark session probe classifier separates auth from transport', () {
    expect(
      QuarkCredential.isSessionProbeExplicitlyInvalid(<String, dynamic>{
        'http': 401,
        'code': '0',
      }),
      isTrue,
    );
    expect(
      QuarkCredential.isSessionProbeExplicitlyInvalid(<String, dynamic>{
        'http': 200,
        'code': '20002',
      }),
      isTrue,
    );
    expect(
      QuarkCredential.isSessionProbeExplicitlyInvalid(<String, dynamic>{
        'http': 503,
        'code': '500',
      }),
      isFalse,
    );
  });
}
