import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/catvod_api.dart';
import 'package:m3_catvod/catvod/catvod_repository.dart';
import 'package:m3_catvod/catvod/js/js_script_cache.dart';
import 'package:m3_catvod/catvod/js/js_site_client.dart';
import 'package:m3_catvod/catvod/js/js_spider_engine.dart';
import 'package:m3_catvod/catvod/kernel_route.dart';
import 'package:m3_catvod/config/tvbox_config.dart';

/// P10-B1：Spider 数据链路修复。
///
/// 覆盖：
/// 1. 订阅 `flags` 解析、合并、指纹、内核 JSON 透传；
/// 2. `CatVodRepository → CatVodApi → MethodChannel` 的 vipFlags 透传
///    （缺省用订阅 flags、显式传入以调用方为准、空列表不被覆盖）；
/// 3. Dart JS 站源 `JsSiteClient → playerContent(flag, id, vipFlags)`。
///
/// Java 侧 `JsSpider.detailContent` 多 ID 合并与 `playerContent` 真实 JSArray
/// 另由 `android/catvod/src/test/java/.../SpiderPayloadsSelfTest.java` 覆盖。
class _StaticScriptFetcher implements JsScriptFetcher {
  @override
  Future<String> get(String url, int timeoutSeconds) async =>
      'var rule = {}; module.exports = rule;';
}

class _CapturingEngine extends JsSpiderEngine {
  final List<String> actions = <String>[];
  final List<List<Object?>> argLists = <List<Object?>>[];

  @override
  Future<void> loadHostLibs({bool force = false}) async {}

  @override
  Future<void> open(
    JsScriptCache cache,
    String api, {
    String? ext,
    int timeoutSeconds = 15,
  }) async {}

  @override
  Future<String> invokeWithHttp(
    String action,
    List<Object?> args, {
    required JsHttpFetcher fetcher,
    int maxRounds = 6,
  }) async {
    actions.add(action);
    argLists.add(List<Object?>.of(args));
    if (action == 'playerContent') {
      return jsonEncode(<String, Object>{
        'parse': 0,
        'url': 'https://video.example/play.m3u8',
        'header': <String, String>{'Referer': 'https://site.example/'},
      });
    }
    return '{}';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, dynamic> sampleMap({List<dynamic>? flags}) => <String, dynamic>{
    'spider': 'https://cdn.example/spider.jar',
    'flags': flags ?? <dynamic>['youku', 'qq', '', 42, null],
    'sites': <dynamic>[
      <String, dynamic>{
        'key': 'demo',
        'name': 'Demo',
        'type': 3,
        'api': 'csp_Demo',
      },
    ],
  };

  group('TvBoxConfig flags 解析与透传', () {
    test('fromJson 保留顺序、去重去空，字符串化非字符串元素', () {
      final config = TvBoxConfig.fromJson(sampleMap());
      expect(config.flags, <String>['youku', 'qq', '42']);
    });

    test('merge 去重并集、withSites/replacedSpider 不丢 flags', () {
      final a = TvBoxConfig.fromJson(sampleMap(flags: <dynamic>['youku', 'qq']));
      final b = TvBoxConfig.fromJson(<String, dynamic>{
        'flags': <dynamic>['qq', 'mgtv', 'youku'],
        'sites': <dynamic>[
          <String, dynamic>{
            'key': 'other',
            'name': 'Other',
            'type': 3,
            'api': 'csp_Other',
          },
        ],
      });
      final merged = a.merge(b);
      expect(merged.flags, <String>['youku', 'qq', 'mgtv']);
      expect(a.withSites(a.sites).flags, <String>['youku', 'qq']);
      expect(a.replacedSpider('https://cdn.example/v2.jar').flags,
          <String>['youku', 'qq']);
    });

    test('kernelConfigJson 下发 flags；空 flags 不下发', () {
      final withFlags = TvBoxConfig.fromJson(sampleMap());
      final json = jsonDecode(kernelConfigJson(withFlags)) as Map<String, dynamic>;
      expect(json['flags'], <String>['youku', 'qq', '42']);

      final empty = TvBoxConfig(sites: withFlags.sites);
      final emptyJson =
          jsonDecode(kernelConfigJson(empty)) as Map<String, dynamic>;
      expect(emptyJson.containsKey('flags'), isFalse);
    });

    test('flags 变化进入配置指纹，顺序不抖动', () {
      final base = TvBoxConfig.fromJson(sampleMap(flags: <dynamic>['youku', 'qq']));
      final changed = TvBoxConfig.fromJson(sampleMap(flags: <dynamic>['youku']));
      final reordered =
          TvBoxConfig.fromJson(sampleMap(flags: <dynamic>['qq', 'youku']));
      expect(changed.configVersion, isNot(base.configVersion));
      expect(reordered.configVersion, base.configVersion);
    });
  });

  group('vipFlags 在 Dart 链路中透传', () {
    const MethodChannel channel = MethodChannel(CatVodApi.channelName);
    final List<MethodCall> calls = <MethodCall>[];
    TestDefaultBinaryMessenger? messenger;

    setUp(() {
      calls.clear();
      messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger!.setMockMethodCallHandler(channel, (MethodCall call) async {
        calls.add(call);
        if (call.method == 'setConfig') {
          return 1;
        }
        if (call.method == 'player') {
          // 空 url：跳过网络探测，专注验证参数透传。
          return jsonEncode(<String, Object>{'parse': 0, 'url': ''});
        }
        return null;
      });
    });

    tearDown(() {
      messenger!.setMockMethodCallHandler(channel, null);
    });

    test('CatVodApi.player 原样传入 vipFlags（含空字符串/顺序）', () async {
      final api = CatVodApi(channel: channel);
      await api.player(
        siteKey: 'demo',
        flag: 'm3u8',
        id: '101',
        vipFlags: const <String>['youku', '', 'qq'],
      );
      final player = calls.singleWhere((c) => c.method == 'player');
      final args = player.arguments as Map;
      expect(args['site'], 'demo');
      expect(args['flag'], 'm3u8');
      expect(args['id'], '101');
      expect(args['vipFlags'], <String>['youku', '', 'qq']);
    });

    test('CatVodRepository：applyConfig 的 flags → 默认 player vipFlags', () async {
      final repo = CatVodRepository(
        api: CatVodApi(channel: channel),
        routeMode: RouteMode.off,
      );
      final config = TvBoxConfig.fromJson(sampleMap(flags: <dynamic>['youku', 'qq']));
      await repo.applyConfig(config);
      expect(repo.vipFlags, <String>['youku', 'qq']);

      final setCall = calls.singleWhere((c) => c.method == 'setConfig');
      final sent = jsonDecode((setCall.arguments as Map)['config'] as String)
          as Map<String, dynamic>;
      expect(sent['flags'], <String>['youku', 'qq']);

      await repo.player(siteKey: 'demo', flag: 'm3u8', id: '101');
      final first =
          calls.lastWhere((c) => c.method == 'player').arguments as Map;
      expect(first['vipFlags'], <String>['youku', 'qq']);
    });

    test('显式 vipFlags 覆盖订阅 flags；显式空列表也不被覆盖', () async {
      final repo = CatVodRepository(
        api: CatVodApi(channel: channel),
        routeMode: RouteMode.off,
      );
      await repo.applyConfig(
        TvBoxConfig.fromJson(sampleMap(flags: <dynamic>['youku'])),
      );

      await repo.player(
        siteKey: 'demo',
        flag: 'm3u8',
        id: '101',
        vipFlags: const <String>['custom-a', 'custom-b'],
      );
      var args = calls.lastWhere((c) => c.method == 'player').arguments as Map;
      expect(args['vipFlags'], <String>['custom-a', 'custom-b']);

      await repo.player(
        siteKey: 'demo',
        flag: 'm3u8',
        id: '101',
        vipFlags: const <String>[],
      );
      args = calls.lastWhere((c) => c.method == 'player').arguments as Map;
      expect(args['vipFlags'], isEmpty);
    });

    test('未 applyConfig 时默认空列表，不会发 null', () async {
      final repo = CatVodRepository(
        api: CatVodApi(channel: channel),
        routeMode: RouteMode.off,
      );
      await repo.player(siteKey: 'demo', flag: 'm3u8', id: '101');
      final args =
          calls.lastWhere((c) => c.method == 'player').arguments as Map;
      expect(args['vipFlags'], isEmpty);
      expect(args['vipFlags'], isNotNull);
    });

    test('JsSiteClient.play 把 vipFlags 作为第三参传给 JS（默认空数组）', () async {
      final engine = _CapturingEngine();
      final client = await JsSiteClient.open(
        site: const TvBoxSite(
          key: 'demo_js',
          name: 'Demo JS',
          type: 4,
          api: 'https://stub.local/demo.js',
        ),
        cache: JsScriptCache(
          fetcher: _StaticScriptFetcher(),
          cacheDir: Directory.systemTemp.createTempSync('m3_b1_js_'),
        ),
        engineFactory: () => engine,
        loadHostLibs: false,
      );
      addTearDown(client.dispose);

      await client.play('m3u8', ' 101 ', const <String>['youku', 'qq']);
      await client.play('mp4', '102');

      expect(engine.actions, <String>['playerContent', 'playerContent']);
      expect(engine.argLists[0][0], 'm3u8');
      expect(engine.argLists[0][1], '101');
      expect(engine.argLists[0][2], <String>['youku', 'qq']);
      expect(engine.argLists[1][0], 'mp4');
      expect(engine.argLists[1][1], '102');
      expect(engine.argLists[1][2], <String>[]);
    });
  });
}
