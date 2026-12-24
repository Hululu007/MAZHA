// P10-H H10: parser selection and JSON parser wire compatibility.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/tvbox/parse_engine.dart';
import 'package:m3_catvod/tvbox/tvbox_http_runtime.dart';
import 'package:m3_catvod/tvbox/tvbox_network_guard.dart';

void main() {
  group('ParseCompatibility', () {
    test('flag matching keeps wildcard parsers and exact player flags', () {
      const List<TvBoxParse> parsers = <TvBoxParse>[
        TvBoxParse(
          name: 'wild',
          type: 1,
          url: 'https://p1.example.test/',
          flag: <String>['*'],
        ),
        TvBoxParse(
          name: 'qq',
          type: 1,
          url: 'https://p2.example.test/',
          flag: <String>['qq', 'youku'],
        ),
        TvBoxParse(
          name: 'other',
          type: 1,
          url: 'https://p3.example.test/',
          flag: <String>['iqiyi'],
        ),
      ];
      expect(
        ParseEngine.selectParsers(parsers, 'qq').map((TvBoxParse p) => p.name),
        <String>['wild', 'qq'],
      );
      expect(
        ParseEngine.selectParsers(parsers, '').map((TvBoxParse p) => p.name),
        <String>['wild'],
      );
      expect(
        ParseEngine.selectParsers(
          parsers,
          'missing',
        ).map((TvBoxParse p) => p.name),
        <String>['wild'],
      );
    });

    test('JSON parse endpoint returns media URL and safe headers', () async {
      final HttpServer server = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      try {
        String? seenXParse;
        server.listen((HttpRequest request) async {
          seenXParse = request.headers.value('x-parse');
          request.response.headers.contentType = ContentType.json;
          request.response.write(
            jsonEncode(<String, dynamic>{
              'url': 'https://media.example.test/video/out.m3u8',
              'header': <String, String>{
                'Referer': 'https://media.example.test/',
              },
            }),
          );
          await request.response.close();
        });
        final ParseEngine engine = ParseEngine(
          client: TvBoxHttpClient(
            guard: const TvBoxNetworkGuard(allowPrivate: true),
          ),
        );
        final List<TvBoxParse> parsers = <TvBoxParse>[
          TvBoxParse(
            name: 'json-parse',
            type: 1,
            url: 'http://127.0.0.1:${server.port}/parse?url=',
            flag: const <String>['demo'],
            header: '{"X-Parse":"1"}',
          ),
        ];
        final ParsedMedia? media = await engine.parse(
          parsers: parsers,
          flag: 'demo',
          url: 'https://media.example.test/watch/1',
          header: const <String, String>{
            'Referer': 'https://site.example.test/',
          },
          timeoutMs: 5000,
        );
        expect(media, isNotNull);
        expect(media!.url, 'https://media.example.test/video/out.m3u8');
        expect(media.parser.name, 'json-parse');
        expect(media.header['Referer'], 'https://media.example.test/');
        expect(seenXParse, '1');
      } finally {
        await server.close(force: true);
      }
    });

    test(
      'invalid intermediate URL is rejected as ParseFailure.invalidUrl',
      () async {
        final ParseEngine engine = ParseEngine(
          client: TvBoxHttpClient(
            guard: const TvBoxNetworkGuard(allowPrivate: true),
          ),
        );
        const List<TvBoxParse> parsers = <TvBoxParse>[
          TvBoxParse(
            name: 'json-parse',
            type: 1,
            url: 'https://parse.example.test/',
            flag: <String>['*'],
          ),
        ];
        await expectLater(
          engine.parse(
            parsers: parsers,
            flag: 'demo',
            url: 'ftp://media.example.test/x',
            timeoutMs: 1000,
          ),
          throwsA(
            isA<ParseFailure>().having(
              (ParseFailure e) => e.kind,
              'kind',
              ParseFailureKind.invalidUrl,
            ),
          ),
        );
      },
    );
  });
}
