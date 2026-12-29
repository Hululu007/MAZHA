import 'package:flutter_test/flutter_test.dart';

import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/catvod/media_plan.dart';

void main() {
  group('P14-CLOSURE-R1 playerContent compatibility', () {
    test('parses FongMi pair-array url, JSON string header and format', () {
      final PlayerContent content = PlayerContent.fromJson({
        'parse': 0,
        'jx': 0,
        'url': [
          '1080P',
          'https://cdn.example.com/video/manifest.mpd?token=one',
          '720P',
          'https://cdn.example.com/video/manifest-720.mpd?token=two',
        ],
        'header': '{"Referer":"https://www.bilibili.com","User-Agent":"M3CatVod/1.0"}',
        'format': 'application/dash+xml',
      });

      expect(
        content.url,
        'https://cdn.example.com/video/manifest.mpd?token=one',
      );
      expect(content.header, {
        'Referer': 'https://www.bilibili.com',
        'User-Agent': 'M3CatVod/1.0',
      });
      expect(content.format, 'application/dash+xml');

      final MediaTransportPlan plan = MediaPlanBuilder.build(
        url: content.url,
        headers: content.header,
        refresh: MediaRefreshSource.siteSource,
        mimeHint: content.format,
      );
      expect(plan.kind, MediaKind.dash);
      expect(plan.needsProxy, isTrue);
      expect(plan.proxyReason, 'needs-headers');
    });

    test('parses Url object values with position', () {
      final PlayerContent content = PlayerContent.fromJson({
        'parse': 0,
        'url': {
          'values': [
            {'n': '1080P', 'v': 'https://cdn.example.com/first.mpd'},
            {'n': '720P', 'v': 'https://cdn.example.com/second.mpd'},
          ],
          'position': 1,
        },
      });

      expect(content.url, 'https://cdn.example.com/second.mpd');
    });

    test('does not stringify missing or malformed url values', () {
      expect(PlayerContent.fromJson({'parse': 0}).url, '');
      expect(
        PlayerContent.fromJson({
          'parse': 0,
          'url': ['only-label'],
        }).url,
        '',
      );
      expect(
        PlayerContent.fromJson({
          'parse': 0,
          'url': {'unexpected': true},
        }).url,
        '',
      );
      expect(PlayerContent.fromJson({'parse': 0, 'url': null}).url, '');
    });

    test('invalid header JSON stays empty while map headers still work', () {
      final PlayerContent invalid = PlayerContent.fromJson({
        'parse': 0,
        'url': 'https://cdn.example.com/a.mp4',
        'header': 'not json',
      });
      expect(invalid.header, isEmpty);

      final PlayerContent mapHeader = PlayerContent.fromJson({
        'parse': 0,
        'url': 'https://cdn.example.com/a.mp4',
        'header': {'Referer': 'https://a.example'},
      });
      expect(mapHeader.header, {'Referer': 'https://a.example'});
    });

    test('format and headers survive copy helpers', () {
      final PlayerContent base = PlayerContent.fromJson({
        'parse': 0,
        'url': ['1080P', 'https://cdn.example.com/a.mpd'],
        'header': '{"Referer":"https://a.example"}',
        'format': 'application/dash+xml',
      });

      final PlayerContent resolved = base.withResolvedUrl(
        'https://cdn.example.com/resolved.mpd',
      );
      expect(resolved.format, 'application/dash+xml');
      expect(resolved.header['Referer'], 'https://a.example');

      final PlayerContent proxied = base.withProxiedUrl(
        'http://127.0.0.1:9999/proxy?url=x',
      );
      expect(proxied.format, 'application/dash+xml');

      final PlayerContent withHeaders = base.withHeaders({
        'Origin': 'https://www.bilibili.com',
      });
      expect(withHeaders.format, 'application/dash+xml');
      expect(withHeaders.header['Origin'], 'https://www.bilibili.com');

      final MediaTransportPlan plan = MediaPlanBuilder.build(
        url: base.url,
        headers: base.header,
        refresh: MediaRefreshSource.siteSource,
        mimeHint: base.format,
      );
      final PlayerContent withTransport = base.withTransport(plan);
      expect(withTransport.format, 'application/dash+xml');
      expect(withTransport.transport, same(plan));
    });
  });
}
