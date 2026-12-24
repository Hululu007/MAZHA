// P10-G：站源（TVBox/FongMi 兼容 Spider）返回本机代理交接地址时的播放链路。
//
// 真实故障：某 TVBox 兼容守护站源 playerContent 返回
//   http://127.0.0.1:9978/proxy?do=m3u8&url=<上游清单>&seg=1
// Dart 把它当成外部媒体地址做 SSRF 决策，ProxySecurity 拦截 127.0.0.0/8，
// 用户看到「媒体地址未通过安全校验（blocked address 127.0.0.0/8），已停止加载。」
//
// 本文件验证「窄口径」修复：
// 1. 只接受「回环主机 + 当前运行端口 + /proxy + do=m3u8|mpd + 已注册清单/分片能力」；
// 2. 交接后不再做 decision / 二次代理，kind 正确、请求头保留、HLS 提示仍可给出；
// 3. 其它回环地址（错端口、错路径、do=segment/danmu、缺能力、未就绪）继续被安全拦截；
// 4. 普通外部 HTTPS 地址仍走原有代理决策路径（回归）。
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';

import 'package:m3_catvod/catvod/catvod_api.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/catvod/catvod_repository.dart';
import 'package:m3_catvod/catvod/kernel_route.dart';
import 'package:m3_catvod/catvod/media_plan.dart';
import 'package:m3_catvod/ui/player/controller/player_facade.dart';

const String _upstream = 'https://media.example.test/video/demo/index.m3u8';

String _guardUrl({
  String host = '127.0.0.1',
  int port = 9978,
  String path = '/proxy',
  String query = '',
}) {
  final String encoded = Uri.encodeComponent(_upstream);
  final String q = query.isNotEmpty ? query : 'do=m3u8&url=$encoded&seg=1';
  return 'http://$host:$port$path?$q';
}

String _playerJson(String url, {Map<String, String>? header}) =>
    jsonEncode(<String, Object?>{'parse': 0, 'url': url, 'header': ?header});

ProxyStatus _status({bool ready = true, int port = 9978, Set<String>? caps}) =>
    ProxyStatus(
      ready: ready,
      port: port,
      bind: '127.0.0.1',
      caps: caps ?? const <String>{'hls_proxy', 'dash_proxy', 'segment_proxy'},
    );

class _HandoffApi extends CatVodApi {
  _HandoffApi({required this.playerJson, this.status});

  String playerJson;
  ProxyStatus? status;
  int decisions = 0;
  int proxied = 0;
  final List<String> decisionKinds = <String>[];

  @override
  Future<String> player({
    required String siteKey,
    required String flag,
    required String id,
    List<String> vipFlags = const <String>[],
  }) async => playerJson;

  @override
  Future<ProxyStatus?> proxyStatus() async => status;

  @override
  Future<ProxyDecision?> proxyDecision(
    String url, {
    Map<String, String> headers = const <String, String>{},
    String kind = '',
    bool forceProxy = false,
  }) async {
    decisions++;
    decisionKinds.add(kind);
    return ProxyDecision(
      action: ProxyDecision.blocked,
      reason: 'blocked address 127.0.0.0/8',
      kind: kind,
      fallbackAllowed: false,
      host: '127.0.0.1',
    );
  }

  @override
  Future<String?> proxyMediaUrl(
    String url, {
    Map<String, String> headers = const <String, String>{},
    String? kind,
  }) async {
    proxied++;
    return null;
  }
}

Future<PlayerContent> _play(_HandoffApi api) {
  final CatVodRepository repo = CatVodRepository(
    api: api,
    routeMode: RouteMode.off,
  );
  return repo.player(siteKey: 'demo', flag: 'bfzym3u8', id: 'ep1');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('P10-G 本机代理交接：接受', () {
    test('do=m3u8：跳过决策与二次代理，kind=hls，HLS 提示', () async {
      final String url = _guardUrl();
      final _HandoffApi api = _HandoffApi(
        playerJson: _playerJson(url),
        status: _status(),
      );
      final PlayerContent content = await _play(api);

      expect(content.url, url);
      expect(content.transport?.kind, MediaKind.hls);
      expect(content.transport?.url, url);
      expect(content.transport?.needsProxy, isFalse);
      expect(content.transport?.proxyActive, isFalse);
      expect(content.transport?.refresh, MediaRefreshSource.siteSource);
      expect(api.decisions, 0);
      expect(api.proxied, 0);
      expect(videoFormatHintFor(url), VideoFormat.hls);
      expect(
        videoFormatHintFor(url, mediaKind: content.transport?.kind),
        VideoFormat.hls,
      );
    });

    test('do=mpd：kind=dash', () async {
      final String url = _guardUrl(
        query: 'do=mpd&url=${Uri.encodeComponent(_upstream)}',
      );
      final PlayerContent content = await _play(
        _HandoffApi(playerJson: _playerJson(url), status: _status()),
      );

      expect(content.url, url);
      expect(content.transport?.kind, MediaKind.dash);
      expect(content.transport?.needsProxy, isFalse);
      expect(
        videoFormatHintFor(url, mediaKind: content.transport?.kind),
        VideoFormat.dash,
      );
    });

    test('localhost 主机同样识别', () async {
      final String url = _guardUrl(host: 'localhost');
      final _HandoffApi api = _HandoffApi(
        playerJson: _playerJson(url),
        status: _status(),
      );
      final PlayerContent content = await _play(api);

      expect(content.url, url);
      expect(content.transport?.kind, MediaKind.hls);
      expect(api.decisions, 0);
    });

    test('请求头原样保留（Media3 继续带给本机代理）', () async {
      final String url = _guardUrl();
      final PlayerContent content = await _play(
        _HandoffApi(
          playerJson: _playerJson(
            url,
            header: const <String, String>{
              'Referer': 'https://media.example.test/',
              'User-Agent': 'P10G-UA',
            },
          ),
          status: _status(),
        ),
      );

      expect(content.header['Referer'], 'https://media.example.test/');
      expect(content.header['User-Agent'], 'P10G-UA');
      expect(
        content.transport?.headers['Referer'],
        'https://media.example.test/',
      );
      expect(content.transport?.needsProxy, isFalse);
    });

    test('重复 do：首值 m3u8 生效（与 ProxyServer.parseQuery 对齐）', () async {
      final String url = _guardUrl(
        query: 'do=m3u8&do=segment&url=${Uri.encodeComponent(_upstream)}',
      );
      final PlayerContent content = await _play(
        _HandoffApi(playerJson: _playerJson(url), status: _status()),
      );

      expect(content.transport?.kind, MediaKind.hls);
      expect(content.url, url);
    });
  });

  group('P10-G 本机代理交接：拒绝并继续安全拦截', () {
    Future<void> expectBlocked(_HandoffApi api, {required String url}) async {
      await expectLater(
        _play(api),
        throwsA(
          isA<SourcePlayException>().having(
            (SourcePlayException e) => e.message,
            'message',
            contains('媒体地址未通过安全校验'),
          ),
        ),
      );
      expect(api.decisions, 1, reason: url);
      expect(api.proxied, 0, reason: url);
    }

    test('端口不匹配', () async {
      final String url = _guardUrl(port: 9979);
      await expectBlocked(
        _HandoffApi(playerJson: _playerJson(url), status: _status(port: 9978)),
        url: url,
      );
    });

    test('路径不是 /proxy', () async {
      final String url = _guardUrl(path: '/other');
      await expectBlocked(
        _HandoffApi(playerJson: _playerJson(url), status: _status()),
        url: url,
      );
    });

    test('do=segment 不是清单交接', () async {
      final String url = _guardUrl(
        query: 'do=segment&url=${Uri.encodeComponent(_upstream)}',
      );
      await expectBlocked(
        _HandoffApi(playerJson: _playerJson(url), status: _status()),
        url: url,
      );
    });

    test('do=danmu 不进入媒体交接', () async {
      final String url = _guardUrl(
        query: 'do=danmu&act=&url=${Uri.encodeComponent(_upstream)}',
      );
      await expectBlocked(
        _HandoffApi(playerJson: _playerJson(url), status: _status()),
        url: url,
      );
    });

    test('重复 do：首值 segment 生效', () async {
      final String url = _guardUrl(
        query: 'do=segment&do=m3u8&url=${Uri.encodeComponent(_upstream)}',
      );
      await expectBlocked(
        _HandoffApi(playerJson: _playerJson(url), status: _status()),
        url: url,
      );
    });

    test('带了 do=m3u8 但缺 url 参数', () async {
      final String url = 'http://127.0.0.1:9978/proxy?do=m3u8&seg=1';
      await expectBlocked(
        _HandoffApi(playerJson: _playerJson(url), status: _status()),
        url: url,
      );
    });

    test('代理未就绪（ready=false）', () async {
      final String url = _guardUrl();
      await expectBlocked(
        _HandoffApi(
          playerJson: _playerJson(url),
          status: _status(ready: false),
        ),
        url: url,
      );
    });

    test('代理端口为 0（未启动）', () async {
      final String url = _guardUrl(port: 80);
      await expectBlocked(
        _HandoffApi(playerJson: _playerJson(url), status: _status(port: 0)),
        url: url,
      );
    });

    test('缺 hls_proxy / segment_proxy 任一能力', () async {
      for (final Set<String> caps in <Set<String>>[
        const <String>{'segment_proxy', 'dash_proxy'},
        const <String>{'hls_proxy', 'dash_proxy'},
      ]) {
        final String url = _guardUrl();
        await expectBlocked(
          _HandoffApi(
            playerJson: _playerJson(url),
            status: _status(caps: caps),
          ),
          url: url,
        );
      }
    });

    test('缺 dash_proxy 能力的 do=mpd', () async {
      final String url = _guardUrl(
        query: 'do=mpd&url=${Uri.encodeComponent(_upstream)}',
      );
      await expectBlocked(
        _HandoffApi(
          playerJson: _playerJson(url),
          status: _status(caps: const <String>{'hls_proxy', 'segment_proxy'}),
        ),
        url: url,
      );
    });

    test('代理状态不可用（null）', () async {
      final String url = _guardUrl();
      await expectBlocked(
        _HandoffApi(playerJson: _playerJson(url), status: null),
        url: url,
      );
    });
  });

  group('P10-G 回归：普通外部地址仍走原决策', () {
    test('外部 HTTPS 清单照旧调用 proxyDecision 且被拦截', () async {
      final _HandoffApi api = _HandoffApi(
        playerJson: _playerJson('https://cdn.example/media/index.m3u8'),
        status: _status(),
      );
      await expectLater(_play(api), throwsA(isA<SourcePlayException>()));
      expect(api.decisions, 1);
      expect(api.decisionKinds, <String>['hls']);
    });

    test('非本机 /proxy 的 m3u8 地址不被交接', () async {
      final _HandoffApi api = _HandoffApi(
        playerJson: _playerJson('https://cdn.example/proxy?do=m3u8&url=x'),
        status: _status(),
      );
      await expectLater(_play(api), throwsA(isA<SourcePlayException>()));
      expect(api.decisions, 1);
    });
  });
}
