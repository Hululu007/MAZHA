// P10-H H10: TVBox/FongMi config compatibility regression group.
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/config/tvbox_config.dart';

void main() {
  group('ConfigCompatibility', () {
    test('legacy TVBox config fields survive fromJson/toJson round-trip', () {
      final Map<String, dynamic> raw = <String, dynamic>{
        'spider': 'https://spider.example.test/spider.jar;md5;0123456789abcdef0123456789abcdef',
        'wallpaper': 'https://img.example.test/wall.jpg',
        'sites': <Map<String, dynamic>>[
          <String, dynamic>{
            'key': 'demo',
            'name': 'Demo',
            'type': 3,
            'api': 'csp_DemoGuard',
            'ext': <String, dynamic>{'token': 'a'},
            'searchable': 1,
            'quickSearch': 1,
            'filterable': 0,
            'jar': 'https://spider.example.test/demo.jar',
            'timeout': 5000,
            'futureField': 'keep-me',
          },
          <String, dynamic>{
            'key': 'http',
            'name': 'HTTP',
            'type': 1,
            'api': 'https://api.example.test/list',
            'searchable': 1,
          },
          <String, dynamic>{
            'key': 'js',
            'name': 'JS',
            'type': 4,
            'api': 'https://cdn.example.test/drpy2.min.js',
          },
        ],
        'parses': <Map<String, dynamic>>[
          <String, dynamic>{
            'name': 'Parser',
            'type': 1,
            'url': 'https://parse.example.test/?url=',
            'flag': <String>['youku', 'qq'],
            'ext': <String, dynamic>{'x': 1},
          },
        ],
        'lives': <Map<String, dynamic>>[
          <String, dynamic>{
            'name': 'Live',
            'type': 0,
            'url': 'https://live.example.test/list.txt',
            'epg': 'https://epg.example.test/e.xml',
          },
        ],
        'hosts': <String>['old.example.test=cdn.example.test'],
        'headers': <String, dynamic>{'User-Agent': 'Demo/1.0'},
        'flags': <String>['youku'],
        'doh': <String>['https://doh.example.test/dns-query'],
        'rules': <String>['rule'],
        'ads': <String>['ad'],
        'futureTopLevel': true,
      };
      final TvBoxConfig config = TvBoxConfig.fromJson(raw);
      expect(config.isValid, isTrue);
      expect(config.sites, hasLength(3));
      expect(config.sites[0].ext, '{"token":"a"}');
      expect(config.sites[0].extra['futureField'], 'keep-me');
      expect(config.sites[0].isSpiderSite, isTrue);
      expect(config.sites[1].isSpiderSite, isFalse);
      expect(config.sites[2].isSpiderSite, isTrue);
      expect(config.extra['futureTopLevel'], isTrue);
      expect(config.parses.single.flag, containsAll(<String>['youku', 'qq']));
      expect(config.lives, hasLength(1));
      expect(config.hosts, contains('old.example.test=cdn.example.test'));
      expect(config.headers?['User-Agent'], 'Demo/1.0');
      expect(config.flags, contains('youku'));
      final TvBoxConfig roundTrip = TvBoxConfig.fromJson(config.toJson());
      expect(roundTrip.sites[0].api, 'csp_DemoGuard');
      expect(roundTrip.sites[0].jar, 'https://spider.example.test/demo.jar');
      expect(roundTrip.sites[0].timeout, 5000);
      expect(roundTrip.sites[0].extra['futureField'], 'keep-me');
      expect(roundTrip.sites[2].api, 'https://cdn.example.test/drpy2.min.js');
      expect(roundTrip.parses.single.type, 1);
      expect(roundTrip.extra['futureTopLevel'], isTrue);
    });

    test('merge keeps the first site for a duplicate key and single-file rules stay runtime-aware', () {
      const TvBoxConfig first = TvBoxConfig(
        sites: <TvBoxSite>[
          TvBoxSite(key: 'demo', name: 'First', type: 3, api: 'csp_DemoGuard'),
        ],
      );
      const TvBoxConfig second = TvBoxConfig(
        sites: <TvBoxSite>[
          TvBoxSite(
            key: 'demo',
            name: 'Second',
            type: 3,
            api: 'csp_OtherGuard',
          ),
          TvBoxSite(
            key: 'second',
            name: 'Second',
            type: 1,
            api: 'https://api.example.test/list',
          ),
        ],
      );
      final TvBoxConfig merged = first.merge(second);
      expect(merged.sites.map((TvBoxSite s) => s.key).toList(), <String>[
        'demo',
        'second',
      ]);
      expect(merged.sites.first.name, 'First');
      expect(
        TvBoxSite.singleFileRuntimeOf('https://cdn.example.test/rule.js'),
        'js',
      );
      expect(
        TvBoxSite.singleFileRuntimeOf('https://cdn.example.test/rule.py'),
        'python-unavailable',
      );
      expect(
        TvBoxSite.singleFileRuntimeOf('https://cdn.example.test/rule.txt'),
        'unsupported',
      );
      final TvBoxSite single = TvBoxSite.singleFile(
        'https://cdn.example.test/drpy2.min.js',
      );
      expect(single.type, 4);
      expect(single.api, 'https://cdn.example.test/drpy2.min.js');
      expect(single.searchable, 1);
    });
  });
}
