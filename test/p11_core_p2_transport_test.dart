import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/js/js_http_transport.dart';
import 'package:m3_catvod/catvod/js/js_spider_engine.dart';
import 'package:m3_catvod/tvbox/tvbox_http_runtime.dart';
import 'package:m3_catvod/tvbox/tvbox_network_guard.dart';

class _SeenRequest {
  _SeenRequest(this.method, this.path, this.body, this.headers);

  final String method;
  final String path;
  final String body;
  final Map<String, String> headers;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  late HttpServer server;
  late Uri base;
  final List<_SeenRequest> seen = <_SeenRequest>[];

  setUp(() async {
    seen.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    base = Uri.parse('http://127.0.0.1:${server.port}');
    server.listen((HttpRequest request) async {
      final String body = await utf8.decoder.bind(request).join();
      final Map<String, String> headers = <String, String>{};
      request.headers.forEach((String name, List<String> values) {
        headers[name.toLowerCase()] = values.join(', ');
      });
      seen.add(_SeenRequest(request.method, request.uri.path, body, headers));
      if (request.uri.path == '/cookie') {
        request.response.headers.add('set-cookie', 'sid=abc; Path=/');
        request.response.write('cookie-set');
      } else if (request.uri.path == '/echo') {
        request.response.statusCode = 201;
        request.response.headers.set('x-server', 'ok');
        request.response.write(
          jsonEncode(<String, Object?>{
            'method': request.method,
            'body': body,
            'x-test': request.headers.value('x-test'),
            'cookie': request.headers.value('cookie'),
          }),
        );
      } else if (request.uri.path == '/redirect302') {
        request.response.statusCode = 302;
        request.response.headers.set('location', '/echo');
      } else {
        request.response.statusCode = 404;
        request.response.write('not-found');
      }
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  TvBoxHttpClient guardedClient() =>
      TvBoxHttpClient(guard: const TvBoxNetworkGuard(allowPrivate: true));

  test('通用 request 携带原始 POST body 与请求头并返回真实状态码', () async {
    final HttpResponseData response = await guardedClient().request(
      base.resolve('/echo'),
      siteKey: 'site-a',
      method: 'POST',
      headers: <String, String>{'X-Test': 'v1', 'Content-Type': 'text/plain'},
      body: 'payload',
    );
    expect(response.statusCode, 201);
    expect(response.headers.value('x-server'), 'ok');
    expect(response.text, contains('"method":"POST"'));
    expect(response.text, contains('"body":"payload"'));
    expect(seen.single.method, 'POST');
    expect(seen.single.body, 'payload');
    expect(seen.single.headers['x-test'], 'v1');
    expect(seen.single.headers['content-type'], 'text/plain');
  });

  test('POST 遇 302 重定向后转为 GET 并去掉 body 与 content-type', () async {
    final HttpResponseData response = await guardedClient().request(
      base.resolve('/redirect302'),
      siteKey: 'site-a',
      method: 'POST',
      headers: <String, String>{'X-Test': 'v1', 'Content-Type': 'text/plain'},
      body: 'payload',
    );
    expect(response.statusCode, 201);
    expect(seen.length, 2);
    expect(seen.first.method, 'POST');
    expect(seen.first.body, 'payload');
    expect(seen.last.method, 'GET');
    expect(seen.last.path, '/echo');
    expect(seen.last.body, isEmpty);
    expect(seen.last.headers['content-type'], isNull);
    expect(seen.last.headers['x-test'], 'v1');
  });

  test('JS 取回器保留真实状态码/响应头，并复用 CookieJar', () async {
    final JsHttpFetcher fetch = createTvBoxJsHttpFetcher(
      siteKey: 'site-a',
      client: guardedClient(),
    );
    final JsHttpResponse cookieResponse = await fetch(
      JsHttpRequest(
        key: 'GET ${base.resolve('/cookie')}',
        method: 'GET',
        url: base.resolve('/cookie').toString(),
        body: '',
      ),
    );
    expect(cookieResponse.statusCode, 200);
    expect(cookieResponse.body, 'cookie-set');

    final JsHttpResponse socketEcho = await fetch(
      JsHttpRequest(
        key: 'POST ${base.resolve('/echo')}',
        method: 'POST',
        url: base.resolve('/echo').toString(),
        body: 'payload',
        headers: const <String, String>{
          'X-Test': 'v1',
          'Cookie': 'sid=explicit',
        },
      ),
    );
    expect(socketEcho.statusCode, 201);
    expect(socketEcho.headers['x-server'], 'ok');
    expect(socketEcho.body, contains('"body":"payload"'));
    expect(seen.last.headers['x-test'], 'v1');
    expect(seen.last.headers['cookie'], 'sid=explicit; sid=abc');
  });

  test('JS http() 经受保护取回器重放后拿到真实状态与响应头', () async {
    final JsSpiderEngine engine = JsSpiderEngine();
    addTearDown(engine.dispose);
    final String echoUrl = base.resolve('/echo').toString();
    engine.load('''
module.exports = {
  homeContent: function() {
    var r = http('$echoUrl', {
      method: 'POST',
      body: 'payload',
      headers: {'X-Test': 'v1'}
    });
    return JSON.stringify({
      status: r.status,
      code: r.code,
      ok: r.ok,
      content: r.content,
      server: r.headers['x-server']
    });
  }
};
''');
    final String out = await engine.invokeWithHttp(
      'homeContent',
      const <Object?>[],
      fetcher: createTvBoxJsHttpFetcher(
        siteKey: 'site-a',
        client: guardedClient(),
      ),
    );
    final Map<String, dynamic> parsed = jsonDecode(out) as Map<String, dynamic>;
    expect(parsed['status'], 201);
    expect(parsed['code'], 201);
    expect(parsed['ok'], isTrue);
    expect(parsed['server'], 'ok');
    expect(parsed['content'], contains('"body":"payload"'));
  });
}
