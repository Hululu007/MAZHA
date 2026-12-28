import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/pan_qr_http.dart';
import 'package:m3_catvod/data/native_pan_qr.dart';
import 'package:m3_catvod/data/pan_qr_provider.dart';
import 'package:m3_catvod/tvbox/tvbox_http_runtime.dart';
import 'package:m3_catvod/tvbox/tvbox_network_guard.dart';

class _FakeQrHttp implements PanQrHttp {
  final Map<String, List<PanQrHttpResponse>> _queues =
      <String, List<PanQrHttpResponse>>{};
  final Map<String, String> _cookies = <String, String>{};
  final Map<String, String> seenCookies = <String, String>{};

  void enqueue(String host, String path, PanQrHttpResponse response) {
    (_queues['$host$path'] ??= <PanQrHttpResponse>[]).add(response);
  }

  @override
  Map<String, String> get cookies => _cookies;

  @override
  void clearSession() => _cookies.clear();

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
    final String key = '${uri.host}${uri.path}';
    String cookieHeader = '';
    for (final MapEntry<String, String> entry in headers.entries) {
      if (entry.key.toLowerCase() == 'cookie') {
        cookieHeader = entry.value;
        break;
      }
    }
    seenCookies[key] = cookieHeader;
    final List<PanQrHttpResponse>? queue = _queues[key];
    if (queue == null || queue.isEmpty) {
      throw StateError('unexpected request: $key');
    }
    final PanQrHttpResponse response = queue.length == 1
        ? queue.first
        : queue.removeAt(0);
    for (final String raw in response.setCookies) {
      final String first = raw.split(';').first.trim();
      final int eq = first.indexOf('=');
      if (eq <= 0) {
        continue;
      }
      final String name = first.substring(0, eq).trim();
      final String value = first.substring(eq + 1).trim();
      if (value.isEmpty || value.toLowerCase() == 'deleted') {
        _cookies.remove(name);
      } else {
        _cookies[name] = value;
      }
    }
    return response;
  }
}

PanQrHttpResponse _json(
  String host,
  Object body, {
  Map<String, List<String>> headers = const <String, List<String>>{},
}) {
  return PanQrHttpResponse(
    uri: Uri.https(host, '/'),
    statusCode: 200,
    bytes: utf8.encode(jsonEncode(body)),
    headers: headers,
  );
}

_FakeQrHttp _baiduHttp({
  required Map<String, Object?> exchangeBody,
  Map<String, List<String>> exchangeHeaders = const <String, List<String>>{},
  Map<String, Object?>? panRootBody,
  Map<String, List<String>> panRootHeaders = const <String, List<String>>{},
  Map<String, Object?>? diskHomeBody,
  Map<String, List<String>>? diskHomeHeaders,
  Map<String, Object?>? loginStatusBody,
  Map<String, List<String>> loginStatusHeaders = const <String, List<String>>{},
}) {
  final _FakeQrHttp http = _FakeQrHttp();
  http.enqueue(
    'passport.baidu.com',
    '/v2/api/getqrcode',
    _json('passport.baidu.com', <String, Object>{
      'errno': 0,
      'sign': 'sign-baidu',
      'imgurl': 'https://example.test/qr.png',
    }),
  );
  http.enqueue(
    'example.test',
    '/qr.png',
    PanQrHttpResponse(
      uri: Uri.https('example.test', '/qr.png'),
      statusCode: 200,
      bytes: List<int>.filled(100, 1),
    ),
  );
  http.enqueue(
    'passport.baidu.com',
    '/channel/unicast',
    _json('passport.baidu.com', <String, Object>{
      'errno': 0,
      'channel_v': jsonEncode(<String, Object>{
        'status': 0,
        'v': 'temporary-bdussd',
      }),
    }),
  );
  http.enqueue(
    'passport.baidu.com',
    '/v3/login/main/qrbdusslogin',
    _json('passport.baidu.com', exchangeBody, headers: exchangeHeaders),
  );
  http.enqueue(
    'pan.baidu.com',
    '/',
    _json(
      'pan.baidu.com',
      panRootBody ?? <String, Object?>{'errno': 0},
      headers: panRootHeaders,
    ),
  );
  http.enqueue(
    'pan.baidu.com',
    '/disk/home',
    _json(
      'pan.baidu.com',
      diskHomeBody ?? <String, Object?>{'errno': 0},
      headers:
          diskHomeHeaders ??
          <String, List<String>>{
            'set-cookie': <String>[
              'STOKEN=pan-stoken; Path=/; Domain=.baidu.com',
            ],
          },
    ),
  );
  http.enqueue(
    'pan.baidu.com',
    '/api/loginStatus',
    _json(
      'pan.baidu.com',
      loginStatusBody ?? <String, Object?>{'errno': 0},
      headers: loginStatusHeaders,
    ),
  );
  return http;
}

void main() {
  group('P13-R3 百度扫码会话补全与保存失败分类', () {
    test('qrbdusslogin 响应体里的 session 字段会并入最终凭据', () async {
      final _FakeQrHttp http = _baiduHttp(
        exchangeBody: <String, Object?>{
          'errno': 0,
          'data': <String, Object?>{
            'session': <String, Object?>{
              'bduss': 'bduss-from-body',
              'stoken': 'stoken-from-body',
              'ptoken': 'ptoken-from-body',
            },
          },
        },
      );
      String? saved;
      final BaiduNativeQrProvider provider = BaiduNativeQrProvider(
        http: http,
        saveCredential: (String credential) async => saved = credential,
      );

      final PanQrChallenge challenge = await provider.request();
      final PanQrUpdate update = await provider.poll(challenge);

      expect(update.state, PanQrState.authorized);
      expect(update.credential, contains('BDUSS=bduss-from-body'));
      expect(update.credential, contains('STOKEN=pan-stoken'));
      expect(update.credential, isNot(contains('stoken-from-body')));
      expect(update.credential, contains('PTOKEN=ptoken-from-body'));
      expect(saved, update.credential);
    });

    test('换票时 Set-Cookie 的 BDUSS 优先，响应体只补缺失字段', () async {
      final _FakeQrHttp http = _baiduHttp(
        exchangeBody: <String, Object?>{
          'errno': 0,
          'data': <String, Object?>{
            'session': <String, Object?>{
              'bduss': 'bduss-from-body',
              'stoken': 'stoken-from-body',
              'ptoken': 'ptoken-from-body',
            },
          },
        },
        exchangeHeaders: <String, List<String>>{
          'set-cookie': <String>[
            'BDUSS=bduss-from-jar; Path=/; Domain=.baidu.com',
          ],
        },
      );
      final BaiduNativeQrProvider provider = BaiduNativeQrProvider(http: http);

      final PanQrChallenge challenge = await provider.request();
      final PanQrUpdate update = await provider.poll(challenge);

      expect(update.state, PanQrState.authorized);
      expect(update.credential, contains('BDUSS=bduss-from-jar'));
      expect(update.credential, isNot(contains('BDUSS=bduss-from-body')));
      expect(update.credential, contains('STOKEN=pan-stoken'));
      expect(update.credential, isNot(contains('stoken-from-body')));
      expect(update.credential, contains('PTOKEN=ptoken-from-body'));
    });

    test('只有 BDUSS 时带合并 Cookie 调用 loginStatus 并吸收 STOKEN', () async {
      final _FakeQrHttp http = _baiduHttp(
        exchangeBody: <String, Object?>{
          'errno': 0,
          'data': <String, Object?>{'bduss': 'bduss-only'},
        },
        diskHomeHeaders: const <String, List<String>>{},
        loginStatusBody: <String, Object?>{
          'errno': 0,
          'data': <String, Object?>{'stoken': 'stoken-from-status'},
        },
      );
      final BaiduNativeQrProvider provider = BaiduNativeQrProvider(http: http);

      final PanQrChallenge challenge = await provider.request();
      final PanQrUpdate update = await provider.poll(challenge);

      expect(update.state, PanQrState.authorized);
      expect(update.credential, contains('BDUSS=bduss-only'));
      expect(update.credential, contains('STOKEN=stoken-from-status'));
      expect(
        http.seenCookies['pan.baidu.com/api/loginStatus'],
        contains('BDUSS=bduss-only'),
      );
    });

    test('网盘首页 Set-Cookie 的 STOKEN 覆盖换票响应体且同名 Cookie 去重', () async {
      final _FakeQrHttp http = _baiduHttp(
        exchangeBody: <String, Object?>{
          'errno': 0,
          'data': <String, Object?>{
            'session': <String, Object?>{
              'bduss': 'bduss-ok',
              'stoken': 'passport-stoken',
              'ptoken': 'ptoken-ok',
            },
          },
        },
      );
      final BaiduNativeQrProvider provider = BaiduNativeQrProvider(http: http);

      final PanQrChallenge challenge = await provider.request();
      final PanQrUpdate update = await provider.poll(challenge);

      expect(update.state, PanQrState.authorized);
      final List<String> stok = RegExp(
        'stoken=',
        caseSensitive: false,
      ).allMatches(update.credential).map((Match m) => m.group(0)!).toList();
      expect(stok.length, 1);
      expect(update.credential, contains('STOKEN=pan-stoken'));
      expect(update.credential, isNot(contains('passport-stoken')));
    });

    test('访问网盘首页时不带旧 STOKEN，并吸收 pan 域新 STOKEN', () async {
      final _FakeQrHttp http = _baiduHttp(
        exchangeBody: <String, Object?>{
          'errno': 0,
          'data': <String, Object?>{
            'session': <String, Object?>{
              'bduss': 'bduss-ok',
              'stoken': 'passport-stoken',
              'ptoken': 'ptoken-ok',
            },
          },
        },
        diskHomeHeaders: <String, List<String>>{
          'set-cookie': <String>[
            'STOKEN=pan-stoken; Path=/; Domain=.baidu.com',
          ],
        },
      );
      final BaiduNativeQrProvider provider = BaiduNativeQrProvider(http: http);

      final PanQrChallenge challenge = await provider.request();
      final PanQrUpdate update = await provider.poll(challenge);

      expect(update.state, PanQrState.authorized);
      expect(update.credential, contains('BDUSS=bduss-ok'));
      expect(update.credential, contains('STOKEN=pan-stoken'));
      expect(update.credential, isNot(contains('passport-stoken')));
      final String panRootCookie = http.seenCookies['pan.baidu.com/'] ?? '';
      expect(panRootCookie, contains('BDUSS=bduss-ok'));
      expect(panRootCookie, isNot(contains('STOKEN=')));
      final String diskHomeCookie =
          http.seenCookies['pan.baidu.com/disk/home'] ?? '';
      expect(diskHomeCookie, contains('BDUSS=bduss-ok'));
      expect(diskHomeCookie, isNot(contains('STOKEN=')));
      final List<String> stok = RegExp(
        'stoken=',
        caseSensitive: false,
      ).allMatches(update.credential).map((Match m) => m.group(0)!).toList();
      expect(stok.length, 1);
    });

    test('保存异常的可恢复分类会传给 UI，而不是被糊成通用保存失败', () async {
      final _FakeQrHttp http = _baiduHttp(
        exchangeBody: <String, Object?>{
          'errno': 0,
          'data': <String, Object?>{
            'session': <String, Object?>{
              'bduss': 'bduss-ok',
              'stoken': 'stoken-ok',
            },
          },
        },
      );
      final BaiduNativeQrProvider provider = BaiduNativeQrProvider(
        http: http,
        saveCredential: (String credential) async {
          throw const PanQrCredentialSaveException(
            providerId: 'baidu',
            stage: 'readback',
            detail: 'mismatch after write',
            userMessage: '登录成功，但保存后校验凭据失败，请重试',
          );
        },
      );

      final PanQrChallenge challenge = await provider.request();
      final PanQrUpdate update = await provider.poll(challenge);

      expect(update.state, PanQrState.failed);
      expect(update.message, '登录成功，但保存后校验凭据失败，请重试');
    });
  });

  test('受保护 HTTP 客户端关闭自动重定向时保留 302 响应并吸收 Cookie', () async {
    HttpOverrides.global = null;
    final HttpServer server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    addTearDown(() => server.close(force: true));
    server.listen((HttpRequest request) async {
      if (request.uri.path == '/redirect') {
        request.response.statusCode = 302;
        request.response.headers.set('location', '/target');
        request.response.headers.add('set-cookie', 'STOKEN=pan-stoken; Path=/');
        request.response.write('redirect-body');
      } else {
        request.response.write('target');
      }
      await request.response.close();
    });
    final TvBoxHttpClient client = TvBoxHttpClient(
      guard: const TvBoxNetworkGuard(allowPrivate: true),
    );
    final Uri redirect = Uri.parse('http://127.0.0.1:${server.port}/redirect');

    final HttpResponseData response = await client.request(
      redirect,
      siteKey: 'p13-redirect',
      followRedirects: false,
    );

    expect(response.statusCode, 302);
    expect(response.headers.value('location'), '/target');
    expect(response.text, 'redirect-body');
    expect(
      client.cookies.headerFor('p13-redirect', redirect),
      contains('STOKEN=pan-stoken'),
    );
  });
}
