// P10-H H10: EXT compatibility (inline JSON / data URL / base64 / relative URL).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/tvbox/spider_ext_resolver.dart';
import 'package:m3_catvod/tvbox/tvbox_http_runtime.dart';
import 'package:m3_catvod/tvbox/tvbox_network_guard.dart';

void main() {
  group('ExtCompatibility', () {
    test('inline JSON, data URL, base64:// and plain ext decode', () async {
      final SpiderExtResolver resolver = SpiderExtResolver();
      const TvBoxSite site = TvBoxSite(
        key: 'demo',
        name: 'Demo',
        type: 3,
        api: 'csp_DemoGuard',
      );

      final ResolvedSpiderExt inline = await resolver.resolve(
        site.withExt('{"a":1,"list":[1,2]}'),
      );
      expect(inline.map['a'], 1);
      expect(inline.fetched, isFalse);

      final String data =
          'data:application/json;base64,${base64Encode(utf8.encode('{"b":"x"}'))}';
      final ResolvedSpiderExt fromData = await resolver.resolve(
        site.withExt(data),
      );
      expect(fromData.map['b'], 'x');
      expect(fromData.fetched, isTrue);

      final String b64 = 'base64://${base64Encode(utf8.encode('[1,2,3]'))}';
      final ResolvedSpiderExt fromB64 = await resolver.resolve(
        site.withExt(b64),
      );
      expect(fromB64.value, isA<List<dynamic>>());
      expect((fromB64.value as List<dynamic>).length, 3);

      final ResolvedSpiderExt plain = await resolver.resolve(
        site.withExt('plain-ext-token'),
      );
      expect(plain.value, 'plain-ext-token');
      expect(plain.fetched, isFalse);
    });

    test('relative EXT resolves against the config URL and fetches through the guarded client', () async {
      final HttpServer server = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        0,
      );
      try {
        server.listen((HttpRequest request) async {
          if (request.uri.path == '/sub/ext.json') {
            request.response.headers.contentType = ContentType.json;
            request.response.write('{"token":"ok","nested":false}');
          } else {
            request.response.statusCode = HttpStatus.notFound;
          }
          await request.response.close();
        });
        final SpiderExtResolver resolver = SpiderExtResolver(
          client: TvBoxHttpClient(
            guard: const TvBoxNetworkGuard(allowPrivate: true),
          ),
        );
        const TvBoxSite site = TvBoxSite(
          key: 'demo',
          name: 'Demo',
          type: 3,
          api: 'csp_DemoGuard',
          ext: './sub/ext.json',
        );
        final String base = 'http://127.0.0.1:${server.port}/config.json';
        final ResolvedSpiderExt result = await resolver.resolve(
          site,
          configUrl: base,
        );
        expect(result.fetched, isTrue);
        expect(result.map['token'], 'ok');
        expect(
          result.sourceUrl,
          'http://127.0.0.1:${server.port}/sub/ext.json',
        );
        expect(
          result.dependencies,
          contains('http://127.0.0.1:${server.port}/sub/ext.json'),
        );
      } finally {
        await server.close(force: true);
      }
    });
  });
}
