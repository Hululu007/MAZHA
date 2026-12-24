// P10-H H10: explicit media format hints consumed by the Media3 player facade.
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';

import 'package:m3_catvod/catvod/media_plan.dart';
import 'package:m3_catvod/ui/player/controller/player_facade.dart';

void main() {
  group('Media3Compatibility', () {
    test('explicit proxy routes produce HLS/DASH format hints and do not false-positive on arbitrary URLs', () {
      expect(
        videoFormatHintFor(
          'http://127.0.0.1:9978/proxy?do=m3u8&url=https%3A%2F%2Fmedia.example.test%2Findex.m3u8',
        ),
        VideoFormat.hls,
      );
      expect(
        videoFormatHintFor(
          'http://127.0.0.1:9978/proxy?do=mpd&url=https%3A%2F%2Fmedia.example.test%2Findex.mpd',
        ),
        VideoFormat.dash,
      );
      expect(
        isHlsSourceUrl('https://media.example.test/video/not-hls?x=m3u8'),
        isFalse,
      );
      expect(
        isHlsSourceUrl('https://media.example.test/video/master.m3u8/extra'),
        isFalse,
      );
      expect(
        isDashSourceUrl('https://media.example.test/video/manifest.mpd'),
        isTrue,
      );
    });

    test('explicit plan kind takes precedence over URL suffix', () {
      expect(
        videoFormatHintFor(
          'https://media.example.test/video/master.m3u8',
          mediaKind: MediaKind.directFile,
        ),
        isNull,
      );
      expect(
        videoFormatHintFor(
          'https://media.example.test/play?id=1',
          mediaKind: MediaKind.hls,
        ),
        VideoFormat.hls,
      );
      expect(
        videoFormatHintFor(
          'https://media.example.test/play?id=1',
          mediaKind: MediaKind.dash,
        ),
        VideoFormat.dash,
      );
    });
  });
}
