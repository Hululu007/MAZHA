// P10-H H10: HTTP site API compatibility (JSON type 1 and XML type 0).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/tvbox/tvbox_http_runtime.dart';
import 'package:m3_catvod/tvbox/tvbox_network_guard.dart';

void main() {
  group('SiteApiCompatibility', () {
    late HttpServer server;
    late int port;

    setUpAll(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      port = server.port;
      server.listen((HttpRequest request) async {
        if (request.uri.path == '/api') {
          final String ac = request.uri.queryParameters['ac'] ?? '';
          request.response.headers.contentType = ContentType.json;
          if (ac == 'list') {
            request.response.write(
              jsonEncode(<String, dynamic>{
                'class': <Map<String, String>>[
                  <String, String>{'type_id': '1', 'type_name': 'movie'},
                ],
                'list': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'vod_id': 'vod-1',
                    'vod_name': 'Alpha Show',
                  },
                ],
              }),
            );
          } else if (ac == 'videolist' &&
              request.uri.queryParameters['wd'] == 'alpha') {
            request.response.write(
              jsonEncode(<String, dynamic>{
                'list': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'vod_id': 'vod-3',
                    'vod_name': 'Alpha Search',
                  },
                ],
              }),
            );
          } else if (ac == 'videolist') {
            request.response.write(
              jsonEncode(<String, dynamic>{
                'page': 1,
                'pagecount': 2,
                'limit': 1,
                'total': 2,
                'list': <Map<String, dynamic>>[
                  <String, dynamic>{'vod_id': 'vod-2', 'vod_name': 'Beta Show'},
                ],
              }),
            );
          } else {
            request.response.write(
              jsonEncode(<String, dynamic>{
                'list': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'vod_id': 'vod-1',
                    'vod_name': 'Alpha Show',
                    'vod_pic': 'https://img.example.test/p.jpg',
                    'vod_content': 'desc',
                    'vod_play_from': 'line',
                    'vod_play_url':
                        '第1集\$https://media.example.test/video/index.m3u8',
                  },
                ],
              }),
            );
          }
        } else if (request.uri.path == '/xml') {
          request.response.headers.contentType = ContentType(
            'application',
            'xml',
            charset: 'utf-8',
          );
          request.response.write(
            '<rss><class><ty id="1">movie</ty></class>'
            '<list page="1" pagecount="1">'
            '<video><id>xml-1</id><name>XML Show</name><note>HD</note>'
            '<year>2026</year><type>movie</type>'
            '<dd flag="xml">第1集\$https://media.example.test/x/index.m3u8</dd>'
            '</video></list></rss>',
          );
        } else {
          request.response.statusCode = HttpStatus.notFound;
        }
        await request.response.close();
      });
    });

    tearDownAll(() async {
      await server.close(force: true);
    });

    test(
      'JSON HTTP site home/category/search/detail/play and header propagation',
      () async {
        final TvBoxHttpSiteRuntime runtime = TvBoxHttpSiteRuntime(
          client: TvBoxHttpClient(
            guard: const TvBoxNetworkGuard(allowPrivate: true),
          ),
        );
        final TvBoxSite site = TvBoxSite(
          key: 'json',
          name: 'JSON',
          type: 1,
          api: 'http://127.0.0.1:$port/api',
          header: '{"X-Site":"yes"}',
          searchable: 1,
        );
        final HomeContent home = await runtime.home(site);
        expect(home.categories.single.typeName, 'movie');
        expect(home.list.single.vodName, 'Alpha Show');

        final CategoryContent category = await runtime.category(
          site,
          typeId: '1',
          page: 1,
        );
        expect(category.page, 1);
        expect(category.pageCount, 2);
        expect(category.total, 2);
        expect(category.list.single.vodName, 'Beta Show');

        final List<Vod> search = await runtime.search(site, 'alpha');
        expect(search.single.vodName, 'Alpha Search');

        final List<Vod> detail = await runtime.detail(site, 'vod-1');
        expect(detail.single.vodId, 'vod-1');
        expect(detail.single.vodPlayFrom, 'line');
        expect(
          detail.single.vodPlayUrl,
          contains('https://media.example.test/video/index.m3u8'),
        );

        final PlayerContent content = runtime.play(
          site,
          'https://media.example.test/video/index.m3u8',
        );
        expect(content.parse, 0);
        expect(content.url, 'https://media.example.test/video/index.m3u8');
        expect(content.header['X-Site'], 'yes');
      },
    );

    test(
      'XML HTTP site (type 0) parses classes, videos and play hand-off',
      () async {
        final TvBoxHttpSiteRuntime runtime = TvBoxHttpSiteRuntime(
          client: TvBoxHttpClient(
            guard: const TvBoxNetworkGuard(allowPrivate: true),
          ),
        );
        final TvBoxSite site = TvBoxSite(
          key: 'xml',
          name: 'XML',
          type: 0,
          api: 'http://127.0.0.1:$port/xml',
        );
        final HomeContent home = await runtime.home(site);
        expect(home.categories.single.typeName, 'movie');
        expect(home.list.single.vodName, 'XML Show');
        expect(home.list.single.vodPlayFrom, 'xml');
        expect(home.list.single.vodPlayUrl, contains('第1集\$'));

        final CategoryContent category = await runtime.category(
          site,
          typeId: '1',
        );
        expect(category.list.single.vodId, 'xml-1');
        final List<Vod> detail = await runtime.detail(site, 'xml-1');
        expect(detail.single.vodName, 'XML Show');
        final PlayerContent content = runtime.play(
          site,
          'https://media.example.test/x/index.m3u8',
        );
        expect(content.parse, 0);
        expect(content.header, isEmpty);
      },
    );
  });
}
