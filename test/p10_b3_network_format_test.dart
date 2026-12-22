// P10-B3：网络状态分类 / 代理一致性 / HLS-DASH 格式提示。
//
// 覆盖：
// 1. classifyPlaybackFailure 对 408/429/5xx 与 DNS/TLS/网络文案的分类，且不误判集号；
// 2. MediaTransportPlan 的检测扩展、代理降级（proxyActive/fallback）与探测状态；
// 3. CatVodRepository 代理成功/失败/抛异常时计划与 URL 一致；
// 4. VideoPlayerFacade 的 HLS/DASH formatHint 与 transport 优先语义。
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';

import 'package:m3_catvod/catvod/catvod_api.dart';
import 'package:m3_catvod/catvod/catvod_repository.dart';
import 'package:m3_catvod/catvod/kernel_route.dart';
import 'package:m3_catvod/catvod/media_plan.dart';
import 'package:m3_catvod/catvod/playback_recovery.dart';
import 'package:m3_catvod/ui/player/controller/player_facade.dart';

class _FakeApi extends CatVodApi {
  _FakeApi({this.playerJson = '{}', this.proxied, this.proxyThrows = false});

  String playerJson;
  String? proxied;
  bool proxyThrows;
  final List<String> proxyUrls = <String>[];
  final List<Map<String, String>> proxyHeaders = <Map<String, String>>[];
  final List<String?> proxyKinds = <String?>[];

  @override
  Future<String> player({
    required String siteKey,
    required String flag,
    required String id,
    List<String> vipFlags = const <String>[],
  }) async => playerJson;

  @override
  Future<String?> proxyMediaUrl(
    String url, {
    Map<String, String> headers = const <String, String>{},
    String? kind,
  }) async {
    proxyUrls.add(url);
    proxyHeaders.add(Map<String, String>.of(headers));
    proxyKinds.add(kind);
    if (proxyThrows) {
      throw StateError('proxy down');
    }
    return proxied;
  }
}

class _ProbeAdapter implements HttpClientAdapter {
  _ProbeAdapter(this.response);

  final ResponseBody response;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return response;
  }

  @override
  void close({bool force = false}) {}
}

Dio _probeDio(ResponseBody response) => Dio(
  BaseOptions(
    validateStatus: (_) => true,
    connectTimeout: const Duration(seconds: 2),
    receiveTimeout: const Duration(seconds: 2),
  ),
)..httpClientAdapter = _ProbeAdapter(response);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('HTTP 状态码解析与失败分类', () {
    test('只从状态语境提取 3 位状态码', () {
      expect(
        parsePlaybackHttpStatus('HttpDataSourceException: Response code: 503'),
        503,
      );
      expect(
        parsePlaybackHttpStatus(
          'java.io.IOException: HTTP/1.1 429 Too Many Requests',
        ),
        429,
      );
      expect(parsePlaybackHttpStatus('status code 408'), 408);
      expect(parsePlaybackHttpStatus('HTTP 502'), 502);
      expect(parsePlaybackHttpStatus('status=404'), 404);
      expect(parsePlaybackHttpStatus('第404集 已看完'), isNull);
      expect(
        parsePlaybackHttpStatus('error 2001: ERROR_CODE_IO_BAD_HTTP_STATUS'),
        isNull,
      );
      expect(parsePlaybackHttpStatus(''), isNull);
    });

    test('408→timeout，429/5xx→network，并记录状态码', () {
      for (final (int code, PlaybackFailureKind kind)
          in <(int, PlaybackFailureKind)>[
            (408, PlaybackFailureKind.timeout),
            (429, PlaybackFailureKind.network),
            (500, PlaybackFailureKind.network),
            (502, PlaybackFailureKind.network),
            (503, PlaybackFailureKind.network),
            (504, PlaybackFailureKind.network),
          ]) {
        final PlaybackFailure fromArg = classifyPlaybackFailure(
          statusCode: code,
        );
        expect(fromArg.kind, kind, reason: 'code=$code');
        expect(fromArg.statusCode, code);
      }

      final fromText = classifyPlaybackFailure(
        raw: 'Source error: Response code: 503',
      );
      expect(fromText.kind, PlaybackFailureKind.network);
      expect(fromText.statusCode, 503);

      final fromHttp = classifyPlaybackFailure(
        raw: 'HTTP/1.1 429 Too Many Requests',
      );
      expect(fromHttp.kind, PlaybackFailureKind.network);
      expect(fromHttp.statusCode, 429);
    });

    test('DNS/TLS/连接/限流/服务端文案归网络层', () {
      for (final String raw in <String>[
        'java.net.UnknownHostException: cdn.example.invalid',
        'Failed host lookup: media.example.com',
        'javax.net.ssl.SSLHandshakeException: Handshake failed',
        'Connection refused',
        'Too many requests',
        'Service Unavailable',
        '请求过于频繁',
      ]) {
        expect(
          classifyPlaybackFailure(raw: raw).kind,
          PlaybackFailureKind.network,
          reason: raw,
        );
      }
      expect(
        classifyPlaybackFailure(raw: 'Request timeout').kind,
        PlaybackFailureKind.timeout,
      );
    });

    test('旧语义保持：无具体状态码的 BAD_HTTP_STATUS、集号与解码器', () {
      expect(
        classifyPlaybackFailure(
          raw: 'Video player had error 2001: ERROR_CODE_IO_BAD_HTTP_STATUS',
        ).kind,
        PlaybackFailureKind.forbidden,
      );
      expect(
        classifyPlaybackFailure(raw: '第404集 已看完').kind,
        PlaybackFailureKind.unknown,
      );
      expect(
        classifyPlaybackFailure(raw: 'MediaCodec decoder error').kind,
        PlaybackFailureKind.decoder,
      );
    });
  });

  group('MediaTransportPlan B3 扩展', () {
    test('query 键/值扩展与 MIME 扩展', () {
      expect(
        MediaPlanBuilder.detectKind(url: 'https://a.example/play?type=hls'),
        MediaKind.hls,
      );
      expect(
        MediaPlanBuilder.detectKind(url: 'https://a.example/play?ext=.mpd'),
        MediaKind.dash,
      );
      expect(
        MediaPlanBuilder.detectKind(url: 'https://a.example/play?format=DASH'),
        MediaKind.dash,
      );
      expect(
        MediaPlanBuilder.detectKind(
          url: 'https://a.example/x',
          mimeHint: 'application/x-mpegURL',
        ),
        MediaKind.hls,
      );
      expect(
        MediaPlanBuilder.detectKind(
          url: 'https://a.example/x',
          mimeHint: 'application/dash+xml; charset=utf-8',
        ),
        MediaKind.dash,
      );
    });

    test('代理降级状态与摘要：needsProxy 保留、proxyActive=false', () {
      const String url = 'https://cdn.example/a.m3u8?sign=SECRET_SIGNATURE';
      final MediaTransportPlan plan = MediaPlanBuilder.build(
        url: url,
        headers: const <String, String>{'Cookie': 'UID=SECRET_TOKEN'},
        refresh: MediaRefreshSource.siteSource,
      );
      expect(plan.proxyActive, isTrue);
      expect(plan.proxyFallbackReason, '');

      final MediaTransportPlan degraded = plan.withProxyUnavailable(
        'proxy-unavailable',
      );
      expect(degraded.needsProxy, isTrue);
      expect(degraded.proxyActive, isFalse);
      expect(degraded.proxyFallbackReason, 'proxy-unavailable');
      final String line = degraded.summary();
      expect(line.contains('proxy=degraded'), isTrue);
      expect(line.contains('fallback=proxy-unavailable'), isTrue);
      expect(line.contains('SECRET_SIGNATURE'), isFalse);
      expect(line.contains('SECRET_TOKEN'), isFalse);

      final MediaTransportPlan degradedEmpty = plan.withProxyUnavailable('  ');
      expect(degradedEmpty.proxyFallbackReason, 'proxy-unavailable');
    });

    test('探测状态与 blocked 标记，换 URL 时保留', () {
      final MediaTransportPlan plan =
          MediaPlanBuilder.build(
            url: 'https://cdn.example/a.mp4',
            refresh: MediaRefreshSource.siteSource,
          ).withProbe(
            supportsRange: true,
            contentLength: 1024,
            probeStatusCode: 403,
          );
      expect(plan.probeStatusCode, 403);
      expect(plan.probeBlocked, isTrue);
      final String line = plan.summary();
      expect(line.contains('probe=403'), isTrue);
      expect(line.contains('blocked=yes'), isTrue);

      final MediaTransportPlan proxied = plan.withUrl(
        'http://127.0.0.1:9978/proxy?do=segment&u=x',
      );
      expect(proxied.probeStatusCode, 403);
      expect(proxied.supportsRange, isTrue);
      expect(proxied.contentLength, 1024);

      final MediaTransportPlan html = MediaPlanBuilder.build(
        url: 'https://cdn.example/a.mp4',
        refresh: MediaRefreshSource.siteSource,
        mimeHint: 'text/html; charset=utf-8',
      ).withProbe(probeStatusCode: 200);
      expect(html.probeBlocked, isTrue);
    });
  });

  group('CatVodRepository 代理一致性', () {
    test('直链 HLS：代理成功 → URL 换成代理地址且 proxyActive', () async {
      final _FakeApi api = _FakeApi(
        proxied: 'http://127.0.0.1:9978/proxy?do=m3u8&u=x',
      );
      final CatVodRepository repo = CatVodRepository(
        api: api,
        routeMode: RouteMode.off,
      );
      const String origin = 'https://cdn.example/live.m3u8';
      final content = await repo.player(siteKey: 'demo', flag: 'f', id: origin);
      expect(api.proxyUrls, <String>[origin]);
      expect(api.proxyKinds, <String?>['hls']);
      expect(content.url, 'http://127.0.0.1:9978/proxy?do=m3u8&u=x');
      expect(content.transport?.kind, MediaKind.hls);
      expect(content.transport?.needsProxy, isTrue);
      expect(content.transport?.proxyActive, isTrue);
      expect(content.transport?.proxyFallbackReason, '');
      expect(content.transport?.url, content.url);
    });

    test('直链 HLS：代理失败/抛异常 → 保留直链并标注降级', () async {
      for (final bool throws in <bool>[false, true]) {
        final _FakeApi api = _FakeApi(proxied: null, proxyThrows: throws);
        final CatVodRepository repo = CatVodRepository(
          api: api,
          routeMode: RouteMode.off,
        );
        const String origin = 'https://cdn.example/live.m3u8';
        final content = await repo.player(
          siteKey: 'demo',
          flag: 'f',
          id: origin,
        );
        expect(api.proxyUrls, <String>[origin]);
        expect(content.url, origin);
        expect(content.transport?.needsProxy, isTrue);
        expect(content.transport?.proxyActive, isFalse);
        expect(content.transport?.proxyFallbackReason, 'proxy-unavailable');
        expect(content.transport?.summary().contains('proxy=degraded'), isTrue);
      }
    });

    test('直链 MP4：不强制代理时直连、不调用代理；forceProxy 时走代理', () async {
      final _FakeApi api = _FakeApi();
      final CatVodRepository repo = CatVodRepository(
        api: api,
        routeMode: RouteMode.off,
      );
      const String origin = 'https://cdn.example/movie.mp4';
      final direct = await repo.player(siteKey: 'demo', flag: 'f', id: origin);
      expect(api.proxyUrls, isEmpty);
      expect(direct.transport?.needsProxy, isFalse);
      expect(direct.transport?.proxyActive, isFalse);

      api.proxied = 'http://127.0.0.1:9978/proxy?do=segment&u=y';
      final forced = await repo.player(
        siteKey: 'demo',
        flag: 'f',
        id: origin,
        forceProxy: true,
      );
      expect(api.proxyUrls, <String>[origin]);
      expect(api.proxyKinds, <String?>['directFile']);
      expect(forced.url, api.proxied);
      expect(forced.transport?.needsProxy, isTrue);
      expect(forced.transport?.proxyReason, 'direct-low-speed');
      expect(forced.transport?.proxyActive, isTrue);
    });

    test('直链 DASH：本地代理无清单重写能力，保留直链并标注降级', () async {
      final _FakeApi api = _FakeApi(
        proxied: 'http://127.0.0.1:9978/proxy?do=segment&u=mpd',
      );
      final CatVodRepository repo = CatVodRepository(
        api: api,
        routeMode: RouteMode.off,
      );
      const String origin = 'https://cdn.example/v/manifest.mpd';
      final content = await repo.player(
        siteKey: 'demo',
        flag: 'f',
        id: origin,
        forceProxy: true,
      );
      expect(api.proxyUrls, isEmpty);
      expect(content.url, origin);
      expect(content.transport?.kind, MediaKind.dash);
      expect(content.transport?.needsProxy, isTrue);
      expect(content.transport?.proxyActive, isFalse);
      expect(
        content.transport?.proxyFallbackReason,
        'dash-proxy-unsupported',
      );
    });

    test('CatVodApi.proxyMediaUrl 把 kind 透传到通道', () async {
      const MethodChannel channel = MethodChannel('com.m3catvod/catvod');
      final List<MethodCall> calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
            calls.add(call);
            return 'http://127.0.0.1:9978/proxy?do=m3u8&u=x';
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });
      final String? result = await CatVodApi(channel: channel).proxyMediaUrl(
        'https://cdn.example/live.m3u8',
        headers: const <String, String>{'Referer': 'https://site.example/'},
        kind: 'hls',
      );
      expect(result, 'http://127.0.0.1:9978/proxy?do=m3u8&u=x');
      expect(calls.single.method, 'proxyMediaUrl');
      final Map<Object?, Object?> args =
          calls.single.arguments as Map<Object?, Object?>;
      expect(args['kind'], 'hls');
      expect(args['url'], 'https://cdn.example/live.m3u8');
    });

    test('内核媒体地址：探测到的 403 与 HTML 类型写进 transport', () async {
      final _FakeApi api = _FakeApi(
        playerJson: '{"parse":0,"url":"https://cdn.example/movie.mp4"}',
      );
      final Dio dio = _probeDio(
        ResponseBody.fromString(
          'not a video',
          403,
          headers: <String, List<String>>{
            Headers.contentTypeHeader: <String>['text/html; charset=utf-8'],
            Headers.contentLengthHeader: <String>['11'],
          },
        ),
      );
      final CatVodRepository repo = CatVodRepository(
        dio: dio,
        api: api,
        routeMode: RouteMode.off,
      );
      final content = await repo.player(siteKey: 'demo', flag: 'f', id: '101');
      final adapter = dio.httpClientAdapter as _ProbeAdapter;
      expect(adapter.requests.single.headers['Range'], 'bytes=0-1');
      expect(content.transport?.probeStatusCode, 403);
      expect(content.transport?.probeBlocked, isTrue);
      expect(content.transport?.kind, MediaKind.directFile);
      expect(content.transport?.needsProxy, isFalse);
      expect(content.transport?.summary().contains('probe=403'), isTrue);
    });

    test('内核媒体地址：206 + Content-Range 记录 supportsRange 与长度', () async {
      final _FakeApi api = _FakeApi(
        playerJson: '{"parse":0,"url":"https://cdn.example/movie.mp4"}',
      );
      final Dio dio = _probeDio(
        ResponseBody.fromString(
          'ok',
          206,
          headers: <String, List<String>>{
            Headers.contentTypeHeader: <String>['video/mp4'],
            'content-range': <String>['bytes 0-1/2048'],
          },
        ),
      );
      final CatVodRepository repo = CatVodRepository(
        dio: dio,
        api: api,
        routeMode: RouteMode.off,
      );
      final content = await repo.player(siteKey: 'demo', flag: 'f', id: '101');
      expect(content.transport?.probeStatusCode, 206);
      expect(content.transport?.probeBlocked, isFalse);
      expect(content.transport?.supportsRange, isTrue);
      expect(content.transport?.contentLength, 2048);
    });
  });

  group('VideoPlayerFacade HLS/DASH formatHint', () {
    test('DASH 显式信号与不误判', () {
      expect(
        isDashSourceUrl('http://127.0.0.1:9978/proxy?do=mpd&url=x'),
        isTrue,
      );
      expect(isDashSourceUrl('https://cdn.example/v/manifest.MPD?t=1'), isTrue);
      expect(
        isDashSourceUrl('http://127.0.0.1:9978/proxy?do=segment&url=x.mpd'),
        isFalse,
      );
      expect(isDashSourceUrl('https://cdn.example/v/a.mp4'), isFalse);
      expect(isDashSourceUrl('https://cdn.example/mpd/1.mp4'), isFalse);
      expect(isDashSourceUrl('not a url'), isFalse);
    });

    test('plan 提示优先，未知时回退 URL 信号', () {
      expect(
        videoFormatHintFor(
          'https://cdn.example/v/play',
          mediaKind: MediaKind.hls,
        ),
        VideoFormat.hls,
      );
      expect(
        videoFormatHintFor(
          'https://cdn.example/v/play',
          mediaKind: MediaKind.dash,
        ),
        VideoFormat.dash,
      );
      expect(
        videoFormatHintFor(
          'https://cdn.example/v/index.m3u8',
          mediaKind: MediaKind.directFile,
        ),
        isNull,
      );
      expect(
        videoFormatHintFor('https://cdn.example/v/index.m3u8'),
        VideoFormat.hls,
      );
      expect(
        videoFormatHintFor('https://cdn.example/v/manifest.mpd'),
        VideoFormat.dash,
      );
      expect(videoFormatHintFor('https://cdn.example/v/a.mp4'), isNull);
    });

    test('buildNetworkController 传 DASH hint，URL 与 headers 不变', () {
      const String url = 'http://127.0.0.1:9978/proxy?do=mpd&url=x';
      const Map<String, String> headers = <String, String>{
        'Referer': 'https://site.example/',
      };
      final VideoPlayerController c = VideoPlayerFacade.buildNetworkController(
        url,
        headers,
        mediaKind: MediaKind.dash,
      );
      expect(c.formatHint, VideoFormat.dash);
      expect(c.dataSource, url);
      expect(c.httpHeaders, same(headers));

      final VideoPlayerController byUrl =
          VideoPlayerFacade.buildNetworkController(
            'https://cdn.example/v/manifest.mpd',
            const <String, String>{},
          );
      expect(byUrl.formatHint, VideoFormat.dash);
    });
  });
}
