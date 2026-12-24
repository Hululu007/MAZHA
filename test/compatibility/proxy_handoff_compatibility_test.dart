// P10-H H10: proxy hand-off compatibility regression (P10-G contract).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/catvod_api.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/catvod/catvod_repository.dart';
import 'package:m3_catvod/catvod/kernel_route.dart';
import 'package:m3_catvod/catvod/media_plan.dart';

const String _upstream = 'https://media.example.test/video/demo/index.m3u8';

class _HandoffApi extends CatVodApi {
  _HandoffApi({required this.playerJson, this.status});

  String playerJson;
  ProxyStatus? status;
  int decisions = 0;
  int proxied = 0;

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

ProxyStatus _status({bool ready = true, int port = 9978, Set<String>? caps}) =>
    ProxyStatus(
      ready: ready,
      port: port,
      bind: '127.0.0.1',
      caps: caps ?? const <String>{'hls_proxy', 'dash_proxy', 'segment_proxy'},
    );

Future<PlayerContent> _play(_HandoffApi api) {
  final CatVodRepository repo = CatVodRepository(
    api: api,
    routeMode: RouteMode.off,
  );
  return repo.player(siteKey: 'demo', flag: 'demo-line', id: 'ep1');
}

String _handoffUrl(
  String doValue, {
  String host = '127.0.0.1',
  int port = 9978,
}) {
  final String encoded = Uri.encodeComponent(_upstream);
  return 'http://$host:$port/proxy?do=$doValue&url=$encoded&seg=1';
}

String _playerJson(String url) =>
    jsonEncode(<String, Object?>{'parse': 0, 'url': url});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ProxyHandoffCompatibility', () {
    test(
      'do=m3u8 local hand-off is accepted without a second proxy decision',
      () async {
        final String url = _handoffUrl('m3u8');
        final _HandoffApi api = _HandoffApi(
          playerJson: _playerJson(url),
          status: _status(),
        );
        final PlayerContent content = await _play(api);
        expect(content.url, url);
        expect(content.transport?.kind, MediaKind.hls);
        expect(content.transport?.needsProxy, isFalse);
        expect(api.decisions, 0);
        expect(api.proxied, 0);
      },
    );

    test(
      'do=mpd local hand-off is accepted as DASH with localhost alias',
      () async {
        final String url = _handoffUrl('mpd', host: 'localhost');
        final _HandoffApi api = _HandoffApi(
          playerJson: _playerJson(url),
          status: _status(),
        );
        final PlayerContent content = await _play(api);
        expect(content.transport?.kind, MediaKind.dash);
        expect(content.transport?.needsProxy, isFalse);
        expect(api.decisions, 0);
      },
    );

    test(
      'a loopback URL on the wrong port stays blocked by security decision',
      () async {
        final _HandoffApi api = _HandoffApi(
          playerJson: _playerJson(_handoffUrl('m3u8', port: 9999)),
          status: _status(),
        );
        await expectLater(_play(api), throwsA(isA<SourcePlayException>()));
        expect(api.decisions, greaterThanOrEqualTo(1));
        expect(api.proxied, 0);
      },
    );

    test('missing segment capability keeps local hand-off blocked', () async {
      final _HandoffApi api = _HandoffApi(
        playerJson: _playerJson(_handoffUrl('m3u8')),
        status: _status(caps: const <String>{'hls_proxy', 'dash_proxy'}),
      );
      await expectLater(_play(api), throwsA(isA<SourcePlayException>()));
      expect(api.decisions, greaterThanOrEqualTo(1));
    });
  });
}
