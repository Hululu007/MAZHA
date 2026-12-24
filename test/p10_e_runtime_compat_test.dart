import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/catvod_api.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/catvod/catvod_repository.dart';
import 'package:m3_catvod/catvod/live/epg_parser.dart';
import 'package:m3_catvod/catvod/live/live_parser.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/tvbox/live_source_manager.dart';
import 'package:m3_catvod/tvbox/parse_engine.dart';
import 'package:m3_catvod/tvbox/site_registry.dart';
import 'package:m3_catvod/tvbox/spider_ext_resolver.dart';
import 'package:m3_catvod/tvbox/tvbox_config_repository.dart';
import 'package:m3_catvod/tvbox/tvbox_http_runtime.dart';
import 'package:m3_catvod/tvbox/tvbox_network_guard.dart';

void main() {
  group('TvBoxNetworkGuard', () {
    const TvBoxNetworkGuard guard = TvBoxNetworkGuard();

    test('rejects loopback, private, mapped IPv6 and userinfo', () async {
      for (final String url in <String>[
        'http://127.0.0.1/',
        'http://10.0.0.1/',
        'http://169.254.169.254/latest/meta-data/',
        'http://[::1]/',
        'http://[::ffff:127.0.0.1]/',
        'http://[fc00::1]/',
        'http://localhost/',
        'ftp://example.com/a',
        'http://user:pass@example.com/',
        'http:///missing-host',
      ]) {
        await expectLater(
          guard.check(Uri.parse(url)),
          throwsA(isA<FormatException>()),
          reason: url,
        );
      }
    });

    test('test-only allowPrivate opens loopback for fixtures', () async {
      const TvBoxNetworkGuard permissive = TvBoxNetworkGuard(
        allowPrivate: true,
      );
      await permissive.check(Uri.parse('http://127.0.0.1:8765/config.json'));
      await permissive.check(Uri.parse('https://example.com/a'));
    });
  });

  group('SiteCookieJar', () {
    test('isolates sites, honours domain, path, secure and expiry', () {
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
        jar.headerFor('siteA', Uri.parse('https://a.example.com/pathology/x')),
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
    });
  });

  group('LIVE runtime with local fixtures', () {
    late HttpServer server;
    late int port;

    setUpAll(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      port = server.port;
      server.listen((HttpRequest request) async {
        final String path = request.uri.path;
        if (path == '/api') {
          final String ac = request.uri.queryParameters['ac'] ?? '';
          final String wd = request.uri.queryParameters['wd'] ?? '';
          if (ac == 'list') {
            request.response.headers.contentType = ContentType(
              'application',
              'json',
            );
            request.response.write(
              jsonEncode(<String, dynamic>{
                'class': <Map<String, String>>[
                  <String, String>{'type_id': '1', 'type_name': 'movie'},
                ],
                'list': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'vod_id': '100',
                    'vod_name': 'Manchester',
                    'vod_remarks': 'HD',
                  },
                ],
              }),
            );
          } else if (ac == 'videolist' && wd == '曼彻斯特') {
            request.response.headers.contentType = ContentType(
              'application',
              'json',
            );
            request.response.write(
              jsonEncode(<String, dynamic>{
                'page': '1',
                'pagecount': '2',
                'limit': '20',
                'total': '21',
                'list': <Map<String, dynamic>>[
                  <String, dynamic>{'vod_id': '100', 'vod_name': 'Manchester'},
                ],
              }),
            );
          } else if (ac == 'detail') {
            request.response.headers.contentType = ContentType(
              'application',
              'json',
            );
            request.response.write(
              jsonEncode(<String, dynamic>{
                'list': <Map<String, dynamic>>[
                  <String, dynamic>{'vod_id': '100', 'vod_name': 'Manchester'},
                ],
              }),
            );
          } else {
            request.response.headers.contentType = ContentType(
              'application',
              'json',
            );
            request.response.write(
              jsonEncode(<String, dynamic>{
                'page': '1',
                'pagecount': '2',
                'limit': '20',
                'total': '21',
                'list': <Map<String, dynamic>>[],
              }),
            );
          }
        } else if (path == '/site-xml.xml') {
          request.response.headers.contentType = ContentType('text', 'xml');
          request.response.add(
            utf8.encode(
              '<?xml version="1.0" encoding="UTF-8"?>'
              '<rss version="2.0"><list page="1" pagecount="1" pagesize="20" recordcount="1">'
              '<ty id="1">XML 分类</ty>'
              '<video><id>xml-1</id><name>XML 片</name><type>XML 分类</type>'
              '<dl><dd flag="demo">第1集\$https://media.example/xml.m3u8</dd></dl>'
              '</video></list></rss>',
            ),
          );
        } else if (path.startsWith('/fallback')) {
          if (request.method != 'GET') {
            request.response.statusCode = HttpStatus.methodNotAllowed;
          } else {
            request.response.headers.contentType = ContentType(
              'application',
              'json',
            );
            request.response.write(
              jsonEncode(<String, dynamic>{
                'url': 'https://cdn.example.com/fallback.m3u8',
                'header': <String, String>{
                  'Referer': 'https://example.com/fallback',
                },
              }),
            );
          }
          await request.response.close();
        } else if (path == '/parse') {
          request.response.headers.contentType = ContentType(
            'application',
            'json',
          );
          request.response.write(
            jsonEncode(<String, dynamic>{
              'url': 'https://cdn.example.com/media.m3u8',
              'header': <String, String>{
                'Referer': 'https://example.com/watch',
              },
            }),
          );
        } else if (path == '/parse-text') {
          request.response.headers.contentType = ContentType('text', 'plain');
          request.response.write('https://cdn.example.com/plain.m3u8');
        } else if (path == '/echo-api') {
          final Map<String, String> qp = request.uri.queryParameters;
          request.response.headers.contentType = ContentType(
            'application',
            'json',
          );
          request.response.write(
            jsonEncode(<String, dynamic>{
              'class': <dynamic>[],
              'list': <Map<String, dynamic>>[
                <String, dynamic>{
                  'vod_id': 'echo',
                  'vod_name': <String>[
                    qp['t'] ?? '',
                    qp['pg'] ?? '',
                    qp['ac'] ?? '',
                    qp['year'] ?? '',
                    qp['area'] ?? '',
                    qp['lang'] ?? '',
                    qp['sort'] ?? '',
                    qp['type'] ?? '',
                  ].join('|'),
                },
              ],
            }),
          );
        } else if (path == '/ext-pointer.json') {
          request.response.headers.contentType = ContentType('text', 'plain');
          request.response.add(<int>[
            0xEF,
            0xBB,
            0xBF,
            ...utf8.encode('/site-ext.json'),
          ]);
        } else if (path == '/config.json') {
          final String v = _configVersion;
          final String etag = '"cfg-$v"';
          if (request.headers.value('if-none-match') == etag) {
            request.response.statusCode = HttpStatus.notModified;
          } else {
            request.response.headers.set('etag', etag);
            request.response.headers.contentType = ContentType(
              'application',
              'json',
            );
            request.response.write(
              jsonEncode(<String, dynamic>{
                'spider': './spider.jar;demo',
                'customTop': v == '1' ? 'kept' : 'kept-v2',
                'sites': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'key': 'site1',
                    'name': 'HTTP Site',
                    'type': 1,
                    'api': './api',
                    'jar': './site.jar',
                    'ext': './site-ext.json',
                    'searchable': 1,
                    'extraField': 7,
                  },
                  <String, dynamic>{
                    'key': 'site_xml',
                    'name': 'XML Site',
                    'type': 0,
                    'api': 'site-xml.xml',
                  },
                ],
                'parses': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'name': 'JSON Parse',
                    'type': 1,
                    'url': './parse',
                    'flag': <String>['m3u8'],
                  },
                ],
                'lives': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'name': 'Local Live',
                    'type': 'm3u',
                    'url': './live.m3u',
                    'epg': './epg.xml',
                  },
                ],
              }),
            );
          }
        } else if (path == '/live.m3u') {
          request.response.headers.contentType = ContentType(
            'application',
            'octet-stream',
          );
          request.response.write(
            '#EXTM3U\n#EXTINF:-1 group-title="CCTV",CCTV1\nhttp://media.example/1.m3u8\n'
            '#EXTINF:-1 group-title="CCTV",CCTV2\nhttp://media.example/2.m3u8\n',
          );
        } else if (path == '/epg.xml') {
          _epgHits++;
          request.response.headers.contentType = ContentType('text', 'xml');
          request.response.write(
            '<tv><channel id="cctv1"><display-name>CCTV1</display-name></channel>'
            '<programme start="20260101120000 +0000" stop="20260101130000 +0000" channel="cctv1">'
            '<title>News</title></programme></tv>',
          );
        } else if (path == '/site-ext.json') {
          _extHits++;
          request.response.headers.contentType = ContentType(
            'application',
            'json',
          );
          request.response.write(
            jsonEncode(<String, dynamic>{
              'site': 'ext',
              'header': <String, String>{'X-Ext': '1'},
            }),
          );
        } else if (path == '/live.txt') {
          request.response.write(
            'CCTV,#genre#\n'
            'CCTV1,http://media.example/1.m3u8#http://media.example/2.m3u8\n'
            'CCTV2,http://media.example/3.m3u8\n',
          );
        } else if (path == '/live.json') {
          request.response.headers.contentType = ContentType(
            'application',
            'json',
          );
          request.response.write(
            jsonEncode(<String, dynamic>{
              'groups': <Map<String, dynamic>>[
                <String, dynamic>{
                  'name': 'Live',
                  'channels': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'name': 'C1',
                      'urls': <String>['http://media.example/1.m3u8'],
                      'ua': 'P10E/1.0',
                      'header': <String, String>{
                        'Referer': 'https://live.example/',
                      },
                    },
                  ],
                },
              ],
            }),
          );
        } else if (path == '/html-live') {
          request.response.headers.contentType = ContentType('text', 'html');
          request.response.write('<html><body>blocked</body></html>');
        } else if (path == '/good-live') {
          request.response.headers.contentType = ContentType(
            'application',
            'vnd.apple.mpegurl',
          );
          request.response.write('#EXTM3U\n#EXT-X-VERSION:3\n');
        } else if (path == '/epg.xml.gz') {
          request.response.headers.set('content-type', 'application/gzip');
          request.response.add(
            gzip.encode(
              utf8.encode(
                '<tv><channel id="c1"><display-name>C1</display-name></channel>'
                '<programme start="20260101120000 +0000" stop="20260101130000 +0000" channel="c1">'
                '<title>Gzip News</title></programme></tv>',
              ),
            ),
          );
        } else {
          request.response.statusCode = 404;
        }
        await request.response.close();
      });
    });

    tearDownAll(() async {
      await server.close(force: true);
    });

    test('HTTP type1 home/category/search/detail and play handoff', () async {
      final TvBoxHttpSiteRuntime runtime = TvBoxHttpSiteRuntime(
        client: TvBoxHttpClient(
          guard: const TvBoxNetworkGuard(allowPrivate: true),
        ),
      );
      final TvBoxSite site = TvBoxSite.fromJson(<String, dynamic>{
        'key': 'site1',
        'name': 'HTTP 站点',
        'type': 1,
        'api': 'http://127.0.0.1:$port/api',
      });
      final HomeContent home = await runtime.home(site);
      expect(home.categories.single.typeName, 'movie');
      expect(home.list.single.vodName, 'Manchester');
      final CategoryContent category = await runtime.category(
        site,
        typeId: '1',
        page: 1,
      );
      expect(category.pageCount, 2);
      expect(category.list, isEmpty);
      final List<Vod> search = await runtime.search(site, '曼彻斯特');
      expect(search.single.vodId, '100');
      final List<Vod> detail = await runtime.detail(site, '100');
      expect(detail.first.vodId, '100');
      final PlayerContent play = runtime.play(
        site,
        'https://media.example/ep.m3u8',
      );
      expect(play.parse, 0);
      expect(play.url, 'https://media.example/ep.m3u8');
    });

    test('HTTP type4 template fills category, page and filters', () async {
      final TvBoxHttpSiteRuntime runtime = TvBoxHttpSiteRuntime(
        client: TvBoxHttpClient(
          guard: const TvBoxNetworkGuard(allowPrivate: true),
        ),
      );
      final TvBoxSite site = TvBoxSite.fromJson(<String, dynamic>{
        'key': 'site_tpl',
        'name': 'Template 站点',
        'type': 4,
        'api':
            'http://127.0.0.1:$port/echo-api?t={category}&pg={page}&ac={ac}'
            '&year={year}&area={area}&lang={lang}&sort={sort}&type={type}',
      });
      final CategoryContent category = await runtime.category(
        site,
        typeId: '9',
        page: 2,
        filters: <String, String>{
          'year': '2026',
          'area': 'CN',
          'lang': 'zh',
          'sort': 'hot',
          'type': 'tv',
        },
      );
      expect(category.list.single.vodName, '9|2|videolist|2026|CN|zh|hot|tv');
    });

    test('HTTP type0 XML home and category parsing', () async {
      final TvBoxHttpSiteRuntime runtime = TvBoxHttpSiteRuntime(
        client: TvBoxHttpClient(
          guard: const TvBoxNetworkGuard(allowPrivate: true),
        ),
      );
      final TvBoxSite site = TvBoxSite.fromJson(<String, dynamic>{
        'key': 'site_xml',
        'name': 'XML 站点',
        'type': 0,
        'api': 'http://127.0.0.1:$port/site-xml.xml',
      });
      final HomeContent home = await runtime.home(site);
      expect(home.categories.single.typeName, 'XML 分类');
      final CategoryContent category = await runtime.category(
        site,
        typeId: '1',
        page: 1,
      );
      expect(category.list.single.vodName, 'XML 片');
      expect(category.list.single.vodPlayFrom, 'demo');
      expect(
        category.list.single.vodPlayUrl,
        contains('https://media.example/xml.m3u8'),
      );
    });

    test(
      'ParseEngine selects matching JSON parser and preserves headers',
      () async {
        final ParseEngine engine = ParseEngine(
          client: TvBoxHttpClient(
            guard: const TvBoxNetworkGuard(allowPrivate: true),
          ),
        );
        final TvBoxParse parser = TvBoxParse.fromJson(<String, dynamic>{
          'name': 'JSON解析',
          'type': 1,
          'url': 'http://127.0.0.1:$port/parse',
          'flag': <String>['m3u8'],
        });
        final ParsedMedia? result = await engine.parse(
          parsers: <TvBoxParse>[parser],
          flag: 'm3u8',
          url: 'https://page.example/watch/1',
          header: <String, String>{'User-Agent': 'UA'},
        );
        expect(result?.url, 'https://cdn.example.com/media.m3u8');
        expect(result?.header['Referer'], 'https://example.com/watch');
        expect(result?.header['User-Agent'], 'UA');
        expect(
          ParseEngine.selectParsers(<TvBoxParse>[parser], 'other'),
          isEmpty,
        );
      },
    );

    test('ParseEngine accepts a plain-text media URL response', () async {
      final ParseEngine engine = ParseEngine(
        client: TvBoxHttpClient(
          guard: const TvBoxNetworkGuard(allowPrivate: true),
        ),
      );
      final TvBoxParse parser = TvBoxParse.fromJson(<String, dynamic>{
        'name': '文本解析',
        'type': 1,
        'url': 'http://127.0.0.1:$port/parse-text',
        'flag': <String>['plain'],
      });
      final ParsedMedia? result = await engine.parse(
        parsers: <TvBoxParse>[parser],
        flag: 'plain',
        url: 'https://page.example/watch/alias',
      );
      expect(result?.url, 'https://cdn.example.com/plain.m3u8');
      expect(result?.parser.name, '文本解析');
    });

    test('ParseEngine type1 falls back to FongMi GET concatenation', () async {
      final ParseEngine engine = ParseEngine(
        client: TvBoxHttpClient(
          guard: const TvBoxNetworkGuard(allowPrivate: true),
        ),
      );
      final TvBoxParse parser = TvBoxParse.fromJson(<String, dynamic>{
        'name': 'GET解析',
        'type': 1,
        'url': 'http://127.0.0.1:$port/fallback',
        'flag': <String>['get'],
      });
      final ParsedMedia? result = await engine.parse(
        parsers: <TvBoxParse>[parser],
        flag: 'get',
        url: 'https://page.example/watch/1',
        header: <String, String>{'User-Agent': 'GET-UA'},
      );
      expect(result?.url, 'https://cdn.example.com/fallback.m3u8');
      expect(result?.header['Referer'], 'https://example.com/fallback');
      expect(result?.header['User-Agent'], 'GET-UA');
    });

    test(
      'ParseEngine dispatches JAR Json and Mix parsers via host bridge',
      () async {
        final _FakeCatVodApi api = _FakeCatVodApi();
        final ParseEngine engine = ParseEngine(
          api: api,
          client: TvBoxHttpClient(
            guard: const TvBoxNetworkGuard(allowPrivate: true),
          ),
        );
        final TvBoxParse jsonParser = TvBoxParse.fromJson(<String, dynamic>{
          'name': 'JX',
          'type': 1,
          'url': 'https://parse.example/jx',
          'ext': <String, dynamic>{
            'flag': <String>['jar'],
          },
        });
        final TvBoxParse jarParser = TvBoxParse.fromJson(<String, dynamic>{
          'name': 'JAR解析',
          'type': 2,
          'url': 'jsonKey',
          'ext': <String, dynamic>{
            'flag': <String>['jar'],
          },
        });
        final ParsedMedia? jsonResult = await engine.parse(
          parsers: <TvBoxParse>[jarParser, jsonParser],
          flag: 'jar',
          url: 'https://page.example/watch/1',
          header: <String, String>{'User-Agent': 'JAR-UA'},
        );
        expect(jsonResult?.url, 'https://cdn.example.com/jar.m3u8');
        expect(jsonResult?.header['X-Jar'], '1');
        expect(jsonResult?.header['User-Agent'], 'JAR-UA');
        expect(api.lastKey, 'jsonKey');
        expect(api.lastMix, isFalse);
        final Map<String, Object?> jxs = api.lastJxs!;
        final String extUrl = jxs['JX']! as String;
        expect(extUrl, startsWith('https://parse.example/jx?cat_ext='));
        final String encoded = Uri.parse(extUrl).queryParameters['cat_ext']!;
        final String decoded = utf8.decode(
          base64Url.decode(base64Url.normalize(encoded)),
        );
        expect(decoded, contains('"flag":["jar"]'));

        final TvBoxParse mixParser = TvBoxParse.fromJson(<String, dynamic>{
          'name': 'MIX解析',
          'type': 3,
          'url': 'mixKey',
          'ext': <String, dynamic>{
            'flag': <String>['mix'],
          },
        });
        final ParsedMedia? mixResult = await engine.parse(
          parsers: <TvBoxParse>[mixParser, jsonParser],
          flag: 'mix',
          url: 'https://page.example/watch/2',
        );
        expect(mixResult?.url, 'https://cdn.example.com/jar.m3u8');
        expect(api.lastKey, 'mixKey');
        expect(api.lastMix, isTrue);
        final Map<String, Object?> mixMap =
            api.lastJxs!['JX']! as Map<String, Object?>;
        expect(mixMap['type'], '1');
        expect(mixMap['url'], 'https://parse.example/jx');
        expect(mixMap['ext'], contains('"flag":["jar"]'));
      },
    );

    test('ParseEngine type4 races WebView sniff with JSON providers', () async {
      final _FakeCatVodApi api = _FakeCatVodApi(
        sniffResult: 'https://cdn.example.com/sniffed.m3u8',
      );
      final ParseEngine engine = ParseEngine(
        api: api,
        client: TvBoxHttpClient(
          guard: const TvBoxNetworkGuard(allowPrivate: true),
        ),
      );
      final TvBoxParse superParser = TvBoxParse.fromJson(<String, dynamic>{
        'name': '超级解析',
        'type': 4,
        'url': '',
        'flag': <String>['*'],
      });
      final TvBoxParse webParser = TvBoxParse.fromJson(<String, dynamic>{
        'name': 'Web嗅探',
        'type': 0,
        'url': '',
        'flag': <String>['*'],
      });
      final TvBoxParse jsonParser = TvBoxParse.fromJson(<String, dynamic>{
        'name': 'SlowJSON',
        'type': 1,
        'url': 'http://127.0.0.1:1/unreachable',
        'flag': <String>['*'],
      });
      final ParsedMedia? result = await engine.parse(
        parsers: <TvBoxParse>[superParser, jsonParser, webParser],
        flag: 'anything',
        url: 'https://page.example/watch/3',
      );
      expect(result?.url, 'https://cdn.example.com/sniffed.m3u8');
      expect(result?.parser.name, 'Web嗅探');
      expect(api.sniffCalls, 1);
    });

    test('M3U parser merges duplicate channels and reads EXTHTTP JSON', () {
      final LivePlaylist playlist = parseLivePlaylist(
        '#EXTM3U\n'
        '#EXTINF:-1 group-title="G",CCTV\n'
        '#EXTHTTP:{"User-Agent":"UA-JSON"}\n'
        '#EXTVLCOPT:http-referrer=https://ref.example/\n'
        'http://media.example/1.m3u8\n'
        'http://media.example/2.m3u8\n'
        '#EXTINF:-1 group-title="G",CCTV\n'
        'http://media.example/3.m3u8\n'
        '#EXTINF:-1 group-title="G",OTHER\n'
        'http://media.example/4.m3u8\n',
      );
      expect(playlist.groups.single.channels.length, 2);
      final LiveChannel cctv = playlist.groups.single.channels.first;
      expect(cctv.urls, <String>[
        'http://media.example/1.m3u8',
        'http://media.example/2.m3u8',
        'http://media.example/3.m3u8',
      ]);
      expect(cctv.userAgent, 'UA-JSON');
      expect(cctv.headers['Referer'], 'https://ref.example/');
      expect(playlist.groups.single.channels.last.urls, <String>[
        'http://media.example/4.m3u8',
      ]);
    });

    test(
      'LiveSourceManager caches EPG and separates spider cache keys',
      () async {
        final TvBoxHttpClient client = TvBoxHttpClient(
          guard: const TvBoxNetworkGuard(allowPrivate: true),
        );
        final LiveSourceManager manager = LiveSourceManager(client: client);
        _epgHits = 0;
        final EpgTable first = await manager.fetchEpg(
          'http://127.0.0.1:$port/epg.xml',
        );
        final EpgTable second = await manager.fetchEpg(
          'http://127.0.0.1:$port/epg.xml',
        );
        expect(_epgHits, 1);
        expect(identical(first, second), isTrue);

        int calls = 0;
        final LiveSourceManager spiderManager = LiveSourceManager(
          client: client,
          spiderLoader: (String api, String ext, String flag) async {
            calls++;
            final Map<String, dynamic> decoded =
                jsonDecode(ext) as Map<String, dynamic>;
            return jsonEncode(<String, dynamic>{
              'groups': <Map<String, dynamic>>[
                <String, dynamic>{
                  'name': 'S',
                  'channels': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'name': 'C-${decoded['id']}',
                      'urls': <String>[
                        'http://media.example/${decoded['id']}.m3u8',
                      ],
                    },
                  ],
                },
              ],
            });
          },
        );
        final LiveLoadResult a = await spiderManager.load(
          TvBoxLive.fromJson(<String, dynamic>{
            'name': 'same',
            'api': 'csp_Test',
            'url': 'flag',
            'ext': <String, dynamic>{'id': 'a'},
          }),
        );
        final LiveLoadResult b = await spiderManager.load(
          TvBoxLive.fromJson(<String, dynamic>{
            'name': 'same',
            'api': 'csp_Test',
            'url': 'flag',
            'ext': <String, dynamic>{'id': 'b'},
          }),
        );
        expect(calls, 2);
        expect(a.playlist.channels.single.name, 'C-a');
        expect(b.playlist.channels.single.name, 'C-b');
      },
    );

    test('LiveSourceManager loads M3U with headers, EPG and cache', () async {
      final LiveSourceManager manager = LiveSourceManager(
        client: TvBoxHttpClient(
          guard: const TvBoxNetworkGuard(allowPrivate: true),
        ),
      );
      LiveHeaderRegistry.clear();
      final TvBoxLive live = TvBoxLive.fromJson(<String, dynamic>{
        'name': '本地直播',
        'type': 'm3u',
        'url': 'http://127.0.0.1:$port/live.m3u',
        'epg': 'http://127.0.0.1:$port/epg.xml',
        'ua': 'P10E-Live/1.0',
        'referer': 'https://live.example/',
      });
      final LiveLoadResult result = await manager.load(live);
      expect(result.format, 'm3u');
      expect(result.playlist.channelCount, 2);
      expect(result.bytes, greaterThan(0));
      expect(result.preview, contains('#EXTM3U'));
      expect(result.epg.channelCount, 1);
      expect(result.epg.programmeCount, 1);
      final Map<String, String> headers = LiveHeaderRegistry.of(
        'http://media.example/1.m3u8',
      );
      expect(headers['user-agent'], 'P10E-Live/1.0');
      expect(headers['referer'], 'https://live.example/');
      expect(identical(await manager.load(live), result), isTrue);
    });

    test('EPG failure does not block live channels', () async {
      final LiveSourceManager manager = LiveSourceManager(
        client: TvBoxHttpClient(
          guard: const TvBoxNetworkGuard(allowPrivate: true),
        ),
      );
      final LiveLoadResult result = await manager.load(
        TvBoxLive.fromJson(<String, dynamic>{
          'name': 'bad-epg',
          'url': 'http://127.0.0.1:$port/live.m3u',
          'epg': 'http://127.0.0.1:$port/missing-epg.xml',
        }),
      );
      expect(result.format, 'm3u');
      expect(result.playlist.channelCount, 2);
      expect(result.epg.isEmpty, isTrue);
    });

    test(
      'LiveSourceManager loads TXT, JSON, gzip EPG and spider output',
      () async {
        final TvBoxHttpClient client = TvBoxHttpClient(
          guard: const TvBoxNetworkGuard(allowPrivate: true),
        );
        final LiveSourceManager manager = LiveSourceManager(client: client);
        LiveHeaderRegistry.clear();

        final LiveLoadResult txt = await manager.load(
          TvBoxLive.fromJson(<String, dynamic>{
            'name': 'txt-live',
            'url': 'http://127.0.0.1:$port/live.txt',
          }),
        );
        expect(txt.format, 'txt');
        expect(txt.playlist.channelCount, 2);
        expect(txt.playlist.channels.first.urls.length, 2);

        final LiveLoadResult json = await manager.load(
          TvBoxLive.fromJson(<String, dynamic>{
            'name': 'json-live',
            'url': 'http://127.0.0.1:$port/live.json',
          }),
        );
        expect(json.format, 'json');
        expect(json.playlist.channelCount, 1);
        expect(json.playlist.channels.first.userAgent, 'P10E/1.0');
        expect(
          json.playlist.channels.first.headers['Referer'],
          'https://live.example/',
        );

        final epg = await manager.fetchEpg('http://127.0.0.1:$port/epg.xml.gz');
        expect(epg.channelCount, 1);
        expect(epg.programmeCount, 1);

        final List<String> calls = <String>[];
        final LiveSourceManager spiderManager = LiveSourceManager(
          client: client,
          spiderLoader: (String api, String ext, String flag) async {
            calls.add('$api|$flag');
            return jsonEncode(<String, dynamic>{
              'groups': <Map<String, dynamic>>[
                <String, dynamic>{
                  'name': 'Spider',
                  'channels': <Map<String, dynamic>>[
                    <String, dynamic>{
                      'name': 'S1',
                      'urls': <String>['http://media.example/spider.m3u8'],
                    },
                  ],
                },
              ],
            });
          },
        );
        final LiveLoadResult spider = await spiderManager.load(
          TvBoxLive.fromJson(<String, dynamic>{
            'name': 'spider-live',
            'api': 'csp_Test',
            'url': 'flag-a',
          }),
        );
        expect(spider.format, 'json');
        expect(spider.playlist.channelCount, 1);
        expect(calls.single, 'csp_Test|flag-a');
      },
    );

    test('Ext resolver resolves URL, inline JSON and base64', () async {
      final SpiderExtResolver resolver = SpiderExtResolver(
        client: TvBoxHttpClient(
          guard: const TvBoxNetworkGuard(allowPrivate: true),
        ),
      );
      TvBoxSite site(String ext) => TvBoxSite.fromJson(<String, dynamic>{
        'key': 's',
        'name': 'S',
        'type': 1,
        'api': 'http://127.0.0.1:$port/api',
        'ext': ext,
      });

      final ResolvedSpiderExt fetched = await resolver.resolve(
        site('http://127.0.0.1:$port/site-ext.json'),
      );
      expect(fetched.fetched, isTrue);
      expect(fetched.map['site'], 'ext');
      expect(
        fetched.dependencies,
        contains('http://127.0.0.1:$port/site-ext.json'),
      );

      final ResolvedSpiderExt inline = await resolver.resolve(
        site('{"inline":true}'),
      );
      expect(inline.fetched, isFalse);
      expect(inline.map['inline'], isTrue);

      final ResolvedSpiderExt encoded = await resolver.resolve(
        site('base64://${base64Encode(utf8.encode('{"b":2}'))}'),
      );
      expect(encoded.map['b'], 2);

      final ResolvedSpiderExt relative = await resolver.resolve(
        site('./site-ext.json'),
        configUrl: 'http://127.0.0.1:$port/config.json',
      );
      expect(relative.map['site'], 'ext');
      expect(
        relative.dependencies.single,
        'http://127.0.0.1:$port/site-ext.json',
      );

      final ResolvedSpiderExt nestedPointer = await resolver.resolve(
        site('http://127.0.0.1:$port/ext-pointer.json'),
      );
      expect(nestedPointer.map['site'], 'ext');
      expect(
        nestedPointer.dependencies,
        contains('http://127.0.0.1:$port/site-ext.json'),
      );
    });

    test('Ext resolver caches HTTP ext and dedupes concurrent reads', () async {
      _extHits = 0;
      final SpiderExtResolver resolver = SpiderExtResolver(
        client: TvBoxHttpClient(
          guard: const TvBoxNetworkGuard(allowPrivate: true),
        ),
      );
      final TvBoxSite target = TvBoxSite.fromJson(<String, dynamic>{
        'key': 's',
        'name': 'S',
        'type': 1,
        'api': 'http://127.0.0.1:$port/api',
        'ext': 'http://127.0.0.1:$port/site-ext.json',
      });

      final List<ResolvedSpiderExt> both = await Future.wait(
        <Future<ResolvedSpiderExt>>[
          resolver.resolve(target),
          resolver.resolve(target),
        ],
      );
      expect(
        both.every((ResolvedSpiderExt e) => e.map['site'] == 'ext'),
        isTrue,
      );
      expect(_extHits, 1);

      await resolver.resolve(target);
      expect(_extHits, 1);

      resolver.clearCache();
      await resolver.resolve(target);
      expect(_extHits, 2);
    });

    test('CatVodRepository resolves ext before kernel handoff', () async {
      final _FakeCatVodApi api = _FakeCatVodApi();
      final CatVodRepository repo = CatVodRepository(
        api: api,
        extResolver: SpiderExtResolver(
          client: TvBoxHttpClient(
            guard: const TvBoxNetworkGuard(allowPrivate: true),
          ),
        ),
      );
      final TvBoxSite site = TvBoxSite.fromJson(<String, dynamic>{
        'key': 'site1',
        'name': 'HTTP Site',
        'type': 1,
        'api': 'http://127.0.0.1:$port/api',
        'ext': 'http://127.0.0.1:$port/site-ext.json',
      });
      await repo.applyConfig(TvBoxConfig(sites: <TvBoxSite>[site]));
      final Map<String, dynamic> sent =
          jsonDecode(api.lastConfig!) as Map<String, dynamic>;
      final String ext =
          (sent['sites'] as List<dynamic>).first['ext'] as String;
      expect((jsonDecode(ext) as Map<String, dynamic>)['site'], 'ext');
    });

    test('Live selector skips missing and HTML routes', () async {
      final CatVodRepository repo = CatVodRepository(
        api: _FakeCatVodApi(),
        httpSiteRuntime: TvBoxHttpSiteRuntime(
          client: TvBoxHttpClient(
            guard: const TvBoxNetworkGuard(allowPrivate: true),
          ),
        ),
      );
      final LiveChannel channel = LiveChannel(
        name: 'CCTV1',
        urls: <String>[
          'http://127.0.0.1:$port/missing-live',
          'http://127.0.0.1:$port/html-live',
          'http://127.0.0.1:$port/good-live',
        ],
      );
      expect(
        await repo.selectLiveUrl(channel, timeout: const Duration(seconds: 2)),
        'http://127.0.0.1:$port/good-live',
      );
    });

    test(
      'Config repository migrates old cached relative site APIs on 304',
      () async {
        _configVersion = '1';
        final MemoryConfigCacheStore cache = MemoryConfigCacheStore();
        final String url = 'http://127.0.0.1:$port/config.json';
        await cache.write(
          ConfigSnapshot(
            url: url,
            config: const TvBoxConfig(
              sites: <TvBoxSite>[
                TvBoxSite(
                  key: 'site_xml',
                  name: 'XML Site',
                  type: 0,
                  api: 'site-xml.xml',
                ),
              ],
            ),
            version: 'old-cache',
            fetchedAt: DateTime.utc(2026, 1, 1),
            etag: '"cfg-1"',
          ),
        );
        final TvBoxConfigRepository repo = TvBoxConfigRepository(
          cache: cache,
          client: TvBoxHttpClient(
            guard: const TvBoxNetworkGuard(allowPrivate: true),
          ),
        );
        final ConfigLoadResult result = await repo.load(url);
        expect(result.fromCache, isTrue);
        expect(
          result.snapshot.config.sites.single.api,
          'http://127.0.0.1:$port/site-xml.xml',
        );
        expect(result.snapshot.version, isNot('old-cache'));
      },
    );

    test(
      'Config repository normalizes relative urls, ETag and rollback',
      () async {
        final Directory dir = await Directory.systemTemp.createTemp(
          'mazha_p10e_cfg_',
        );
        addTearDown(() async {
          if (await dir.exists()) await dir.delete(recursive: true);
        });
        final TvBoxConfigRepository repo = TvBoxConfigRepository(
          client: TvBoxHttpClient(
            guard: const TvBoxNetworkGuard(allowPrivate: true),
          ),
          cache: FileConfigCacheStore(dir),
        );
        _configVersion = '1';
        final String url = 'http://127.0.0.1:$port/config.json';
        final ConfigLoadResult first = await repo.load(url);
        expect(first.fromCache, isFalse);
        final TvBoxConfig config = first.snapshot.config;
        expect(config.sites.length, 2);
        expect(config.sites.first.api, 'http://127.0.0.1:$port/api');
        expect(config.sites.first.jar, endsWith('/site.jar'));
        expect(config.sites.first.ext, endsWith('/site-ext.json'));
        expect(config.sites.first.extra['extraField'], 7);
        expect(config.sites[1].api, 'http://127.0.0.1:$port/site-xml.xml');
        expect(config.spider, endsWith('/spider.jar;demo'));
        expect(config.parses.single.url, 'http://127.0.0.1:$port/parse');
        expect(config.lives.single.url, 'http://127.0.0.1:$port/live.m3u');
        expect(config.extra['customTop'], 'kept');
        expect(config.toJson()['customTop'], 'kept');

        final ConfigLoadResult second = await repo.load(url);
        expect(second.fromCache, isTrue);
        expect(second.stale, isFalse, reason: second.error);
        expect(second.snapshot.version, first.snapshot.version);

        _configVersion = '2';
        final ConfigLoadResult third = await repo.load(url);
        expect(third.snapshot.version, isNot(first.snapshot.version));
        final ConfigSnapshot? rolled = await repo.rollback(url);
        expect(rolled?.version, first.snapshot.version);
        expect(repo.activeVersion, first.snapshot.version);
        final List<ConfigSnapshot> history = await repo.cache.history(url);
        expect(history.last.version, first.snapshot.version);
        expect(history.length, 2);
      },
    );

    test(
      'Config repository keeps previous snapshot on failed refresh',
      () async {
        _configVersion = '1';
        final TvBoxConfigRepository repo = TvBoxConfigRepository(
          client: TvBoxHttpClient(
            guard: const TvBoxNetworkGuard(allowPrivate: true),
          ),
        );
        final String url = 'http://127.0.0.1:$port/config.json';
        final ConfigLoadResult first = await repo.load(url);
        await server.close(force: true);
        final ConfigLoadResult stale = await repo.load(url, force: true);
        expect(stale.stale, isTrue);
        expect(stale.fromCache, isTrue);
        expect(stale.snapshot.version, first.snapshot.version);
        expect(stale.error, isNotEmpty);
        // Re-open a server so tearDownAll has something to close.
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((HttpRequest r) async {
          r.response.statusCode = 404;
          await r.response.close();
        });
      },
    );
  });

  test('Config repository absolutizes fixture per-site jar with hashes', () async {
    final List<int> bytes = await File('docs/migration/fixtures/p10e/tv.json')
        .readAsBytes();
    final Map<String, dynamic> raw =
        jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    final Map<String, dynamic> rawJarSite = (raw['sites'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .firstWhere((Map<String, dynamic> s) => s['key'] == 'p10e_jar');
    final String rawJar = rawJarSite['jar'] as String;
    const String base =
        'https://raw.githubusercontent.com/zuopie2024/MAZHA/79f388daed35183b9b3d7fd33658db203c28b015/docs/migration/fixtures/p10e/';
    final TvBoxConfigRepository repo = TvBoxConfigRepository(
      fetcher: (Uri uri, Map<String, String> headers, Duration timeout) async =>
          ConfigFetchResponse(statusCode: 200, bytes: bytes, uri: uri),
    );
    final ConfigLoadResult loaded = await repo.load('${base}tv.json');
    final TvBoxSite jarSite = loaded.snapshot.config.sites.firstWhere(
      (TvBoxSite s) => s.key == 'p10e_jar',
    );
    expect(jarSite.jar, '$base$rawJar');
    expect(jarSite.jar, contains(';md5;'));
    expect(jarSite.jar, contains(';sha256;'));
  });
  test('Fallback config parser shares relative jar and API normalization', () async {
    final HttpServer fallbackServer = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    addTearDown(() => fallbackServer.close(force: true));
    final int port = fallbackServer.port;
    fallbackServer.listen((HttpRequest request) async {
      const String md5 = 'db35d18ac0a5d1fc4205c64c6f8df9bb';
      const String sha =
          'f40c8d8aa7d9893619d63e3705b3b641eab999cd90ae5d5249fc370de225a34e';
      final Map<String, Object> body = <String, Object>{
        'spider':
            'global.jar;md5;943e510cf94e907e85738c4b52173aa2;sha256;'
            '2d7907bab54819f5ac600128b8d534f4e519a1bb3a8daf702e611a1ecbf64a33',
        'sites': <Map<String, Object>>[
          <String, Object>{
            'key': 'jar',
            'name': 'Jar',
            'type': 3,
            'api': 'csp_Test',
            'jar': 'spider.jar;md5;$md5;sha256;$sha',
            'ext': 'ext.json',
          },
        ],
        'parses': <Map<String, Object>>[
          <String, Object>{
            'name': 'parse',
            'type': 1,
            'url': 'parse.json?url=',
          },
        ],
        'lives': <Map<String, Object>>[
          <String, Object>{
            'name': 'live',
            'type': 0,
            'url': 'live.m3u',
            'epg': 'epg.xml',
          },
        ],
      };
      request.response.headers.contentType = ContentType.json;
      request.response.add(utf8.encode(jsonEncode(body)));
      await request.response.close();
    });
    // The fallback path is exercised against a loopback fixture; inject a test
    // Dio so this test isolates parser behavior from the production SSRF guard.
    final CatVodRepository repo = CatVodRepository(
      api: _FakeCatVodApi(),
      dio: Dio(),
    );
    final ParsedConfig parsed = await repo.parse(
      'http://127.0.0.1:$port/fallback.json',
    );
    final TvBoxSite site = parsed.config.sites.single;
    expect(
      site.jar,
      'http://127.0.0.1:$port/spider.jar;md5;db35d18ac0a5d1fc4205c64c6f8df9bb;'
      'sha256;f40c8d8aa7d9893619d63e3705b3b641eab999cd90ae5d5249fc370de225a34e',
    );
    expect(site.api, 'csp_Test');
    expect(site.ext, 'http://127.0.0.1:$port/ext.json');
    expect(
      parsed.config.spider,
      'http://127.0.0.1:$port/global.jar;md5;943e510cf94e907e85738c4b52173aa2;'
      'sha256;2d7907bab54819f5ac600128b8d534f4e519a1bb3a8daf702e611a1ecbf64a33',
    );
    expect(
      parsed.config.parses.single.url,
      'http://127.0.0.1:$port/parse.json?url=',
    );
    expect(parsed.config.lives.single.url, 'http://127.0.0.1:$port/live.m3u');
    expect(parsed.config.lives.single.epg, 'http://127.0.0.1:$port/epg.xml');
  });
  group('SiteRegistry lifecycle', () {
    test('allows retry after a failed run and clears error', () async {
      final SiteRegistry registry = SiteRegistry();
      registry.update(<TvBoxSite>[
        const TvBoxSite(key: 'retry', name: 'Retry', type: 1),
      ]);
      await expectLater(
        registry.run<int>('retry', (_) async {
          throw StateError('first attempt failed');
        }),
        throwsA(isA<StateError>()),
      );
      expect(registry.of('retry')!.state, SiteLifecycle.error);

      final int value = await registry.run<int>('retry', (_) async => 7);
      expect(value, 7);
      expect(registry.of('retry')!.state, SiteLifecycle.ready);
      expect(registry.of('retry')!.error, isEmpty);
    });

    test('keeps an explicitly disabled site gated', () async {
      final SiteRegistry registry = SiteRegistry();
      registry.update(<TvBoxSite>[
        const TvBoxSite(key: 'disabled', name: 'Disabled', type: 1),
      ]);
      registry.setDisabled('disabled', true);
      await expectLater(
        registry.run<int>('disabled', (_) async => 1),
        throwsA(isA<StateError>()),
      );
    });

    test(
      're-adds removed sites and refreshes metadata while gated state holds',
      () {
        final SiteRegistry registry = SiteRegistry();
        final TvBoxSite original = TvBoxSite.fromJson(<String, dynamic>{
          'key': 'site',
          'name': 'Original',
          'type': 1,
          'api': 'https://site.example/api',
          'ext': '{"v":1}',
        });
        registry.update(<TvBoxSite>[original]);
        registry.update(<TvBoxSite>[
          const TvBoxSite(key: 'other', name: 'Other', type: 1),
        ]);
        expect(registry.of('site')!.usable, isFalse);

        final TvBoxSite renamed = TvBoxSite.fromJson(<String, dynamic>{
          'key': 'site',
          'name': 'Renamed',
          'type': 1,
          'api': 'https://site.example/api',
          'ext': '{"v":1}',
        });
        registry.update(<TvBoxSite>[renamed]);
        expect(registry.of('site')!.usable, isTrue);
        expect(registry.of('site')!.site.name, 'Renamed');

        registry.setDisabled('site', true);
        final TvBoxSite renamedAgain = TvBoxSite.fromJson(<String, dynamic>{
          'key': 'site',
          'name': 'Renamed Again',
          'type': 1,
          'api': 'https://site.example/api',
          'ext': '{"v":1}',
        });
        registry.update(<TvBoxSite>[renamedAgain]);
        expect(registry.of('site')!.usable, isFalse);
      },
    );
  });

  test('Config normalizer keeps ext suffix and resolves nested paths', () {
    final TvBoxConfig config = TvBoxConfig.fromJson(<String, dynamic>{
      'sites': <Map<String, dynamic>>[
        <String, dynamic>{
          'key': 's',
          'name': 'S',
          'type': 1,
          'api': './api',
          'ext': './ext.json;md5;keep',
        },
      ],
    });
    final TvBoxConfig normalized = TvBoxConfigRepository.normalizeConfig(
      config,
      'https://cfg.example/root/config.json',
    );
    expect(normalized.sites.single.api, 'https://cfg.example/root/api');
    expect(
      normalized.sites.single.ext,
      'https://cfg.example/root/ext.json;md5;keep',
    );
  });

  test('applyConfig restores previous sites when kernel apply fails', () async {
    final _FakeCatVodApi api = _FakeCatVodApi();
    final CatVodRepository repo = CatVodRepository(api: api);
    final TvBoxSite siteA = TvBoxSite.fromJson(<String, dynamic>{
      'key': 'siteA',
      'name': 'A',
      'type': 3,
      'api': 'csp_A',
    });
    final TvBoxSite siteB = TvBoxSite.fromJson(<String, dynamic>{
      'key': 'siteB',
      'name': 'B',
      'type': 3,
      'api': 'csp_B',
    });
    await repo.applyConfig(TvBoxConfig(sites: <TvBoxSite>[siteA]));
    api.failNextSetConfig = true;
    await expectLater(
      repo.applyConfig(TvBoxConfig(sites: <TvBoxSite>[siteB])),
      throwsA(isA<StateError>()),
    );
    final PlayerContent content = await repo.player(
      siteKey: 'siteA',
      flag: 'line',
      id: 'https://cdn.example.com/a.m3u8',
    );
    expect(api.playerCalls, 1);
    expect(content.url, 'https://cdn.example.com/a.m3u8');
  });

  test('JAR site http episode id goes through player and parser', () async {
    final _FakeCatVodApi api = _FakeCatVodApi();
    final _FakeParseEngine parser = _FakeParseEngine(api: api);
    final CatVodRepository repo = CatVodRepository(
      api: api,
      parseEngine: parser,
    );
    await repo.applyConfig(
      TvBoxConfig(
        sites: <TvBoxSite>[
          TvBoxSite.fromJson(<String, dynamic>{
            'key': 'p10e_jar',
            'name': 'JAR',
            'type': 3,
            'api': 'csp_P10ESpider',
            'jar': 'https://raw.example.test/p10e-spider.jar',
          }),
        ],
        parses: <TvBoxParse>[
          TvBoxParse.fromJson(<String, dynamic>{
            'name': 'json',
            'type': 1,
            'url': 'https://parser.example.test/parse.json',
            'flag': <String>['jar1'],
          }),
        ],
      ),
    );
    final PlayerContent content = await repo.player(
      siteKey: 'p10e_jar',
      flag: 'jar1',
      id: 'https://parse.invalid/jar1',
    );
    expect(api.playerCalls, 1);
    expect(api.lastPlayerId, 'https://parse.invalid/jar1');
    expect(parser.parseCalls, 1);
    expect(parser.lastUrl, 'https://parse.invalid/jar1');
    expect(content.url, 'https://cdn.example.com/parsed.m3u8');
  });

  test('CatVodRepository routes live api through native liveContent', () async {
    final _FakeCatVodApi api = _FakeCatVodApi();
    final CatVodRepository repo = CatVodRepository(api: api);
    final TvBoxConfig config = TvBoxConfig(
      sites: <TvBoxSite>[
        TvBoxSite.fromJson(<String, dynamic>{
          'key': 'p10e_jar',
          'name': 'JAR',
          'type': 3,
          'api': 'csp_P10ESpider',
        }),
      ],
      lives: <TvBoxLive>[
        TvBoxLive.fromJson(<String, dynamic>{
          'name': 'P10E Live Spider',
          'type': 0,
          'api': 'csp_P10ESpider',
          'url': '',
          'ext': <String, dynamic>{'source': 'live-spider'},
        }),
      ],
    );
    await repo.applyConfig(config);
    final dynamic loaded = await repo.loadLive(config.lives.first);
    expect(api.liveCalls, 1);
    expect(api.lastLiveSiteKey, 'p10e_jar');
    expect(api.lastLiveFlag, '');
    expect(loaded.playlist.channelCount, 2);
    expect(loaded.playlist.channels.first.name, 'Fake One');
  });
}

class _FakeParseEngine extends ParseEngine {
  _FakeParseEngine({required super.api});

  int parseCalls = 0;
  String? lastUrl;

  @override
  Future<ParsedMedia?> parse({
    required List<TvBoxParse> parsers,
    required String flag,
    required String url,
    Map<String, String> header = const <String, String>{},
    int timeoutMs = 12000,
  }) async {
    parseCalls++;
    lastUrl = url;
    final List<TvBoxParse> selected = ParseEngine.selectParsers(parsers, flag);
    if (selected.isEmpty) return null;
    return ParsedMedia(
      url: 'https://cdn.example.com/parsed.m3u8',
      parser: selected.first,
    );
  }
}

class _FakeCatVodApi extends CatVodApi {
  _FakeCatVodApi({this.sniffResult});

  final String? sniffResult;
  int sniffCalls = 0;
  int playerCalls = 0;
  String? lastPlayerId;
  String? lastKey;
  bool? lastMix;
  Map<String, Object?>? lastJxs;
  String? lastConfig;
  bool failNextSetConfig = false;

  @override
  Future<int> setConfig(String configJson, {String? spider}) async {
    lastConfig = configJson;
    if (failNextSetConfig) {
      failNextSetConfig = false;
      throw StateError('kernel setConfig failed');
    }
    return 1;
  }

  @override
  Future<String?> sniff(String url, {int timeoutMs = 12000}) async {
    sniffCalls++;
    return sniffResult;
  }

  @override
  Future<String> player({
    required String siteKey,
    required String flag,
    required String id,
    List<String> vipFlags = const <String>[],
  }) async {
    playerCalls++;
    lastPlayerId = id;
    return jsonEncode(<String, dynamic>{
      'parse': 1,
      'url': id,
      'header': <String, String>{'X-Player': '1'},
    });
  }

  @override
  Future<ProxyDecision?> proxyDecision(
    String url, {
    Map<String, String> headers = const <String, String>{},
    String kind = '',
    bool forceProxy = false,
  }) async => ProxyDecision(
    action: ProxyDecision.direct,
    reason: 'test_direct',
    kind: kind,
    fallbackAllowed: true,
    host: Uri.tryParse(url)?.host ?? '',
    requestId: 'test',
  );

  @override
  Future<String> parseJsonExt({
    required String key,
    required String url,
    required Map<String, Object?> jxs,
    bool mix = false,
    String name = '',
    String flag = '',
  }) async {
    lastKey = key;
    lastMix = mix;
    lastJxs = jxs;
    return jsonEncode(<String, dynamic>{
      'url': 'https://cdn.example.com/jar.m3u8',
      'header': <String, String>{'X-Jar': '1'},
    });
  }

  int liveCalls = 0;
  String? lastLiveSiteKey;
  String? lastLiveFlag;

  @override
  Future<String> liveContent({
    required String siteKey,
    String flag = '',
  }) async {
    liveCalls++;
    lastLiveSiteKey = siteKey;
    lastLiveFlag = flag;
    return jsonEncode(<String, dynamic>{
      'groups': <Map<String, dynamic>>[
        <String, dynamic>{
          'name': 'Fake Live',
          'channels': <Map<String, dynamic>>[
            <String, dynamic>{
              'name': 'Fake One',
              'urls': <String>['https://cdn.example.com/live.m3u8'],
            },
            <String, dynamic>{
              'name': 'Fake Two',
              'urls': <String>['https://cdn.example.com/live2.m3u8'],
            },
          ],
        },
      ],
    });
  }
}

String _configVersion = '1';
int _epgHits = 0;
int _extHits = 0;
