// P10-H H10: HLS media detection and transport plan compatibility.
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/media_plan.dart';

void main() {
  group('HlsCompatibility', () {
    test('m3u8 paths, MIME hints and query format detect HLS and force rewrite proxy', () {
      final MediaTransportPlan byPath = MediaPlanBuilder.build(
        url: 'https://media.example.test/vod/master.m3u8?token=abc',
        refresh: MediaRefreshSource.siteSource,
      );
      expect(byPath.kind, MediaKind.hls);
      expect(byPath.needsProxy, isTrue);
      expect(byPath.proxyReason, 'hls-rewrite');

      final MediaTransportPlan byMime = MediaPlanBuilder.build(
        url: 'https://media.example.test/play?id=1',
        mimeHint: 'application/vnd.apple.mpegurl',
        refresh: MediaRefreshSource.siteSource,
      );
      expect(byMime.kind, MediaKind.hls);
      expect(byMime.needsProxy, isTrue);

      final MediaTransportPlan byQuery = MediaPlanBuilder.build(
        url: 'https://media.example.test/play?id=1&format=m3u8',
        refresh: MediaRefreshSource.siteSource,
      );
      expect(byQuery.kind, MediaKind.hls);
    });

    test('upper-case m3u8 suffix and variant playlist query remain HLS', () {
      final MediaTransportPlan plan = MediaPlanBuilder.build(
        url: 'https://media.example.test/video/INDEX.M3U8?sign=x&t=1',
        refresh: MediaRefreshSource.siteSource,
      );
      expect(plan.kind, MediaKind.hls);
      expect(plan.needsProxy, isTrue);
    });
  });
}
