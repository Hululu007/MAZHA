// P10-H H10: DASH media detection and transport plan compatibility.
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/media_plan.dart';

void main() {
  group('DashCompatibility', () {
    test('mpd path and DASH MIME detect DASH and force rewrite proxy', () {
      final MediaTransportPlan byPath = MediaPlanBuilder.build(
        url: 'https://media.example.test/vod/manifest.mpd?token=abc',
        refresh: MediaRefreshSource.siteSource,
      );
      expect(byPath.kind, MediaKind.dash);
      expect(byPath.needsProxy, isTrue);
      expect(byPath.proxyReason, 'dash-rewrite');

      final MediaTransportPlan byMime = MediaPlanBuilder.build(
        url: 'https://media.example.test/play?id=1',
        mimeHint: 'application/dash+xml',
        refresh: MediaRefreshSource.siteSource,
      );
      expect(byMime.kind, MediaKind.dash);
      expect(byMime.needsProxy, isTrue);
    });

    test('unknown extension is not misclassified as DASH from a substring', () {
      final MediaTransportPlan plan = MediaPlanBuilder.build(
        url: 'https://media.example.test/video/mpd-sample.mp4',
        refresh: MediaRefreshSource.siteSource,
      );
      expect(plan.kind, MediaKind.directFile);
      expect(plan.needsProxy, isFalse);
    });
  });
}
