import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/catvod_api.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/catvod/playback_resolver.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/tvbox/parse_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const TvBoxParse parser = TvBoxParse(
    name: 'vip-parser',
    type: 1,
    url: 'https://parse.example.test/api',
    flag: <String>['vip'],
  );
  const PlayerContent pageContent = PlayerContent(
    parse: 1,
    url: 'https://site.example.test/watch/1',
    header: <String, String>{'Referer': 'https://site.example.test/'},
  );

  test(
    'parse=0 direct address keeps source headers and never sniffs',
    () async {
      final _FakeApi api = _FakeApi();
      final PlaybackResolver resolver = PlaybackResolver(
        parseEngine: _FakeParseEngine(api: api),
        api: api,
      );
      final PlaybackResolution result = await resolver.resolve(
        content: const PlayerContent(
          parse: 0,
          url: 'https://cdn.example.test/video.mp4',
          header: <String, String>{'Cookie': 'sid=abc'},
        ),
        flag: 'vip',
        parsers: const <TvBoxParse>[parser],
      );
      expect(result.source, PlaybackResolutionSource.direct);
      expect(result.url, 'https://cdn.example.test/video.mp4');
      expect(result.headers['Cookie'], 'sid=abc');
      expect(api.sniffCalls, 0);
    },
  );

  test(
    'matching parser result keeps parser headers and reports parser name',
    () async {
      final _FakeApi api = _FakeApi();
      final PlaybackResolver resolver = PlaybackResolver(
        parseEngine: _FakeParseEngine(
          api: api,
          result: const ParsedMedia(
            url: 'https://cdn.example.test/media.m3u8',
            parser: parser,
            header: <String, String>{'User-Agent': 'parser-ua'},
          ),
        ),
        api: api,
      );
      final PlaybackResolution result = await resolver.resolve(
        content: pageContent,
        flag: 'vip',
        parsers: const <TvBoxParse>[parser],
      );
      expect(result.source, PlaybackResolutionSource.parser);
      expect(result.parserName, 'vip-parser');
      expect(result.headers['Referer'], 'https://site.example.test/');
      expect(result.headers['User-Agent'], 'parser-ua');
      expect(api.sniffCalls, 0);
    },
  );

  test(
    'configured parser failure is typed and never falls back to sniff',
    () async {
      final _FakeApi api = _FakeApi(
        sniffResult: 'https://cdn.example.test/sniff.mp4',
      );
      final PlaybackResolver resolver = PlaybackResolver(
        parseEngine: _FakeParseEngine(
          api: api,
          error: const ParseFailure(ParseFailureKind.timeout, '解析接口超时'),
        ),
        api: api,
      );
      await expectLater(
        resolver.resolve(
          content: pageContent,
          flag: 'vip',
          parsers: const <TvBoxParse>[parser],
        ),
        throwsA(
          isA<PlaybackResolutionException>()
              .having((e) => e.code, 'code', 'parse_timeout')
              .having((e) => e.retryable, 'retryable', isTrue)
              .having((e) => e.cause, 'cause', isA<ParseFailure>()),
        ),
      );
      expect(api.sniffCalls, 0);
    },
  );

  test('no matching parser uses sniff fallback and reports it', () async {
    final _FakeApi api = _FakeApi(
      sniffResult: 'https://cdn.example.test/sniff.mp4',
    );
    final PlaybackResolver resolver = PlaybackResolver(
      parseEngine: _FakeParseEngine(api: api),
      api: api,
    );
    final PlaybackResolution result = await resolver.resolve(
      content: pageContent,
      flag: 'other-flag',
      parsers: const <TvBoxParse>[parser],
    );
    expect(result.source, PlaybackResolutionSource.sniff);
    expect(result.url, 'https://cdn.example.test/sniff.mp4');
    expect(api.sniffCalls, 1);
  });

  test('empty URL is rejected with a stable code', () async {
    final _FakeApi api = _FakeApi();
    final PlaybackResolver resolver = PlaybackResolver(
      parseEngine: _FakeParseEngine(api: api),
      api: api,
    );
    await expectLater(
      resolver.resolve(
        content: const PlayerContent(parse: 0, url: ''),
        flag: 'vip',
        parsers: const <TvBoxParse>[],
      ),
      throwsA(
        isA<PlaybackResolutionException>().having(
          (e) => e.code,
          'code',
          'playback_empty_url',
        ),
      ),
    );
    expect(api.sniffCalls, 0);
  });

  test(
    'media-looking URL stays direct even when source sets parse=1',
    () async {
      final _FakeApi api = _FakeApi();
      final PlaybackResolver resolver = PlaybackResolver(
        parseEngine: _FakeParseEngine(api: api),
        api: api,
      );
      final PlaybackResolution result = await resolver.resolve(
        content: const PlayerContent(
          parse: 1,
          url: 'https://cdn.example.test/already.mp4',
        ),
        flag: 'vip',
        parsers: const <TvBoxParse>[parser],
      );
      expect(result.source, PlaybackResolutionSource.direct);
      expect(api.sniffCalls, 0);
    },
  );
}

class _FakeApi extends CatVodApi {
  _FakeApi({this.sniffResult}) : super(channel: const MethodChannel('test'));

  final String? sniffResult;
  int sniffCalls = 0;

  @override
  Future<String?> sniff(String url, {int timeoutMs = 12000}) async {
    sniffCalls++;
    return sniffResult;
  }
}

class _FakeParseEngine extends ParseEngine {
  _FakeParseEngine({required super.api, this.result, this.error});

  final ParsedMedia? result;
  final ParseFailure? error;

  @override
  Future<ParsedMedia?> parse({
    required List<TvBoxParse> parsers,
    required String flag,
    required String url,
    Map<String, String> header = const <String, String>{},
    int timeoutMs = 12000,
  }) async {
    final ParseFailure? failure = error;
    if (failure != null) {
      throw failure;
    }
    return result;
  }
}
