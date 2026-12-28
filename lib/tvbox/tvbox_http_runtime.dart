import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:collection/collection.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/config/tvbox_config.dart';

import 'trusted_proxy_policy.dart';
import 'tvbox_network_guard.dart';

class HttpResponseData {
  const HttpResponseData({
    required this.uri,
    required this.statusCode,
    required this.bytes,
    required this.headers,
  });

  final Uri uri;
  final int statusCode;
  final List<int> bytes;
  final HttpHeaders headers;

  String get text => utf8.decode(bytes, allowMalformed: true);
}

/// Small domain/path-scoped cookie jar. Kept per site key so concurrent sites
/// can never leak cookie values into each other's requests.
class SiteCookieJar {
  final Map<String, Map<String, _StoredCookie>> _sites =
      <String, Map<String, _StoredCookie>>{};

  void absorb(String siteKey, Uri requestUri, List<String> setCookies) {
    final Map<String, _StoredCookie> jar = _sites.putIfAbsent(
      siteKey,
      () => <String, _StoredCookie>{},
    );
    for (final String raw in setCookies) {
      final List<String> parts = raw.split(';');
      if (parts.isEmpty) continue;
      final int eq = parts.first.indexOf('=');
      if (eq <= 0) continue;
      final String name = parts.first.substring(0, eq).trim();
      final String value = parts.first.substring(eq + 1).trim();
      String domain = requestUri.host;
      bool hadDomainAttr = false;
      String path = _defaultPath(requestUri.path);
      bool secure = false;
      bool expired = false;
      DateTime? expiresAt;
      for (final String attr in parts.skip(1)) {
        final int i = attr.indexOf('=');
        final String k = (i < 0 ? attr : attr.substring(0, i))
            .trim()
            .toLowerCase();
        final String v = i < 0 ? '' : attr.substring(i + 1).trim();
        if (k == 'domain' && v.isNotEmpty) {
          hadDomainAttr = true;
          domain = v.toLowerCase();
        } else if (k == 'path' && v.isNotEmpty && v.startsWith('/')) {
          path = v;
        } else if (k == 'secure') {
          secure = true;
        } else if (k == 'max-age') {
          final int? age = int.tryParse(v);
          if (age != null) {
            if (age <= 0) {
              expired = true;
            } else {
              expiresAt = DateTime.now().add(Duration(seconds: age));
            }
          }
        } else if (k == 'expires') {
          try {
            final DateTime parsed = HttpDate.parse(v);
            expiresAt = parsed;
            if (parsed.isBefore(DateTime.now())) expired = true;
          } on Object {
            // Ignore malformed expiry.
          }
        }
      }
      String domainKey = domain.toLowerCase();
      if (domainKey.startsWith('.')) domainKey = domainKey.substring(1);
      final String requestHost = requestUri.host.toLowerCase();
      // RFC 6265 domain matching: never let a response store cookies for an
      // unrelated domain (that would let one site poison another siteKey).
      if (hadDomainAttr &&
          requestHost != domainKey &&
          !requestHost.endsWith('.$domainKey')) {
        continue;
      }
      final String key = '$domainKey\u0000$path\u0000$name';
      if (expired) {
        jar.remove(key);
      } else {
        jar[key] = _StoredCookie(
          name: name,
          value: value,
          domain: domainKey,
          path: path,
          secure: secure,
          expiresAt: expiresAt,
        );
      }
    }
  }

  String headerFor(String siteKey, Uri uri) {
    final Map<String, _StoredCookie>? jar = _sites[siteKey];
    if (jar == null || jar.isEmpty) return '';
    final String host = uri.host.toLowerCase();
    final String path = uri.path.isEmpty ? '/' : uri.path;
    final DateTime now = DateTime.now();
    final List<String> expiredKeys = <String>[];
    final List<_StoredCookie> matches = <_StoredCookie>[];
    for (final MapEntry<String, _StoredCookie> entry in jar.entries) {
      final _StoredCookie cookie = entry.value;
      if (cookie.expiredAt(now)) {
        expiredKeys.add(entry.key);
        continue;
      }
      if (cookie.secure && uri.scheme != 'https') continue;
      if (host != cookie.domain && !host.endsWith('.${cookie.domain}')) {
        continue;
      }
      final bool pathMatches =
          path == cookie.path ||
          (path.startsWith(cookie.path) &&
              (cookie.path.endsWith('/') || path[cookie.path.length] == '/'));
      if (!pathMatches) continue;
      matches.add(cookie);
    }
    for (final String key in expiredKeys) {
      jar.remove(key);
    }
    matches.sort(
      (_StoredCookie a, _StoredCookie b) =>
          b.path.length.compareTo(a.path.length),
    );
    return matches.map((_StoredCookie c) => '${c.name}=${c.value}').join('; ');
  }

  void clear(String siteKey) => _sites.remove(siteKey);

  String _defaultPath(String path) {
    if (path.isEmpty || !path.startsWith('/')) return '/';
    final int slash = path.lastIndexOf('/');
    return slash <= 0 ? '/' : path.substring(0, slash);
  }
}

class _StoredCookie {
  const _StoredCookie({
    required this.name,
    required this.value,
    required this.domain,
    required this.path,
    required this.secure,
    this.expiresAt,
  });

  final String name;
  final String value;
  final String domain;
  final String path;
  final bool secure;
  final DateTime? expiresAt;

  bool expiredAt(DateTime now) => expiresAt != null && !expiresAt!.isAfter(now);
}

/// HTTP site transport with explicit redirect handling, bounded response size
/// and cookie isolation. Redirects are followed only after re-evaluating the
/// target; authorization/cookie headers are dropped when the host changes.
class TvBoxHttpClient {
  TvBoxHttpClient({SiteCookieJar? cookies, TvBoxNetworkGuard? guard})
    : cookies = cookies ?? SiteCookieJar(),
      guard = guard ?? const TvBoxNetworkGuard();

  final SiteCookieJar cookies;
  final TvBoxNetworkGuard guard;
  static const Set<String> _sensitive = <String>{
    'cookie',
    'authorization',
    'proxy-authorization',
  };

  Future<HttpResponseData> get(
    Uri uri, {
    required String siteKey,
    Map<String, String> headers = const <String, String>{},
    Duration timeout = const Duration(seconds: 12),
    int maxBytes = 8 * 1024 * 1024,
    int maxRedirects = 5,
  }) {
    return _send(
      uri,
      siteKey: siteKey,
      headers: headers,
      timeout: timeout,
      maxBytes: maxBytes,
      maxRedirects: maxRedirects,
      method: 'GET',
    );
  }

  Future<HttpResponseData> postForm(
    Uri uri, {
    required String siteKey,
    required Map<String, String> form,
    Map<String, String> headers = const <String, String>{},
    Duration timeout = const Duration(seconds: 12),
    int maxBytes = 8 * 1024 * 1024,
  }) {
    return _send(
      uri,
      siteKey: siteKey,
      headers: <String, String>{
        ...headers,
        'content-type': 'application/x-www-form-urlencoded; charset=UTF-8',
      },
      timeout: timeout,
      maxBytes: maxBytes,
      maxRedirects: 0,
      method: 'POST',
      body: Uri(queryParameters: form).query,
    );
  }

  /// 通用受保护请求：脚本宿主、业务运行时和其他桥接层都必须经由这里。
  ///
  /// 与 [get] 共用同一套 DNS/私网守卫、重定向逐跳检查、Cookie 隔离和大小
  /// 上限；[method] 支持任意 HTTP 方法，[body] 为原始正文（UTF-8）。
  Future<HttpResponseData> request(
    Uri uri, {
    required String siteKey,
    String method = 'GET',
    Map<String, String> headers = const <String, String>{},
    String? body,
    Duration timeout = const Duration(seconds: 12),
    int maxBytes = 8 * 1024 * 1024,
    int maxRedirects = 5,
    bool followRedirects = true,
  }) {
    final String normalized = method.trim().toUpperCase();
    if (normalized.isEmpty) {
      throw ArgumentError.value(method, 'method', 'HTTP method 不能为空');
    }
    return _send(
      uri,
      siteKey: siteKey,
      headers: headers,
      timeout: timeout,
      maxBytes: maxBytes,
      maxRedirects: maxRedirects,
      method: normalized,
      body: body,
      followRedirects: followRedirects,
    );
  }

  Future<HttpResponseData> _send(
    Uri uri, {
    required String siteKey,
    required Map<String, String> headers,
    required Duration timeout,
    required int maxBytes,
    required int maxRedirects,
    required String method,
    String? body,
    bool followRedirects = true,
  }) async {
    Uri current = uri;
    String currentMethod = method;
    String? currentBody = body;
    Map<String, String> currentHeaders = Map<String, String>.from(headers);
    for (int hop = 0; hop <= maxRedirects; hop++) {
      if (current.scheme != 'http' && current.scheme != 'https') {
        throw const FormatException('站点地址仅支持 http/https');
      }
      await guard.check(current);
      final HttpClient client = HttpClient()
        ..connectionTimeout = timeout
        ..autoUncompress = true;
      final TrustedProxyPolicy? proxyPolicy = guard.proxyPolicyFor(current);
      if (proxyPolicy != null) {
        final String proxyHost = proxyPolicy.proxyHost;
        final int proxyPort = proxyPolicy.proxyPort;
        final String pacHost = proxyHost.contains(':')
            ? '[$proxyHost]'
            : proxyHost;
        client.findProxy = (Uri target) => guard.proxyPolicyFor(target) != null
            ? 'PROXY $pacHost:$proxyPort'
            : 'DIRECT';
        client.connectionFactory =
            (Uri target, String? proxyHost, int? proxyPort) async {
              if (proxyHost == null || proxyPort == null) {
                return Socket.startConnect(target.host, target.port);
              }
              if (!proxyPolicy.matchesProxyEndpoint(proxyHost, proxyPort)) {
                throw const SocketException('可信代理端点不匹配');
              }
              final ConnectionTask<Socket> task = await Socket.startConnect(
                proxyHost,
                proxyPort,
              );
              final Future<Socket> peerChecked = task.socket.then((
                Socket socket,
              ) {
                if (!proxyPolicy.matchesPeer(socket.remoteAddress)) {
                  socket.destroy();
                  throw const SocketException('可信代理 peer 地址校验失败');
                }
                return socket;
              });
              return ConnectionTask.fromSocket<Socket>(
                peerChecked,
                task.cancel,
              );
            };
      }
      try {
        final HttpClientRequest request = await client
            .openUrl(currentMethod, current)
            .timeout(timeout);
        request.followRedirects = false;
        currentHeaders.forEach((String key, String value) {
          final String lower = key.toLowerCase();
          if (lower != 'host' &&
              lower != 'content-length' &&
              value.isNotEmpty) {
            request.headers.set(key, value);
          }
        });
        final String cookie = cookies.headerFor(siteKey, current);
        if (cookie.isNotEmpty) {
          final String? explicit = currentHeaders.entries
              .where(
                (MapEntry<String, String> e) => e.key.toLowerCase() == 'cookie',
              )
              .map((MapEntry<String, String> e) => e.value)
              .firstOrNull;
          request.headers.set(
            'cookie',
            explicit == null || explicit.isEmpty
                ? cookie
                : '$explicit; $cookie',
          );
        }
        final String? userAgent = request.headers.value('user-agent');
        if (userAgent == null || userAgent.isEmpty) {
          request.headers.set(
            'user-agent',
            'Mozilla/5.0 (Linux; Android 15) M3CatVod',
          );
        }
        if (currentBody != null) {
          request.write(currentBody);
        }
        final HttpClientResponse response = await request.close().timeout(
          timeout,
        );
        final List<String> setCookies =
            response.headers['set-cookie'] ?? const <String>[];
        cookies.absorb(siteKey, current, setCookies);
        if (const <int>{
          301,
          302,
          303,
          307,
          308,
        }.contains(response.statusCode)) {
          final String? location = response.headers.value('location');
          final int statusCode = response.statusCode;
          if (!followRedirects) {
            final BytesBuilder redirectBuilder = BytesBuilder(copy: false);
            await for (final List<int> chunk in response.timeout(timeout)) {
              redirectBuilder.add(chunk);
              if (redirectBuilder.length > maxBytes) {
                throw const FormatException('站点响应超过大小限制');
              }
            }
            return HttpResponseData(
              uri: current,
              statusCode: statusCode,
              bytes: redirectBuilder.takeBytes(),
              headers: response.headers,
            );
          }
          await response.drain<void>();
          if (location == null || location.isEmpty) {
            throw HttpException('重定向缺少 Location', uri: current);
          }
          final Uri next = current.resolve(location);
          if ((statusCode == 303 && currentMethod != 'HEAD') ||
              ((statusCode == 301 || statusCode == 302) &&
                  currentMethod == 'POST')) {
            currentMethod = 'GET';
            currentBody = null;
            currentHeaders = Map<String, String>.from(currentHeaders)
              ..removeWhere((String key, _) {
                final String lower = key.toLowerCase();
                return lower == 'content-type' || lower == 'content-length';
              });
          }
          if (next.host.toLowerCase() != current.host.toLowerCase()) {
            currentHeaders = Map<String, String>.from(currentHeaders)
              ..removeWhere(
                (String key, _) => _sensitive.contains(key.toLowerCase()),
              );
            // Keep the configured Referer only when it was explicitly supplied;
            // otherwise use the previous URL as the natural same-flow referer.
            currentHeaders.putIfAbsent('referer', () => current.toString());
          }
          current = next;
          continue;
        }
        final BytesBuilder builder = BytesBuilder(copy: false);
        await for (final List<int> chunk in response.timeout(timeout)) {
          builder.add(chunk);
          if (builder.length > maxBytes) {
            throw const FormatException('站点响应超过大小限制');
          }
        }
        return HttpResponseData(
          uri: current,
          statusCode: response.statusCode,
          bytes: builder.takeBytes(),
          headers: response.headers,
        );
      } finally {
        client.close(force: true);
      }
    }
    throw HttpException('重定向次数过多', uri: uri);
  }
}

class TvBoxHttpSiteRuntime {
  TvBoxHttpSiteRuntime({TvBoxHttpClient? client})
    : client = client ?? TvBoxHttpClient();

  final TvBoxHttpClient client;

  Future<HomeContent> home(TvBoxSite site) async {
    final Map<String, dynamic> data = await _json(site, <String, String>{
      'ac': 'list',
    });
    return HomeContent.fromJson(data);
  }

  Future<CategoryContent> category(
    TvBoxSite site, {
    required String typeId,
    int page = 1,
    Map<String, String> filters = const <String, String>{},
  }) async {
    final Map<String, dynamic> data = await _json(site, <String, String>{
      'ac': 'videolist',
      't': typeId,
      'pg': '$page',
      ...filters,
    });
    final Map<String, dynamic> normalized = _normalizeList(data);
    final int total = int.tryParse('${normalized['total'] ?? ''}') ?? 0;
    final int limit = int.tryParse('${normalized['limit'] ?? ''}') ?? 0;
    int pageCount = int.tryParse('${normalized['pagecount'] ?? ''}') ?? 0;
    if (pageCount <= 0 && total > 0 && limit > 0) {
      pageCount = (total + limit - 1) ~/ limit;
    }
    return CategoryContent(
      page: page,
      pageCount: pageCount <= 0 ? page : pageCount,
      limit: limit,
      total: total,
      list: _vodsOf(normalized),
    );
  }

  Future<List<Vod>> search(
    TvBoxSite site,
    String keyword, {
    int page = 1,
  }) async {
    final Map<String, dynamic> data = await _json(site, <String, String>{
      'ac': 'videolist',
      'wd': keyword,
      'pg': '$page',
    });
    return _vodsOf(_normalizeList(data));
  }

  Future<List<Vod>> detail(TvBoxSite site, String id) async {
    final Map<String, dynamic> data = await _json(site, <String, String>{
      'ac': 'detail',
      'ids': id,
    });
    return _vodsOf(_normalizeList(data));
  }

  /// Build the media hand-off for an episode. The HTTP site itself has already
  /// resolved the play URL in `vod_play_url`; parsing is decided later by the
  /// shared ParseEngine / repository pipeline.
  PlayerContent play(TvBoxSite site, String episodeUrl) {
    return PlayerContent(
      parse: 0,
      url: episodeUrl,
      header: headerMapOf(site.header),
    );
  }

  Future<Map<String, dynamic>> _json(
    TvBoxSite site,
    Map<String, String> params,
  ) async {
    final String api = site.api?.trim() ?? '';
    if (api.isEmpty) {
      throw const FormatException('站点未提供 api');
    }
    final Uri uri = _endpoint(api, params);
    final HttpResponseData response = await client.get(
      uri,
      siteKey: site.key,
      headers: headerMapOf(site.header),
      timeout: site.timeout > 0
          ? Duration(milliseconds: site.timeout)
          : const Duration(seconds: 12),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException('站点 HTTP ${response.statusCode}', uri: uri);
    }
    if (site.type == 0) {
      return _parseXmlVideos(response.text, site.key);
    }
    final Object? decoded = jsonDecode(response.text);
    if (decoded is! Map) {
      throw const FormatException('站点响应不是 JSON 对象');
    }
    return decoded.cast<String, dynamic>();
  }

  Uri _endpoint(String api, Map<String, String> params) {
    String value = api;
    final Map<String, String> remaining = Map<String, String>.from(params);
    // Template APIs used by type 4 extensions, e.g. ...?t={category}&pg={page}.
    const Map<String, List<String>> placeholders = <String, List<String>>{
      'id': <String>['id', 'ids'],
      'category': <String>['t', 'tid', 'type'],
      'page': <String>['pg', 'page'],
      'keyword': <String>['wd', 'keyword'],
      'ac': <String>['ac'],
      'year': <String>['year'],
      'area': <String>['area'],
      'lang': <String>['lang'],
      'sort': <String>['sort'],
      'type': <String>['type'],
      'filter': <String>['filter', 'f'],
      'quick': <String>['quick'],
      'play': <String>['play'],
    };
    placeholders.forEach((String name, List<String> keys) {
      final String token = '{$name}';
      if (value.contains(token)) {
        final String nameKey = keys.firstWhere(
          (String k) => remaining.containsKey(k),
          orElse: () => '',
        );
        final String replacement = nameKey.isEmpty
            ? (name == 'ac' ? 'list' : '')
            : remaining.remove(nameKey)!;
        value = value.replaceAll(token, Uri.encodeComponent(replacement));
      }
    });
    final Uri? parsed = Uri.tryParse(value);
    if (parsed == null || !parsed.hasScheme) {
      throw const FormatException('站点 api 地址无效');
    }
    final Map<String, String> merged = <String, String>{
      ...parsed.queryParameters,
      ...remaining,
    };
    return parsed.replace(queryParameters: merged.isEmpty ? null : merged);
  }

  Map<String, dynamic> _normalizeList(Map<String, dynamic> json) {
    final Object? data = json['data'] ?? json['result'] ?? json;
    if (data is List) {
      return <String, dynamic>{...json, 'list': data};
    }
    if (data is Map) {
      return data.cast<String, dynamic>();
    }
    return json;
  }

  List<Vod> _vodsOf(Map<String, dynamic> json) {
    Object? list = json['list'] ?? json['videos'] ?? json['data'];
    if (list is String) {
      try {
        list = jsonDecode(list);
      } on Object {
        list = null;
      }
    }
    if (list is! List) return const <Vod>[];
    return <Vod>[
      for (final Object? item in list)
        if (item is Map) _vod(item.cast<String, dynamic>()),
    ];
  }

  Vod _vod(Map<String, dynamic> json) {
    String pick(List<String> keys) {
      for (final String key in keys) {
        final Object? v = json[key];
        if (v != null && v.toString().isNotEmpty) return v.toString();
      }
      return '';
    }

    return Vod(
      vodId: pick(<String>['vod_id', 'id', 'ids']),
      vodName: pick(<String>['vod_name', 'name', 'title']),
      vodPic: pick(<String>['vod_pic', 'pic', 'cover', 'img']),
      vodRemarks: pick(<String>['vod_remarks', 'remarks', 'note']),
      vodYear: pick(<String>['vod_year', 'year']),
      vodArea: pick(<String>['vod_area', 'area']),
      typeName: pick(<String>['type_name', 'type']),
      vodContent: pick(<String>[
        'vod_content',
        'content',
        'desc',
        'description',
      ]),
      vodActor: pick(<String>['vod_actor', 'actor']),
      vodDirector: pick(<String>['vod_director', 'director']),
      vodPlayFrom: pick(<String>['vod_play_from', 'play_from']),
      vodPlayUrl: pick(<String>['vod_play_url', 'play_url']),
      vodTag: pick(<String>['vod_tag', 'tag']),
    );
  }

  /// Minimal, dependency-free TVBox XML collector (type 0).
  Map<String, dynamic> _parseXmlVideos(String xml, String siteKey) {
    final List<Map<String, dynamic>> videos = <Map<String, dynamic>>[];
    final Iterable<RegExpMatch> matches = RegExp(
      r'<video>([\s\S]*?)</video>',
      caseSensitive: false,
    ).allMatches(xml);
    for (final RegExpMatch m in matches) {
      final String body = m.group(1)!;
      String tag(String name) {
        final RegExpMatch? hit = RegExp(
          '<$name[^>]*>([\\s\\S]*?)</$name>',
          caseSensitive: false,
        ).firstMatch(body);
        return hit == null ? '' : _unescapeXml(hit.group(1)!);
      }

      final List<String> froms = <String>[];
      final List<String> urls = <String>[];
      for (final RegExpMatch dd in RegExp(
        r'<dd[^>]*flag="([^"]*)"[^>]*>([\s\S]*?)</dd>',
        caseSensitive: false,
      ).allMatches(body)) {
        froms.add(_unescapeXml(dd.group(1)!));
        final String text = _unescapeXml(dd.group(2)!).trim();
        urls.add(text.replaceAll('\n', '#'));
      }
      final String name = tag('name').trim();
      videos.add(<String, dynamic>{
        'vod_id': tag('id').trim().isEmpty
            ? '$siteKey-${videos.length}'
            : tag('id').trim(),
        'vod_name': name,
        'vod_pic': tag('pic').trim(),
        'vod_remarks': tag('note').trim(),
        'vod_year': tag('year').trim(),
        'vod_area': tag('area').trim(),
        'type_name': tag('type').trim(),
        'vod_content': tag('des').trim(),
        'vod_actor': tag('actor').trim(),
        'vod_director': tag('director').trim(),
        'vod_play_from': froms.join(r'$$$'),
        'vod_play_url': urls.join(r'$$$'),
      });
    }
    return <String, dynamic>{
      'class': <Map<String, String>>[
        for (final RegExpMatch ty in RegExp(
          r'<ty\s+id="([^"]*)"[^>]*>([\s\S]*?)</ty>',
          caseSensitive: false,
        ).allMatches(xml))
          <String, String>{
            'type_id': ty.group(1)!,
            'type_name': _unescapeXml(ty.group(2)!).trim(),
          },
      ],
      'list': videos,
    };
  }

  String _unescapeXml(String value) => value
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'");

  /// Accept both JSON-object and `key: value&...` headers, preserving only
  /// scalar string values.
  static Map<String, String> headerMapOf(Object? raw) {
    if (raw == null) return const <String, String>{};
    Object? value = raw;
    if (value is String) {
      final String text = value.trim();
      if (text.isEmpty) return const <String, String>{};
      if (text.startsWith('{')) {
        try {
          value = jsonDecode(text);
        } on Object {
          return const <String, String>{};
        }
      } else {
        final Map<String, String> out = <String, String>{};
        for (final String pair in text.split('&')) {
          final int eq = pair.indexOf('=');
          final int colon = pair.indexOf(':');
          final int i;
          if (eq < 0) {
            i = colon;
          } else if (colon < 0) {
            i = eq;
          } else {
            i = eq < colon ? eq : colon;
          }
          if (i > 0) {
            out[pair.substring(0, i).trim()] = pair.substring(i + 1).trim();
          }
        }
        return out;
      }
    }
    if (value is Map) {
      return <String, String>{
        for (final MapEntry<Object?, Object?> e in value.entries)
          if (e.value != null && e.value.toString().isNotEmpty)
            e.key.toString(): e.value.toString(),
      };
    }
    return const <String, String>{};
  }
}
