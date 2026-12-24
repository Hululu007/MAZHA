import 'dart:convert';
import 'dart:io';

import 'package:m3_catvod/catvod/live/epg_parser.dart';
import 'package:m3_catvod/catvod/live/live_parser.dart';
import 'package:m3_catvod/config/tvbox_config.dart';

import 'spider_ext_resolver.dart';
import 'tvbox_http_runtime.dart';
import 'tvbox_persistent_cache.dart';

class LiveLoadError implements Exception {
  const LiveLoadError(this.kind, this.message);
  final String kind;
  final String message;
  @override
  String toString() => 'LiveLoadError($kind): $message';
}

class LiveLoadResult {
  const LiveLoadResult({
    required this.playlist,
    required this.fromCache,
    this.error = '',
    this.epg = emptyEpg,
    this.bytes = 0,
    this.format = 'unknown',
    this.preview = '',
  });

  final LivePlaylist playlist;
  final bool fromCache;
  final String error;
  final EpgTable epg;
  final int bytes;
  final String format;
  final String preview;
}

/// Playback headers registered from a loaded live channel. The live UI passes
/// only a URL to PlayerView, so this registry preserves the headers that were
/// parsed from M3U/TXT/JSON without changing the player API.
class LiveHeaderRegistry {
  static const int maxEntries = 5000;
  static final Map<String, Map<String, String>> _headers =
      <String, Map<String, String>>{};

  static void register(String url, Map<String, String> headers) {
    if (url.isEmpty) return;
    _headers.remove(url);
    if (_headers.length >= maxEntries) {
      _headers.remove(_headers.keys.first);
    }
    _headers[url] = Map<String, String>.unmodifiable(headers);
  }

  static Map<String, String> of(String url) =>
      Map<String, String>.from(_headers[url] ?? const <String, String>{});

  static int get count => _headers.length;

  static void clear() => _headers.clear();
}

typedef LiveSpiderLoader = Future<String> Function(
  String api,
  String ext,
  String flag,
);

class LiveSourceManager {
  LiveSourceManager({
    TvBoxHttpClient? client,
    this.spiderLoader,
    this.persistentCache,
  }) : client = client ?? TvBoxHttpClient();

  final TvBoxHttpClient client;
  final LiveSpiderLoader? spiderLoader;
  static const int maxPlaylistEntries = 64;
  static const int maxEpgEntries = 16;

  final TvBoxPersistentCache? persistentCache;
  final Map<String, LiveLoadResult> _cache = <String, LiveLoadResult>{};
  final Map<String, EpgTable> _epgCache = <String, EpgTable>{};

  void _rememberLoad(String key, LiveLoadResult result) {
    _cache.remove(key);
    _cache[key] = result;
    while (_cache.length > maxPlaylistEntries) {
      _cache.remove(_cache.keys.first);
    }
  }

  void _rememberEpg(String key, EpgTable table) {
    _epgCache.remove(key);
    _epgCache[key] = table;
    while (_epgCache.length > maxEpgEntries) {
      _epgCache.remove(_epgCache.keys.first);
    }
  }

  LiveLoadResult? cached(String url) => _cache[url];

  String _cacheKey(TvBoxLive live) {
    final String url = live.url.trim();
    final String api = live.api.trim();
    if (api.isNotEmpty) {
      // Live Spider entries can share a URL/flag but differ by ext; include
      // all inputs so one source's playlist is never served for another.
      return 'api:$api|url:$url|name:${live.name}|ext:${jsonEncode(live.ext)}';
    }
    if (url.isNotEmpty) return url;
    return 'embedded:${live.name}:${live.groups.length}';
  }

  Future<LiveLoadResult> load(TvBoxLive live, {bool force = false}) async {
    final String key = _cacheKey(live);
    final LiveLoadResult? old = _cache.remove(key);
    if (old != null) _cache[key] = old;
    if (!force && old != null && old.playlist.channelCount > 0) return old;
    final bool embedded = live.groups.isNotEmpty;
    final bool wantsSpider = live.api.trim().isNotEmpty;
    final bool cacheable =
        !embedded && !wantsSpider && live.url.trim().isNotEmpty;
    final TvBoxPersistentCache? cache = persistentCache;

    if (!force && cacheable && cache != null) {
      final TvBoxCacheRead? disk = await cache.read(
        TvBoxCacheNamespaces.lives,
        key,
      );
      if (disk != null && disk.fresh) {
        try {
          final LiveLoadResult result = await _parseLiveResult(
            disk.entry.value,
            live,
            embedded: false,
            fromCache: true,
          );
          if (result.playlist.channelCount > 0) {
            _rememberLoad(key, result);
            return result;
          }
        } on Object {
          // A corrupted/stale on-disk playlist falls through to the network.
        }
      }
    }

    String text = '';
    try {
      if (wantsSpider && spiderLoader != null) {
        // TVBox live entries may point at a Spider (csp_*/JS) instead of a
        // static playlist. The loader owns site lookup and the engine timeout.
        text = await spiderLoader!(
          live.api.trim(),
          jsonEncode(live.ext),
          live.url.trim(),
        );
        if (text.trim().isEmpty) {
          throw const LiveLoadError('spider', '直播 Spider 返回空内容');
        }
      } else if (live.url.trim().isNotEmpty) {
        final HttpResponseData response = await client.get(
          Uri.parse(live.url.trim()),
          siteKey: 'live:${live.name}',
          headers: _baseHeaders(live),
          timeout: live.timeout > 0
              ? Duration(milliseconds: live.timeout)
              : const Duration(seconds: 30),
          maxBytes: 12 * 1024 * 1024,
        );
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw LiveLoadError('http', '直播源 HTTP ${response.statusCode}');
        }
        text = decodeLiveText(response.bytes);
      }
      final LiveLoadResult result = await _parseLiveResult(
        text,
        live,
        embedded: embedded,
        fromCache: false,
      );
      if (cacheable && cache != null) {
        try {
          await cache.write(TvBoxCacheNamespaces.lives, key, text);
        } on Object {
          // A cache failure never invalidates a successful live load.
        }
      }
      _rememberLoad(key, result);
      return result;
    } on Object catch (error) {
      // A refresh failure must not destroy a previously working playlist.
      if (old != null) {
        return LiveLoadResult(
          playlist: old.playlist,
          fromCache: true,
          error: error.toString(),
          epg: old.epg,
          bytes: old.bytes,
          format: old.format,
          preview: old.preview,
        );
      }
      if (cacheable && cache != null) {
        final TvBoxCacheRead? stale = await cache.read(
          TvBoxCacheNamespaces.lives,
          key,
          allowExpired: true,
        );
        if (stale != null) {
          try {
            final LiveLoadResult result = await _parseLiveResult(
              stale.entry.value,
              live,
              embedded: false,
              fromCache: true,
            );
            if (result.playlist.channelCount > 0) {
              final LiveLoadResult withError = LiveLoadResult(
                playlist: result.playlist,
                fromCache: true,
                error: error.toString(),
                epg: result.epg,
                bytes: result.bytes,
                format: result.format,
                preview: result.preview,
              );
              _rememberLoad(key, withError);
              return withError;
            }
          } on Object {
            // fall through to the original live error
          }
        }
      }
      if (error is LiveLoadError) rethrow;
      throw LiveLoadError('fetch', error.toString());
    }
  }

  Future<LiveLoadResult> _parseLiveResult(
    String text,
    TvBoxLive live, {
    required bool embedded,
    required bool fromCache,
  }) async {
    final bool jsonRequested = live.type.toLowerCase().contains('json');
    final bool looksJson =
        text.trimLeft().startsWith('{') || text.trimLeft().startsWith('[');
    final LivePlaylist playlist;
    final String format;
    if (embedded && text.trim().isEmpty) {
      format = 'json';
      playlist = parseLiveJson(<String, dynamic>{
        'groups': live.groups,
      }, live: live);
    } else if (jsonRequested || looksJson) {
      format = 'json';
      final Object? decoded = jsonDecode(text);
      if (decoded is! Map) {
        throw const LiveLoadError('format', '直播 JSON 顶层不是对象');
      }
      playlist = parseLiveJson(decoded.cast<String, dynamic>(), live: live);
    } else {
      playlist = parseLivePlaylist(text);
      format = looksLikeM3u(text)
          ? 'm3u'
          : (text.contains('#genre#') ? 'txt' : 'unknown');
    }
    if (playlist.channelCount == 0 && live.groups.isEmpty) {
      throw const LiveLoadError('empty', '直播源没有解析出频道');
    }
    _register(playlist, live);
    final EpgTable epg = await loadEpgFor(playlist, live);
    return LiveLoadResult(
      playlist: playlist,
      fromCache: fromCache,
      epg: epg,
      bytes: utf8.encode(text).length,
      format: format,
      preview: _previewOf(text),
    );
  }

  Future<EpgTable> loadEpgFor(LivePlaylist playlist, TvBoxLive live) async {
    String url = live.epg.trim();
    if (url.isEmpty) url = playlist.epg.trim();
    if (url.isEmpty) return emptyEpg;
    final Uri? base = Uri.tryParse(live.url.trim());
    if (base != null &&
        (base.scheme == 'http' || base.scheme == 'https') &&
        base.host.isNotEmpty) {
      url = SpiderExtResolver.resolveUrl(live.url.trim(), url);
    }
    try {
      return await fetchEpg(url);
    } on Object {
      // 节目单失败不影响频道清单：直播源本身仍可用。
      return emptyEpg;
    }
  }

  Future<EpgTable> fetchEpg(String url, {bool force = false}) async {
    final String target = url.trim();
    if (target.isEmpty) return emptyEpg;
    final EpgTable? cachedTable = _epgCache.remove(target);
    if (cachedTable != null) _epgCache[target] = cachedTable;
    if (!force && cachedTable != null && !cachedTable.isEmpty) {
      return cachedTable;
    }
    final TvBoxPersistentCache? cache = persistentCache;
    if (!force && cache != null) {
      final TvBoxCacheRead? disk = await cache.read(
        TvBoxCacheNamespaces.epg,
        target,
      );
      if (disk != null && disk.fresh) {
        final EpgTable table = parseXmltv(disk.entry.value);
        if (!table.isEmpty) {
          _rememberEpg(target, table);
          return table;
        }
      }
    }
    try {
      final HttpResponseData response = await client.get(
        Uri.parse(target),
        siteKey: 'epg',
        timeout: const Duration(seconds: 20),
        maxBytes: 32 * 1024 * 1024,
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw LiveLoadError('epg-http', 'EPG HTTP ${response.statusCode}');
      }
      List<int> bytes = response.bytes;
      if (bytes.length >= 2 && bytes[0] == 0x1f && bytes[1] == 0x8b) {
        bytes = gzip.decode(bytes);
      }
      final String text = utf8.decode(bytes, allowMalformed: true);
      final EpgTable table = parseXmltv(text);
      if (!table.isEmpty) {
        _rememberEpg(target, table);
        if (cache != null) {
          try {
            await cache.write(TvBoxCacheNamespaces.epg, target, text);
          } on Object {
            // Cache capacity is bounded; oversized EPG files still load live.
          }
        }
      }
      return table;
    } on Object {
      if (cache != null) {
        final TvBoxCacheRead? stale = await cache.read(
          TvBoxCacheNamespaces.epg,
          target,
          allowExpired: true,
        );
        if (stale != null) {
          final EpgTable table = parseXmltv(stale.entry.value);
          if (!table.isEmpty) {
            _rememberEpg(target, table);
            return table;
          }
        }
      }
      rethrow;
    }
  }

  String _previewOf(String text) {
    final String flat = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return flat.length <= 80 ? flat : '${flat.substring(0, 80)}…';
  }

  Map<String, String> _baseHeaders(TvBoxLive live) {
    final Map<String, String> headers = <String, String>{
      ...TvBoxHttpSiteRuntime.headerMapOf(live.header),
    };
    if (live.ua.isNotEmpty) headers.putIfAbsent('user-agent', () => live.ua);
    if (live.referer.isNotEmpty) {
      headers.putIfAbsent('referer', () => live.referer);
    }
    if (live.origin.isNotEmpty) {
      headers.putIfAbsent('origin', () => live.origin);
    }
    return headers;
  }

  void _register(LivePlaylist playlist, TvBoxLive live) {
    final Map<String, String> base = _baseHeaders(live);
    for (final LiveGroup group in playlist.groups) {
      for (final LiveChannel channel in group.channels) {
        final Map<String, String> headers = <String, String>{
          ...base,
          ...channel.headers,
        };
        if (channel.userAgent.isNotEmpty) {
          headers.putIfAbsent('user-agent', () => channel.userAgent);
        }
        for (final String url in channel.urls) {
          LiveHeaderRegistry.register(url, headers);
        }
      }
    }
  }

  /// Parse TVBox/FongMi live JSON. Both legacy `groups[].channels` and newer
  /// `groups[].channel` spellings are accepted.
  static LivePlaylist parseLiveJson(
    Map<String, dynamic> json, {
    TvBoxLive? live,
  }) {
    final List<LiveGroup> groups = <LiveGroup>[];

    List<LiveChannel> parseChannels(Object? rawChannels) {
      final List<LiveChannel> channels = <LiveChannel>[];
      if (rawChannels is! List) return channels;
      for (final Object? c in rawChannels) {
        if (c is! Map) continue;
        final Map<String, dynamic> cm = c.cast<String, dynamic>();
        final String name = (cm['name'] ?? cm['title'] ?? '').toString().trim();
        if (name.isEmpty) continue;
        final List<String> urls = <String>[];
        final Object? rawUrl = cm['urls'] ?? cm['url'];
        if (rawUrl is List) {
          urls.addAll(
            rawUrl
                .map((Object? e) => e.toString().trim())
                .where((String e) => e.isNotEmpty),
          );
        } else if (rawUrl is String && rawUrl.trim().isNotEmpty) {
          urls.addAll(
            rawUrl
                .split(RegExp(r'[\n#]+'))
                .map((String e) => e.trim())
                .where((String e) => e.isNotEmpty),
          );
        }
        final Object? rawHeaderValue = cm['header'] ?? cm['headers'];
        Map<String, String> header = <String, String>{};
        if (rawHeaderValue is Map) {
          header = TvBoxHttpSiteRuntime.headerMapOf(rawHeaderValue);
        } else if (rawHeaderValue is String) {
          final String rawHeader = rawHeaderValue.trim();
          if (rawHeader.startsWith('{')) {
            try {
              final Object? decoded = jsonDecode(rawHeader);
              if (decoded is Map) {
                header = TvBoxHttpSiteRuntime.headerMapOf(decoded);
              }
            } on Object {
              // Ignore malformed inline header JSON; the channel URL remains.
            }
          } else {
            header = <String, String>{
              for (final String pair in rawHeader.split('&'))
                if (pair.contains('='))
                  pair.substring(0, pair.indexOf('=')): pair.substring(
                    pair.indexOf('=') + 1,
                  ),
            };
          }
        }
        channels.add(
          LiveChannel(
            name: name,
            number: (cm['number'] ?? '').toString(),
            logo: (cm['logo'] ?? '').toString(),
            tvgId: (cm['tvgId'] ?? cm['tvg_id'] ?? '').toString(),
            tvgName: (cm['tvgName'] ?? cm['tvg_name'] ?? '').toString(),
            userAgent: (cm['ua'] ?? '').toString(),
            urls: urls,
            headers: header,
          ),
        );
      }
      return channels;
    }

    final Object? rawGroups = json['groups'] ?? json['lives'] ?? json['list'];
    if (rawGroups is List) {
      for (final Object? g in rawGroups) {
        if (g is! Map) continue;
        final Map<String, dynamic> gm = g.cast<String, dynamic>();
        final String groupName = (gm['name'] ?? gm['group'] ?? '未分组')
            .toString();
        final List<LiveChannel> channels = parseChannels(
          gm['channels'] ?? gm['channel'] ?? gm['list'] ?? gm['items'],
        );
        if (channels.isNotEmpty) {
          groups.add(LiveGroup(name: groupName, channels: channels));
        }
      }
    } else {
      final List<LiveChannel> channels = parseChannels(
        json['channels'] ?? json['channel'],
      );
      if (channels.isNotEmpty) {
        groups.add(
          LiveGroup(
            name: (json['group'] ?? json['name'] ?? '未分组').toString(),
            channels: channels,
          ),
        );
      }
    }
    return LivePlaylist(
      epg: (json['epg'] ?? json['epgUrl'] ?? live?.epg ?? '').toString(),
      groups: groups,
    );
  }
}
