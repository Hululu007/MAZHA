import 'dart:async';

import 'package:m3_catvod/catvod/catvod_api.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/tvbox/parse_engine.dart';

/// Where the playable media URL came from.
enum PlaybackResolutionSource {
  /// The source returned a direct media address.
  direct,

  /// A configured parser (JSON/JAR/WebView) resolved the address.
  parser,

  /// No parser matched and the native WebView sniffer found the media URL.
  sniff,
}

/// Unified result of the *address resolution* stage of playback.
///
/// The transport/proxy stage is deliberately separate: [CatVodRepository]
/// consumes this result and still runs ProxyDecision/SSRF checks before
/// handing anything to Media3.
class PlaybackResolution {
  const PlaybackResolution({
    required this.url,
    required this.headers,
    required this.source,
    this.parserName = '',
    this.elapsedMs = 0,
  });

  final String url;
  final Map<String, String> headers;
  final PlaybackResolutionSource source;
  final String parserName;
  final int elapsedMs;

  /// Redacted summary: hosts and counts only, never signed URLs or header values.
  String summary() {
    final Uri? uri = Uri.tryParse(url);
    return 'source=${source.name} parser=$parserName '
        'host=${uri?.host ?? '-'} hdr=${headers.length} len=${url.length}';
  }
}

/// Typed failure for the playback resolution stage.
class PlaybackResolutionException implements Exception {
  const PlaybackResolutionException({
    required this.code,
    required this.message,
    this.retryable = false,
    this.cause,
  });

  final String code;
  final String message;
  final bool retryable;
  final Object? cause;

  @override
  String toString() => 'PlaybackResolutionException($code): $message';
}

/// Resolves a [PlayerContent] into a concrete media URL plus effective headers.
///
/// This class contains no proxy/transport policy. It only applies TVBox/FongMi
/// `parse` semantics and keeps error causes intact so callers can report
/// "no parser", "parser timeout", "sniff empty" separately instead of folding
/// every failure into a generic empty result.
class PlaybackResolver {
  PlaybackResolver({required this.parseEngine, required this.api});

  final ParseEngine parseEngine;
  final CatVodApi api;

  static bool _looksLikeMedia(String url) {
    final String lower = url.toLowerCase();
    return lower.contains('.m3u8') ||
        lower.contains('.mpd') ||
        lower.contains('.mp4') ||
        lower.contains('.flv') ||
        lower.contains('.m4s');
  }

  Future<PlaybackResolution> resolve({
    required PlayerContent content,
    required String flag,
    required List<TvBoxParse> parsers,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final Stopwatch watch = Stopwatch()..start();
    final String rawUrl = content.url.isNotEmpty
        ? content.url
        : content.playUrl;
    if (rawUrl.trim().isEmpty) {
      throw const PlaybackResolutionException(
        code: 'playback_empty_url',
        message: '站源没有返回播放地址。',
      );
    }

    // TVBox/FongMi contract: parse=0 is a direct address. A URL that already
    // points at a media container is also treated as direct even when a
    // source emits parse=1 (many spiders do this for CDN links).
    if (content.parse == 0 || _looksLikeMedia(rawUrl)) {
      return PlaybackResolution(
        url: rawUrl,
        headers: Map<String, String>.unmodifiable(content.header),
        source: PlaybackResolutionSource.direct,
        elapsedMs: watch.elapsedMilliseconds,
      );
    }

    final List<TvBoxParse> selected = ParseEngine.selectParsers(parsers, flag);
    if (selected.isNotEmpty) {
      try {
        final ParsedMedia? parsed = await parseEngine
            .parse(
              parsers: parsers,
              flag: flag,
              url: rawUrl,
              header: content.header,
              timeoutMs: timeout.inMilliseconds,
            )
            .timeout(timeout + const Duration(seconds: 1));
        if (parsed == null || parsed.url.trim().isEmpty) {
          throw const PlaybackResolutionException(
            code: 'parse_empty',
            message: '配置的解析器没有返回播放地址。',
          );
        }
        return PlaybackResolution(
          url: parsed.url.trim(),
          headers: Map<String, String>.unmodifiable(<String, String>{
            ...content.header,
            ...parsed.header,
          }),
          source: PlaybackResolutionSource.parser,
          parserName: parsed.parser.name,
          elapsedMs: watch.elapsedMilliseconds,
        );
      } on PlaybackResolutionException {
        rethrow;
      } on ParseFailure catch (error) {
        throw PlaybackResolutionException(
          code: 'parse_${error.kind.name}',
          message: error.message,
          retryable:
              error.kind == ParseFailureKind.timeout ||
              error.kind == ParseFailureKind.http ||
              error.kind == ParseFailureKind.emptyResult,
          cause: error,
        );
      } on TimeoutException catch (error) {
        throw PlaybackResolutionException(
          code: 'parse_timeout',
          message: '解析器超时。',
          retryable: true,
          cause: error,
        );
      } on Object catch (error) {
        throw PlaybackResolutionException(
          code: 'parse_failed',
          message: '解析器执行失败。',
          retryable: true,
          cause: error,
        );
      }
    }

    // No configured parser matched this flag. The historical WebView sniffer
    // remains an explicit, observable fallback only in this branch; parser
    // failures above are never silently disguised as a successful sniff.
    try {
      final String? media = await api
          .sniff(rawUrl, timeoutMs: timeout.inMilliseconds)
          .timeout(timeout + const Duration(seconds: 1));
      if (media == null || media.trim().isEmpty) {
        throw const PlaybackResolutionException(
          code: 'sniff_empty',
          message: '线路需要解析，但自动解析没有取到播放地址，先换一条线路试试。',
          retryable: true,
        );
      }
      return PlaybackResolution(
        url: media.trim(),
        headers: Map<String, String>.unmodifiable(content.header),
        source: PlaybackResolutionSource.sniff,
        elapsedMs: watch.elapsedMilliseconds,
      );
    } on PlaybackResolutionException {
      rethrow;
    } on TimeoutException catch (error) {
      throw PlaybackResolutionException(
        code: 'sniff_timeout',
        message: '自动嗅探超时，先换一条线路试试。',
        retryable: true,
        cause: error,
      );
    } on Object catch (error) {
      throw PlaybackResolutionException(
        code: 'sniff_failed',
        message: '自动嗅探失败，先换一条线路试试。',
        retryable: true,
        cause: error,
      );
    }
  }
}
