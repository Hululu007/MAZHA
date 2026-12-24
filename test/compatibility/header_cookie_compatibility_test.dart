// P10-H H10: header parsing and site-scoped cookie isolation compatibility.
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/tvbox/tvbox_http_runtime.dart';

void main() {
  group('HeaderCookieCompatibility', () {
    test(
      'headerMapOf accepts JSON objects and legacy key:value ampersand form',
      () {
        final Map<String, String> jsonHeaders =
            TvBoxHttpSiteRuntime.headerMapOf(
              '{"User-Agent":"Demo/1.0","X-Token":"abc","Empty":""}',
            );
        expect(jsonHeaders['User-Agent'], 'Demo/1.0');
        expect(jsonHeaders['X-Token'], 'abc');
        expect(jsonHeaders.containsKey('Empty'), isFalse);

        final Map<String, String> legacy = TvBoxHttpSiteRuntime.headerMapOf(
          'User-Agent: Demo/2.0&Referer: https://site.example.test/',
        );
        expect(legacy['User-Agent'], 'Demo/2.0');
        expect(legacy['Referer'], 'https://site.example.test/');
        expect(TvBoxHttpSiteRuntime.headerMapOf(null), isEmpty);
        expect(TvBoxHttpSiteRuntime.headerMapOf('not a header'), isEmpty);
      },
    );

    test(
      'cookies stay isolated per site and honour domain/path/secure/expiry',
      () {
        final SiteCookieJar jar = SiteCookieJar();
        final Uri request = Uri.parse('https://a.example.com/path/video.m3u8');
        jar.absorb('siteA', request, <String>[
          'sid=one; Path=/; Secure',
          'sub=two; Domain=.example.com; Path=/path',
          'bad=three; Domain=evil.example.net; Path=/',
          'gone=four; Path=/; Max-Age=0',
        ]);
        final String headerA = jar.headerFor('siteA', request);
        expect(headerA, contains('sid=one'));
        expect(headerA, contains('sub=two'));
        expect(headerA, isNot(contains('bad=')));
        expect(headerA, isNot(contains('gone=')));
        expect(jar.headerFor('siteB', request), isEmpty);
        expect(
          jar.headerFor('siteA', Uri.parse('http://a.example.com/path/x')),
          isNot(contains('sid=')),
        );
        expect(
          jar.headerFor(
            'siteA',
            Uri.parse('https://a.example.com/pathology/x'),
          ),
          isNot(contains('sub=')),
        );
        expect(
          jar.headerFor('siteA', Uri.parse('https://b.example.com/path/x')),
          contains('sub=two'),
        );
        expect(
          jar.headerFor('siteA', Uri.parse('https://other.example.net/path/x')),
          isEmpty,
        );
      },
    );
  });
}
