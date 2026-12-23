import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:m3_catvod/tvbox/trusted_proxy_policy.dart';
import 'package:m3_catvod/tvbox/tvbox_http_runtime.dart';
import 'package:m3_catvod/tvbox/tvbox_network_guard.dart';

void main() {
  tearDown(TrustedProxyRuntime.reset);

  group('trusted proxy policy validation', () {
    test('default policy is disabled and valid', () {
      expect(TrustedProxyPolicy.disabled.enabled, isFalse);
      expect(TrustedProxyPolicy.disabled.isValid, isTrue);
      expect(TrustedProxyPolicy.disabled.ruleForHost('example.test'), isNull);
    });

    test('rejects whole fake-IP range and broad prefixes', () {
      const TrustedProxyPolicy broad = TrustedProxyPolicy(
        enabled: true,
        rules: <TrustedProxyRule>[
          TrustedProxyRule(
            host: 'example.test',
            cidrs: <String>['198.18.0.0/15'],
          ),
        ],
      );
      expect(broad.validate(), isNotEmpty);
      const TrustedProxyPolicy medium = TrustedProxyPolicy(
        enabled: true,
        rules: <TrustedProxyRule>[
          TrustedProxyRule(
            host: 'example.test',
            cidrs: <String>['198.18.0.0/23'],
          ),
        ],
      );
      expect(medium.validate(), isNotEmpty);
    });

    test('accepts narrow fake-IP mapping for exact host', () {
      const TrustedProxyPolicy policy = TrustedProxyPolicy(
        enabled: true,
        proxyHost: '127.0.0.1',
        proxyPort: 7890,
        rules: <TrustedProxyRule>[
          TrustedProxyRule(
            host: 'Example.Test',
            cidrs: <String>['198.18.0.6/32', '198.19.1.0/24'],
          ),
        ],
      );
      expect(policy.validate(), isEmpty);
      expect(policy.allowsHost('example.test'), isTrue);
      expect(policy.allowsHost('other.test'), isFalse);
      expect(
        policy.allowsResolvedAddress(
          'example.test',
          InternetAddress('198.18.0.6'),
        ),
        isTrue,
      );
      expect(
        policy.allowsResolvedAddress(
          'example.test',
          InternetAddress('198.18.0.7'),
        ),
        isFalse,
      );
    });

    test('rejects non-literal or public proxy hosts and empty rules', () {
      const TrustedProxyPolicy hostname = TrustedProxyPolicy(
        enabled: true,
        proxyHost: 'localhost',
        rules: <TrustedProxyRule>[
          TrustedProxyRule(host: 'example.test', cidrs: <String>['198.18.0.6/32']),
        ],
      );
      expect(hostname.validate(), isNotEmpty);
      const TrustedProxyPolicy publicIp = TrustedProxyPolicy(
        enabled: true,
        proxyHost: '1.1.1.1',
        rules: <TrustedProxyRule>[
          TrustedProxyRule(host: 'example.test', cidrs: <String>['198.18.0.6/32']),
        ],
      );
      expect(publicIp.validate(), isNotEmpty);
      const TrustedProxyPolicy noRules = TrustedProxyPolicy(enabled: true);
      expect(noRules.validate(), isNotEmpty);
    });

    test('peer and endpoint matching is exact', () {
      const TrustedProxyPolicy policy = TrustedProxyPolicy(
        enabled: true,
        proxyHost: '127.0.0.1',
        proxyPort: 7890,
        rules: <TrustedProxyRule>[
          TrustedProxyRule(host: 'example.test', cidrs: <String>['198.18.0.6/32']),
        ],
      );
      expect(policy.matchesPeer(InternetAddress.loopbackIPv4), isTrue);
      expect(policy.matchesPeer(InternetAddress.loopbackIPv6), isFalse);
      expect(policy.matchesProxyEndpoint('127.0.0.1', 7890), isTrue);
      expect(policy.matchesProxyEndpoint('127.0.0.1', 7891), isFalse);
      expect(policy.matchesProxyEndpoint('127.0.0.2', 7890), isFalse);
    });

    test('SharedPreferences store persists and disables atomically', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final TrustedProxyPolicyStore store = TrustedProxyPolicyStore();
      const TrustedProxyPolicy policy = TrustedProxyPolicy(
        enabled: true,
        rules: <TrustedProxyRule>[
          TrustedProxyRule(host: 'example.test', cidrs: <String>['198.18.0.6/32']),
        ],
      );
      await store.save(policy);
      expect(TrustedProxyRuntime.active.enabled, isTrue);
      final TrustedProxyPolicy loaded = await store.load();
      expect(loaded.enabled, isTrue);
      expect(loaded.allowsHost('example.test'), isTrue);
      await store.disable();
      expect(TrustedProxyRuntime.active.enabled, isFalse);
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(TrustedProxyPolicyStore.prefsKey), isNull);
    });

    test('invalid stored policy falls back to disabled', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        TrustedProxyPolicyStore.prefsKey:
            '{"enabled":true,"proxyHost":"127.0.0.1","proxyPort":7890,'
            '"rules":[{"host":"example.test","cidrs":["198.18.0.0/15"]}]}',
      });
      final TrustedProxyPolicy loaded = await TrustedProxyPolicyStore().load();
      expect(loaded.enabled, isFalse);
      expect(TrustedProxyRuntime.active.enabled, isFalse);
    });
  });

  group('network guard fake-IP compatibility', () {
    Future<List<InternetAddress>> fakeLookup(String host) async {
      if (host == 'example.test') {
        return <InternetAddress>[InternetAddress('198.18.0.6')];
      }
      if (host == 'other.test') {
        return <InternetAddress>[InternetAddress('198.18.0.7')];
      }
      if (host == 'private.test') {
        return <InternetAddress>[InternetAddress.loopbackIPv4];
      }
      return <InternetAddress>[];
    }

    test('default guard still blocks fake-IP and private addresses', () async {
      final TvBoxNetworkGuard guard = TvBoxNetworkGuard(lookup: fakeLookup);
      await expectLater(
        guard.check(Uri.parse('http://example.test/')),
        throwsA(isA<FormatException>()),
      );
      await expectLater(
        guard.check(Uri.parse('http://private.test/')),
        throwsA(isA<FormatException>()),
      );
    });

    test('explicit rule allows only its host and narrow CIDR', () async {
      const TrustedProxyPolicy policy = TrustedProxyPolicy(
        enabled: true,
        proxyHost: '127.0.0.1',
        proxyPort: 7890,
        rules: <TrustedProxyRule>[
          TrustedProxyRule(host: 'example.test', cidrs: <String>['198.18.0.6/32']),
        ],
      );
      final TvBoxNetworkGuard guard = TvBoxNetworkGuard(
        trustedProxy: policy,
        lookup: fakeLookup,
      );
      await guard.check(Uri.parse('http://example.test/'));
      await expectLater(
        guard.check(Uri.parse('http://other.test/')),
        throwsA(isA<FormatException>()),
      );
      await expectLater(
        guard.check(Uri.parse('http://private.test/')),
        throwsA(isA<FormatException>()),
      );
    });

    test('provider re-reads policy so disable takes effect immediately', () async {
      TrustedProxyPolicy active = const TrustedProxyPolicy(
        enabled: true,
        rules: <TrustedProxyRule>[
          TrustedProxyRule(host: 'example.test', cidrs: <String>['198.18.0.6/32']),
        ],
      );
      final TvBoxNetworkGuard guard = TvBoxNetworkGuard(
        trustedProxyProvider: () => active,
        lookup: fakeLookup,
      );
      await guard.check(Uri.parse('http://example.test/'));
      active = TrustedProxyPolicy.disabled;
      await expectLater(
        guard.check(Uri.parse('http://example.test/')),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('TvBoxHttpClient trusted proxy path', () {
    late HttpServer proxy;
    late List<String> proxyRequests;
    late String responseBody;
    int? redirectPort;

    setUp(() async {
      proxyRequests = <String>[];
      responseBody = 'proxied-ok';
      proxy = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      proxy.listen((HttpRequest request) async {
        proxyRequests.add(request.requestedUri.toString());
        final int? status = int.tryParse(
          request.uri.queryParameters['status'] ?? '',
        );
        if (status == 302) {
          request.response.statusCode = 302;
          request.response.headers.set(
            'location',
            'http://127.0.0.1:${redirectPort ?? 1}/secret',
          );
        } else {
          request.response.statusCode = status ?? 200;
          request.response.headers.contentType = ContentType.text;
          request.response.write(responseBody);
        }
        await request.response.close();
      });
    });

    tearDown(() async {
      await proxy.close(force: true);
    });

    test('routes allowed host through verified local proxy', () async {
      const String host = 'example.test';
      final TrustedProxyPolicy policy = TrustedProxyPolicy(
        enabled: true,
        proxyHost: '127.0.0.1',
        proxyPort: proxy.port,
        rules: const <TrustedProxyRule>[
          TrustedProxyRule(
            host: host,
            cidrs: <String>['198.18.0.6/32'],
          ),
        ],
      );
      final TvBoxHttpClient client = TvBoxHttpClient(
        guard: TvBoxNetworkGuard(
          trustedProxy: policy,
          lookup: (String h) async => h == host
              ? <InternetAddress>[InternetAddress('198.18.0.6')]
              : <InternetAddress>[],
        ),
      );
      final HttpResponseData response = await client.get(
        Uri.parse('http://$host/v1'),
        siteKey: 'p10f',
      );
      expect(response.statusCode, 200);
      expect(response.text, 'proxied-ok');
      expect(proxyRequests, hasLength(1));
      expect(proxyRequests.single, contains('example.test'));
    });

    test('disallowed host and redirect to private address are rejected', () async {
      const String host = 'example.test';
      redirectPort = proxy.port;
      final TrustedProxyPolicy policy = TrustedProxyPolicy(
        enabled: true,
        proxyHost: '127.0.0.1',
        proxyPort: proxy.port,
        rules: const <TrustedProxyRule>[
          TrustedProxyRule(host: host, cidrs: <String>['198.18.0.6/32']),
        ],
      );
      final TvBoxHttpClient client = TvBoxHttpClient(
        guard: TvBoxNetworkGuard(
          trustedProxy: policy,
          lookup: (String h) async => h == host
              ? <InternetAddress>[InternetAddress('198.18.0.6')]
              : <InternetAddress>[InternetAddress('198.18.0.7')],
        ),
      );
      await expectLater(
        client.get(Uri.parse('http://other-public.test/'), siteKey: 'p10f'),
        throwsA(isA<FormatException>()),
      );
      expect(proxyRequests, isEmpty);
      await expectLater(
        client.get(
          Uri.parse('http://$host/redirect?status=302'),
          siteKey: 'p10f',
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('fake-IP resolution outside rule fails closed before proxy', () async {
      const String host = 'example.test';
      final TrustedProxyPolicy policy = TrustedProxyPolicy(
        enabled: true,
        proxyHost: '127.0.0.1',
        proxyPort: proxy.port,
        rules: const <TrustedProxyRule>[
          TrustedProxyRule(host: host, cidrs: <String>['198.18.0.6/32']),
        ],
      );
      final TvBoxHttpClient client = TvBoxHttpClient(
        guard: TvBoxNetworkGuard(
          trustedProxy: policy,
          lookup: (String h) async =>
              <InternetAddress>[InternetAddress('198.18.0.9')],
        ),
      );
      await expectLater(
        client.get(Uri.parse('http://$host/'), siteKey: 'p10f'),
        throwsA(isA<FormatException>()),
      );
      expect(proxyRequests, isEmpty);
    });
  });
}
