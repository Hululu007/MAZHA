// P10-H H10: persistent cache checksum / expiry / account-scope compatibility.
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/tvbox/tvbox_persistent_cache.dart';

void main() {
  group('CacheRecoveryCompatibility', () {
    test('cache entries validate checksum, expiry and metadata on restore', () {
      final DateTime now = DateTime.utc(2026, 1, 1, 12);
      const String value = '{"sites":[]}';
      final TvBoxCacheEntry entry = TvBoxCacheEntry(
        namespace: TvBoxCacheNamespaces.config,
        key: 'https://config.example.test/tv.json',
        scope: 'default',
        value: value,
        sha256: TvBoxPersistentCache.sha256Hex(value),
        createdAt: now,
        expiresAt: now.add(const Duration(minutes: 30)),
        etag: 'W/"rev-1"',
        lastModified: 'Thu, 01 Jan 2026 12:00:00 GMT',
      );
      final Map<String, Object?> json = entry.toJson();
      final TvBoxCacheEntry restored = TvBoxCacheEntry.fromJson(json)!;
      expect(restored.value, value);
      expect(restored.etag, 'W/"rev-1"');
      expect(restored.lastModified, 'Thu, 01 Jan 2026 12:00:00 GMT');
      expect(restored.isFresh(now.add(const Duration(minutes: 1))), isTrue);
      expect(restored.isFresh(now.add(const Duration(minutes: 30))), isFalse);

      json['value'] = '{"sites":[{"key":"tampered"}]}';
      expect(TvBoxCacheEntry.fromJson(json), isNull);
    });

    test('namespace defaults mark account-bound data and configured TTLs', () {
      expect(
        TvBoxCacheNamespaces.requiresAccountScope(
          TvBoxCacheNamespaces.cloudMetadata,
        ),
        isTrue,
      );
      expect(
        TvBoxCacheNamespaces.requiresAccountScope(
          TvBoxCacheNamespaces.shareList,
        ),
        isTrue,
      );
      expect(
        TvBoxCacheNamespaces.requiresAccountScope(TvBoxCacheNamespaces.ext),
        isFalse,
      );
      expect(
        TvBoxCacheNamespaces.ttlFor(TvBoxCacheNamespaces.config),
        const Duration(minutes: 30),
      );
      expect(
        TvBoxCacheNamespaces.ttlFor(TvBoxCacheNamespaces.jarMetadata),
        const Duration(hours: 24),
      );
      expect(
        TvBoxCacheNamespaces.all,
        containsAll(<String>[
          TvBoxCacheNamespaces.config,
          TvBoxCacheNamespaces.ext,
          TvBoxCacheNamespaces.js,
          TvBoxCacheNamespaces.playbackUrl,
        ]),
      );
    });
  });
}
