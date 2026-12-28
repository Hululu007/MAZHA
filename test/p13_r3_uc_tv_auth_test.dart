import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:m3_catvod/catvod/pan_qr_http.dart';
import 'package:m3_catvod/catvod/secure_store.dart';
import 'package:m3_catvod/catvod/uc_tv_auth.dart';
import 'package:m3_catvod/data/pan_qr_provider.dart';
import 'package:m3_catvod/data/uc_tv_qr.dart';

const String _deviceId = '0123456789abcdef0123456789abcdef';
final List<int> _pngBytes = <int>[137, 80, 78, 71, 13, 10, 26, 10, 1, 2, 3];

class _Request {
  const _Request(this.uri, this.method, this.headers, this.body);

  final Uri uri;
  final String method;
  final Map<String, String> headers;
  final String? body;
}

class _FakeHttp implements PanQrHttp {
  _FakeHttp(this._handler);

  final PanQrHttpResponse Function(_Request request, int index) _handler;
  final List<_Request> requests = <_Request>[];

  @override
  Map<String, String> get cookies => const <String, String>{};

  @override
  void clearSession() {}

  @override
  Future<PanQrHttpResponse> send(
    Uri uri, {
    String method = 'GET',
    Map<String, String> headers = const <String, String>{},
    String? body,
    bool followRedirects = true,
    int maxRedirects = 6,
    Duration timeout = const Duration(seconds: 12),
  }) async {
    final _Request request = _Request(
      uri,
      method.toUpperCase(),
      Map<String, String>.unmodifiable(headers),
      body,
    );
    final int index = requests.length;
    requests.add(request);
    return _handler(request, index);
  }
}

PanQrHttpResponse _json(String text, {int status = 200, Uri? uri}) {
  return PanQrHttpResponse(
    uri: uri ?? Uri.parse('https://example.invalid'),
    statusCode: status,
    bytes: utf8.encode(text),
  );
}

class _FakeStore implements SecureKeyValueStore {
  final Map<String, String> values = <String, String>{};
  Object? failRead;
  Object? failWrite;

  @override
  bool get isHardwareBacked => true;

  @override
  Future<String?> read(String key) async {
    final Object? failure = failRead;
    if (failure != null) {
      throw failure;
    }
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    final Object? failure = failWrite;
    if (failure != null) {
      throw failure;
    }
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

UcTvSession _session({
  String access = 'old-access',
  String refresh = 'old-refresh',
}) {
  return UcTvSession(
    accessToken: access,
    refreshToken: refresh,
    deviceId: _deviceId,
    expiresAt: 0,
  );
}

void main() {
  group('UC TV 官方接口', () {
    test('二维码请求与轮询使用签名头，二维码字节可解码', () async {
      late String firstQuery;
      final _FakeHttp http = _FakeHttp((_Request request, int index) {
        if (request.uri.path == '/oauth/authorize') {
          firstQuery = request.uri.query;
          return _json(
            jsonEncode(<String, Object>{
              'status': 0,
              'qr_data': base64Encode(_pngBytes),
              'query_token': 'query-token-1',
            }),
            uri: request.uri,
          );
        }
        if (request.uri.path == '/oauth/code') {
          return _json(
            jsonEncode(<String, Object>{'status': -1, 'errno': 11003}),
            status: 400,
            uri: request.uri,
          );
        }
        fail('unexpected path ${request.uri.path}');
      });
      final UcTvAuthClient client = UcTvAuthClient(
        http: http,
        now: () => DateTime.fromMillisecondsSinceEpoch(1700000000000),
      );

      final UcTvQrTicket ticket = await client.requestQrCode(
        deviceId: _deviceId,
      );
      expect(ticket.imageBytes, Uint8List.fromList(_pngBytes));
      expect(ticket.queryToken, 'query-token-1');
      expect(http.requests.first.uri.host, 'open-api-drive.uc.cn');
      expect(firstQuery, contains('client_id=$kUcTvClientId'));
      expect(firstQuery, contains('device_id=$_deviceId'));
      expect(firstQuery, contains('qrcode=1'));
      expect(firstQuery, contains('req_id='));
      expect(http.requests.first.headers['x-pan-token'], hasLength(64));
      expect(http.requests.first.headers['x-pan-client-id'], kUcTvClientId);

      final String? pending = await client.pollCode(
        queryToken: ticket.queryToken,
        deviceId: _deviceId,
      );
      expect(pending, isNull);
      expect(
        http.requests.last.uri.query,
        contains('query_token=query-token-1'),
      );
    });

    test('授权 code 用 POST 换 token，不把 token 放进请求 URL', () async {
      final _FakeHttp http = _FakeHttp((_Request request, int index) {
        expect(request.method, 'POST');
        expect(request.uri.toString(), '$kUcTvCodeApi/token');
        final Map<String, dynamic> body =
            jsonDecode(request.body ?? '{}') as Map<String, dynamic>;
        expect(body['code'], 'auth-code');
        expect(body['device_id'], _deviceId);
        return _json(
          jsonEncode(<String, Object>{
            'code': 200,
            'data': <String, Object>{
              'access_token': 'access-1',
              'refresh_token': 'refresh-1',
              'expires_in': 3600,
              'scope': 'netdisk',
            },
          }),
          uri: request.uri,
        );
      });
      final UcTvAuthClient client = UcTvAuthClient(
        http: http,
        now: () => DateTime.fromMillisecondsSinceEpoch(1700000000000),
      );

      final UcTvSession session = await client.exchangeCode(
        code: 'auth-code',
        deviceId: _deviceId,
      );
      expect(session.accessToken, 'access-1');
      expect(session.refreshToken, 'refresh-1');
      expect(session.deviceId, _deviceId);
      expect(session.expiresAt, 1700000000000 + 3600 * 1000);
      expect(session.scope, 'netdisk');
      expect(http.requests.last.uri.query, isEmpty);
      expect(http.requests.last.uri.toString(), isNot(contains('access-1')));
    });

    test('过期会话先刷新再 probe，刷新令牌轮换后可替换', () async {
      int userCalls = 0;
      final _FakeHttp http = _FakeHttp((_Request request, int index) {
        if (request.uri.path == '/user') {
          userCalls += 1;
          if (request.uri.queryParameters['access_token'] != 'new-access') {
            return _json(
              jsonEncode(<String, Object>{'status': -1, 'errno': 10001}),
              uri: request.uri,
            );
          }
          return _json(
            jsonEncode(<String, Object>{'status': 0, 'errno': 0}),
            uri: request.uri,
          );
        }
        if (request.uri.toString().endsWith('/ucdrive/token')) {
          final Map<String, dynamic> body =
              jsonDecode(request.body ?? '{}') as Map<String, dynamic>;
          expect(body['refresh_token'], 'old-refresh');
          return _json(
            jsonEncode(<String, Object>{
              'code': 200,
              'data': <String, Object>{
                'access_token': 'new-access',
                'refresh_token': 'new-refresh',
                'expires_in': 7200,
              },
            }),
            uri: request.uri,
          );
        }
        fail('unexpected ${request.uri}');
      });
      final UcTvAuthClient client = UcTvAuthClient(
        http: http,
        now: () => DateTime.fromMillisecondsSinceEpoch(1700000000000),
      );
      final UcTvSession old = const UcTvSession(
        accessToken: 'old-access',
        refreshToken: 'old-refresh',
        deviceId: _deviceId,
        expiresAt: 1700000000000 - 1000,
      );

      final UcTvSession session = await client.ensureValid(old);
      expect(session.accessToken, 'new-access');
      expect(session.refreshToken, 'new-refresh');
      expect(session.expiresAt, 1700000000000 + 7200 * 1000);
      expect(userCalls, 1);
      expect(http.requests.last.uri.path, '/user');
    });

    test('probe 网络未知抛 validate，不把网络错误当登出', () async {
      final _FakeHttp http = _FakeHttp((_Request request, int index) {
        return _json('bad gateway', status: 502, uri: request.uri);
      });
      final UcTvAuthClient client = UcTvAuthClient(
        http: http,
        now: () => DateTime.fromMillisecondsSinceEpoch(1700000000000),
      );
      await expectLater(
        client.ensureValid(_session()),
        throwsA(
          isA<UcTvAuthException>().having(
            (UcTvAuthException error) => error.stage,
            'stage',
            'validate',
          ),
        ),
      );
      expect(http.requests, hasLength(1));
    });
  });

  group('UC TV 存储与扫码 Provider', () {
    test('设备 ID 稳定、32 位十六进制；会话保存回读一致', () async {
      final _FakeStore store = _FakeStore();
      final UcTvCredentialsStore credentials = UcTvCredentialsStore(
        store: store,
      );
      final String first = await credentials.deviceId();
      final String second = await credentials.deviceId();
      expect(first, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(second, first);

      final UcTvSession session = _session();
      await credentials.save(session);
      expect(await credentials.load(), session);
      await credentials.clear();
      expect(await credentials.load(), isNull);
    });

    test('会话损坏/读取失败显式报错，不当成未登录', () async {
      final _FakeStore store = _FakeStore();
      store.values[UcTvCredentialsStore.kSessionKey] = 'not-json';
      final UcTvCredentialsStore credentials = UcTvCredentialsStore(
        store: store,
      );
      await expectLater(
        credentials.load(),
        throwsA(
          isA<UcTvAuthException>().having(
            (UcTvAuthException error) => error.detail,
            'detail',
            'session corrupt',
          ),
        ),
      );

      store.values.remove(UcTvCredentialsStore.kSessionKey);
      store.failRead = StateError('keystore down');
      await expectLater(
        credentials.load(),
        throwsA(
          isA<UcTvAuthException>().having(
            (UcTvAuthException error) => error.stage,
            'stage',
            'storage',
          ),
        ),
      );
    });

    test('扫码 Provider：pending → authorized 后真实读回凭据，注销清空', () async {
      final _FakeStore store = _FakeStore();
      int polls = 0;
      final _FakeHttp http = _FakeHttp((_Request request, int index) {
        if (request.uri.path == '/oauth/authorize') {
          return _json(
            jsonEncode(<String, Object>{
              'status': 0,
              'qr_data': base64Encode(_pngBytes),
              'query_token': 'qt-1',
            }),
            uri: request.uri,
          );
        }
        if (request.uri.path == '/oauth/code') {
          polls += 1;
          if (polls == 1) {
            return _json(
              jsonEncode(<String, Object>{'status': -1, 'errno': 11003}),
              uri: request.uri,
            );
          }
          return _json(
            jsonEncode(<String, Object>{
              'status': 0,
              'errno': 0,
              'code': 'c-1',
            }),
            uri: request.uri,
          );
        }
        if (request.uri.toString().endsWith('/ucdrive/token')) {
          return _json(
            jsonEncode(<String, Object>{
              'code': 200,
              'data': <String, Object>{
                'access_token': 'a-1',
                'refresh_token': 'r-1',
                'expires_in': 3600,
              },
            }),
            uri: request.uri,
          );
        }
        if (request.uri.path == '/user') {
          return _json(
            jsonEncode(<String, Object>{'status': 0, 'errno': 0}),
            uri: request.uri,
          );
        }
        fail('unexpected ${request.uri}');
      });
      final UcTvQrProvider provider = UcTvQrProvider(
        client: UcTvAuthClient(
          http: http,
          now: () => DateTime.fromMillisecondsSinceEpoch(1700000000000),
        ),
        store: UcTvCredentialsStore(store: store),
        now: () => DateTime.fromMillisecondsSinceEpoch(1700000000000),
      );

      final PanQrChallenge challenge = await provider.request();
      expect(challenge.providerId, 'ucTv');
      expect(challenge.qrImageBytes, Uint8List.fromList(_pngBytes));
      expect(challenge.token, 'qt-1');
      expect(challenge.scanHint, contains('UC 浏览器'));

      final PanQrUpdate pending = await provider.poll(challenge);
      expect(pending.state, PanQrState.pending);
      final PanQrUpdate authorized = await provider.poll(challenge);
      expect(authorized.state, PanQrState.authorized);
      expect(await provider.hasCredential(), isTrue);
      final UcTvSession? saved = await UcTvCredentialsStore(store: store)
          .load();
      expect(saved?.accessToken, 'a-1');
      expect(saved?.refreshToken, 'r-1');

      await provider.signOut();
      expect(await provider.hasCredential(), isFalse);
    });
  });

  group('固定主机传输', () {
    test('拒绝非 HTTPS 与非白名单域名，且不发起连接', () async {
      final DirectHttpsPanQrHttp http = DirectHttpsPanQrHttp(
        allowedHosts: <String>['open-api-drive.uc.cn'],
      );
      await expectLater(
        http.send(Uri.parse('http://open-api-drive.uc.cn/oauth/authorize')),
        throwsA(isA<PanQrHttpException>()),
      );
      await expectLater(
        http.send(Uri.parse('https://api.extscreen.com/ucdrive/token')),
        throwsA(isA<PanQrHttpException>()),
      );
      await expectLater(
        http.send(Uri.parse('https://attacker.example/oauth/authorize')),
        throwsA(isA<PanQrHttpException>()),
      );
      expect(http.cookies, isEmpty);
    });
  });
}
