import 'dart:async';
import 'dart:convert';

import 'package:m3_catvod/catvod/catvod_api.dart';
import 'package:m3_catvod/config/tvbox_config.dart';

import 'tvbox_http_runtime.dart';

enum ParseFailureKind {
  noParser,
  invalidUrl,
  http,
  timeout,
  unsupportedRuntime,
  malformedResponse,
  emptyResult,
  cancelled,
}

class ParseFailure implements Exception {
  const ParseFailure(this.kind, this.message);

  final ParseFailureKind kind;
  final String message;

  @override
  String toString() => 'ParseFailure(${kind.name}): $message';
}

class ParsedMedia {
  const ParsedMedia({
    required this.url,
    required this.parser,
    this.header = const <String, String>{},
  });

  final String url;
  final TvBoxParse parser;
  final Map<String, String> header;
}

/// P10-E5: selects parsers by flag and hands the final media URL back to the
/// existing repository (which sends it through ProxyDecisionEngine).
class ParseEngine {
  ParseEngine({TvBoxHttpClient? client, CatVodApi? api})
    : client = client ?? TvBoxHttpClient(),
      api = api ?? CatVodApi.instance;

  final TvBoxHttpClient client;
  final CatVodApi api;

  static const Set<int> supportedTypes = <int>{0, 1, 2, 3, 4};

  /// Choose parsers for [flag]. FongMi semantics: a parser applies when its
  /// flag list contains the player flag, or it is a wildcard parser.
  static List<TvBoxParse> selectParsers(List<TvBoxParse> parsers, String flag) {
    final String wanted = flag.trim();
    return parsers.where((TvBoxParse p) {
      if (p.flag.contains('*')) return true;
      return wanted.isNotEmpty && p.flag.contains(wanted);
    }).toList();
  }

  Future<ParsedMedia?> parse({
    required List<TvBoxParse> parsers,
    required String flag,
    required String url,
    Map<String, String> header = const <String, String>{},
    int timeoutMs = 12000,
  }) async {
    final List<TvBoxParse> selected = selectParsers(parsers, flag);
    if (selected.isEmpty) return null;
    final List<ParseFailure> failures = <ParseFailure>[];
    // Sequential by default; type 4 ("super") races its candidates. Each parser
    // may fail independently and the strongest first success wins.
    for (final TvBoxParse parser in selected) {
      try {
        if (parser.type == 4) {
          final List<TvBoxParse> racers = selected
              .where(
                (TvBoxParse p) =>
                    (p.type == 1 || p.type == 0) && p.name != parser.name,
              )
              .toList();
          if (racers.isNotEmpty) {
            return await _race(racers, parsers, flag, url, header, timeoutMs);
          }
          failures.add(
            const ParseFailure(ParseFailureKind.emptyResult, '超级解析没有可并行执行的解析器'),
          );
          continue;
        }
        return await _runOne(parser, parsers, flag, url, header, timeoutMs);
      } on ParseFailure catch (error) {
        failures.add(error);
      } on Object catch (error) {
        failures.add(ParseFailure(ParseFailureKind.http, error.toString()));
      }
    }
    if (failures.isEmpty) return null;
    final ParseFailure first = failures.first;
    throw ParseFailure(
      first.kind,
      '已尝试 ${failures.length} 个解析器：${failures.map((ParseFailure e) => e.message).join('；')}',
    );
  }

  Future<ParsedMedia> _race(
    List<TvBoxParse> parsers,
    List<TvBoxParse> allParsers,
    String flag,
    String url,
    Map<String, String> header,
    int timeoutMs,
  ) async {
    final Completer<ParsedMedia> done = Completer<ParsedMedia>();
    int pending = parsers.length;
    for (final TvBoxParse parser in parsers) {
      unawaited(() async {
        try {
          final ParsedMedia value = await clone()._runOne(
            parser,
            allParsers,
            flag,
            url,
            header,
            timeoutMs,
          );
          if (!done.isCompleted) done.complete(value);
        } on Object {
          pending--;
          if (pending == 0 && !done.isCompleted) {
            done.completeError(
              const ParseFailure(ParseFailureKind.emptyResult, '并行解析全部失败'),
            );
          }
        }
      }());
    }
    return done.future.timeout(
      Duration(milliseconds: timeoutMs),
      onTimeout: () =>
          throw const ParseFailure(ParseFailureKind.timeout, '并行解析超时'),
    );
  }

  /// Isolated client for concurrent races; shares no mutable request state.
  ParseEngine clone() => ParseEngine(
    client: TvBoxHttpClient(guard: client.guard),
    api: api,
  );

  Future<ParsedMedia> _runOne(
    TvBoxParse parser,
    List<TvBoxParse> allParsers,
    String flag,
    String url,
    Map<String, String> header,
    int timeoutMs,
  ) async {
    if (url.trim().isEmpty ||
        !(url.startsWith('http://') || url.startsWith('https://'))) {
      throw const ParseFailure(ParseFailureKind.invalidUrl, '待解析地址不是 http(s)');
    }
    if (parser.type == 2 || parser.type == 3) {
      return _runJarParser(parser, allParsers, flag, url, header, timeoutMs);
    }
    if (parser.type == 0) {
      try {
        final String? media = await api
            .sniff(url, timeoutMs: timeoutMs)
            .timeout(Duration(milliseconds: timeoutMs + 1000));
        if (media == null || media.isEmpty) {
          throw const ParseFailure(
            ParseFailureKind.emptyResult,
            'WebView 未嗅探到媒体地址',
          );
        }
        return ParsedMedia(url: media, parser: parser, header: header);
      } on ParseFailure {
        rethrow;
      } on TimeoutException {
        throw const ParseFailure(ParseFailureKind.timeout, 'WebView 嗅探超时');
      } on Object catch (error) {
        throw ParseFailure(
          ParseFailureKind.emptyResult,
          'WebView 嗅探失败: $error',
        );
      }
    }
    final String endpoint = parser.url.trim();
    if (endpoint.isEmpty ||
        !(endpoint.startsWith('http://') || endpoint.startsWith('https://'))) {
      throw const ParseFailure(ParseFailureKind.unsupportedRuntime, '解析器地址无效');
    }
    final Map<String, String> requestHeaders = <String, String>{
      ...header,
      ...TvBoxHttpSiteRuntime.headerMapOf(parser.header),
    };
    if (endpoint.contains(r'$url') || endpoint.contains('{url}')) {
      final Uri uri = Uri.parse(
        endpoint
            .replaceAll(r'$url', Uri.encodeQueryComponent(url))
            .replaceAll('{url}', Uri.encodeQueryComponent(url)),
      );
      final HttpResponseData response = await _get(
        uri,
        parser,
        requestHeaders,
        timeoutMs,
      );
      return _decodeMedia(response, parser, header);
    }

    // TVBox JSON parse APIs differ: some accept a POST form, some use
    // FongMi's GET concatenation (`parse.url + webUrl`). Try the historical
    // POST form first, then the FongMi-compatible GET forms.
    final List<ParseFailure> failures = <ParseFailure>[];
    Future<ParsedMedia> attempt(
      Future<HttpResponseData> Function() request,
    ) async {
      try {
        final HttpResponseData response = await request();
        return _decodeMedia(response, parser, header);
      } on ParseFailure catch (error) {
        failures.add(error);
        rethrow;
      } on TimeoutException {
        const ParseFailure failure = ParseFailure(
          ParseFailureKind.timeout,
          '解析接口超时',
        );
        failures.add(failure);
        throw failure;
      } on Object catch (error) {
        final ParseFailure failure = ParseFailure(
          ParseFailureKind.http,
          '解析接口请求失败: $error',
        );
        failures.add(failure);
        throw failure;
      }
    }

    try {
      return await attempt(
        () => client.postForm(
          Uri.parse(endpoint),
          siteKey: 'parse:${parser.name}',
          form: <String, String>{'url': url, 'flag': flag},
          headers: requestHeaders,
          timeout: Duration(milliseconds: timeoutMs),
        ),
      );
    } on ParseFailure {
      // Continue with GET variants.
    }
    try {
      return await attempt(
        () =>
            _get(Uri.parse(endpoint + url), parser, requestHeaders, timeoutMs),
      );
    } on ParseFailure {
      // Some providers expose `?url=` instead of concatenation.
    }
    if (!endpoint.contains('?url=')) {
      try {
        final String separator = endpoint.contains('?') ? '&' : '?';
        return await attempt(
          () => _get(
            Uri.parse(
              '$endpoint${separator}url=${Uri.encodeQueryComponent(url)}'
              '&flag=${Uri.encodeQueryComponent(flag)}',
            ),
            parser,
            requestHeaders,
            timeoutMs,
          ),
        );
      } on ParseFailure {
        // Report the complete chain below.
      }
    }
    final ParseFailure first = failures.first;
    throw ParseFailure(
      first.kind,
      '解析接口失败：${failures.map((ParseFailure e) => e.message).join('；')}',
    );
  }

  Future<HttpResponseData> _get(
    Uri uri,
    TvBoxParse parser,
    Map<String, String> headers,
    int timeoutMs,
  ) async {
    try {
      return await client.get(
        uri,
        siteKey: 'parse:${parser.name}',
        headers: headers,
        timeout: Duration(milliseconds: timeoutMs),
      );
    } on TimeoutException {
      throw const ParseFailure(ParseFailureKind.timeout, '解析接口超时');
    } on Object catch (error) {
      throw ParseFailure(ParseFailureKind.http, '解析接口请求失败: $error');
    }
  }

  ParsedMedia _decodeMedia(
    HttpResponseData response,
    TvBoxParse parser,
    Map<String, String> header,
  ) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ParseFailure(
        ParseFailureKind.http,
        '解析接口 HTTP ${response.statusCode}',
      );
    }
    final String plain = response.text.trim();
    if (plain.startsWith('http://') || plain.startsWith('https://')) {
      return ParsedMedia(
        url: plain,
        parser: parser,
        header: Map<String, String>.from(header),
      );
    }
    Object? decoded;
    try {
      decoded = jsonDecode(response.text);
    } on Object {
      throw const ParseFailure(
        ParseFailureKind.malformedResponse,
        '解析接口未返回 JSON',
      );
    }
    final _Extracted? extracted = _extract(decoded);
    if (extracted == null) {
      throw const ParseFailure(ParseFailureKind.emptyResult, '解析响应中没有可播放 URL');
    }
    return ParsedMedia(
      url: extracted.url,
      parser: parser,
      header: <String, String>{...header, ...extracted.header},
    );
  }

  Future<ParsedMedia> _runJarParser(
    TvBoxParse parser,
    List<TvBoxParse> allParsers,
    String flag,
    String url,
    Map<String, String> header,
    int timeoutMs,
  ) async {
    final String key = parser.url.trim();
    if (key.isEmpty) {
      throw const ParseFailure(
        ParseFailureKind.unsupportedRuntime,
        'JAR 扩展解析器缺少 key',
      );
    }
    final Map<String, Object?> jxs = <String, Object?>{};
    if (parser.type == 2) {
      for (final TvBoxParse item in allParsers) {
        if (item.type == 1) {
          jxs[item.name] = _extUrl(item);
        }
      }
    } else {
      for (final TvBoxParse item in allParsers) {
        jxs[item.name] = <String, String>{
          'type': item.type.toString(),
          'ext': jsonEncode(_extPayload(item)),
          'url': item.url,
        };
      }
    }
    try {
      final String raw = await api
          .parseJsonExt(
            key: key,
            url: url,
            jxs: jxs,
            mix: parser.type == 3,
            name: parser.name,
            flag: flag,
          )
          .timeout(Duration(milliseconds: timeoutMs + 1000));
      final String plain = raw.trim();
      if (plain.isEmpty) {
        throw const ParseFailure(
          ParseFailureKind.emptyResult,
          'JAR 扩展解析器返回空结果',
        );
      }
      if (plain.startsWith('http://') || plain.startsWith('https://')) {
        return ParsedMedia(
          url: plain,
          parser: parser,
          header: Map<String, String>.from(header),
        );
      }
      Object? decoded;
      try {
        decoded = jsonDecode(raw);
      } on Object {
        throw const ParseFailure(
          ParseFailureKind.malformedResponse,
          'JAR 扩展解析器未返回 JSON',
        );
      }
      final _Extracted? extracted = _extract(decoded);
      if (extracted == null) {
        throw const ParseFailure(
          ParseFailureKind.emptyResult,
          'JAR 扩展解析响应中没有可播放 URL',
        );
      }
      return ParsedMedia(
        url: extracted.url,
        parser: parser,
        header: <String, String>{
          ...header,
          ..._extractHeaders(decoded),
          ...extracted.header,
        },
      );
    } on ParseFailure {
      rethrow;
    } on TimeoutException {
      throw const ParseFailure(ParseFailureKind.timeout, 'JAR 扩展解析器超时');
    } on Object catch (error) {
      throw ParseFailure(
        ParseFailureKind.unsupportedRuntime,
        'JAR 扩展解析器执行失败: $error',
      );
    }
  }

  Map<String, dynamic> _extPayload(TvBoxParse parser) {
    final Map<String, dynamic> out = Map<String, dynamic>.from(parser.ext);
    if (parser.flag.isNotEmpty && !out.containsKey('flag')) {
      out['flag'] = parser.flag;
    }
    if (parser.header != null && !out.containsKey('header')) {
      out['header'] = parser.header;
    }
    return out;
  }

  String _extUrl(TvBoxParse parser) {
    final String base = parser.url.trim();
    final int question = base.indexOf('?');
    final Map<String, dynamic> ext = _extPayload(parser);
    if (ext.isEmpty) return base;
    final String encoded = base64Url
        .encode(utf8.encode(jsonEncode(ext)))
        .replaceAll('=', '');
    if (question < 0) return '$base?cat_ext=$encoded';
    return '${base.substring(0, question + 1)}cat_ext=$encoded'
        '&${base.substring(question + 1)}';
  }

  Map<String, String> _extractHeaders(Object? value) {
    if (value is Map) {
      return TvBoxHttpSiteRuntime.headerMapOf(value['header']);
    }
    return const <String, String>{};
  }

  _Extracted? _extract(Object? value, {int depth = 0}) {
    if (depth > 5) return null;
    if (value is String) {
      if (value.startsWith('http://') || value.startsWith('https://')) {
        return _Extracted(value, const <String, String>{});
      }
      return null;
    }
    if (value is Map) {
      final Map<String, dynamic> map = value.cast<String, dynamic>();
      final Map<String, String> headers = TvBoxHttpSiteRuntime.headerMapOf(
        map['header'],
      );
      for (final String key in const <String>['url', 'playUrl', 'play_url']) {
        final Object? v = map[key];
        if (v is String &&
            (v.startsWith('http://') || v.startsWith('https://'))) {
          return _Extracted(v, headers);
        }
      }
      for (final String key in const <String>['data', 'result', 'urls']) {
        final _Extracted? found = _extract(map[key], depth: depth + 1);
        if (found != null) {
          return _Extracted(found.url, {...headers, ...found.header});
        }
      }
      for (final Object? v in map.values) {
        if (v is Map || v is List) {
          final _Extracted? found = _extract(v, depth: depth + 1);
          if (found != null) return found;
        }
      }
    }
    if (value is List) {
      for (final Object? item in value) {
        final _Extracted? found = _extract(item, depth: depth + 1);
        if (found != null) return found;
      }
    }
    return null;
  }
}

class _Extracted {
  const _Extracted(this.url, this.header);
  final String url;
  final Map<String, String> header;
}
