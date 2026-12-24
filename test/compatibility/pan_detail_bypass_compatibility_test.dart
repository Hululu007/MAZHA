// P10-H：网盘搜索源把分享链接直接当作 vod_id 时，详情阶段不能再把链接
// 交给第三方 spider detail —— 部分 guard 在分享无权限/失效时会直接
// finish Activity（实测会让整个应用退出，且 Dart 侧没有可捕获的异常）。
// 本测试验证窄口径旁路：只有“明确的网盘分享 URL”才合成单集 Vod；
// 普通点播详情仍然走原生 detail。
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:m3_catvod/catvod/catvod_api.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/catvod/catvod_repository.dart';
import 'package:m3_catvod/catvod/kernel_route.dart';

class _RecordingDetailApi extends CatVodApi {
  int detailCalls = 0;
  String detailJson = '{"list":[]}';

  @override
  Future<String> detail(String siteKey, List<String> ids) async {
    detailCalls++;
    return detailJson;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PanDetailBypassCompatibility', () {
    test(
      'share URL vodId is synthesized without calling spider detail',
      () async {
        final _RecordingDetailApi api = _RecordingDetailApi();
        final CatVodRepository repo = CatVodRepository(
          api: api,
          routeMode: RouteMode.off,
        );
        const String share = 'https://pan.baidu.com/s/1demo';

        final Vod? vod = await repo.detail('demo', share);

        expect(api.detailCalls, 0);
        expect(vod, isNotNull);
        expect(vod!.vodName, '网盘分享');
        expect(vod.vodPlayFrom, '网盘');
        expect(vod.episodeGroups, hasLength(1));
        expect(vod.episodeGroups.first.flag, '网盘');
        expect(vod.episodeGroups.first.episodes.first.url, share);
      },
    );

    test('ordinary vodId still resolves through native detail', () async {
      final _RecordingDetailApi api = _RecordingDetailApi()
        ..detailJson = jsonEncode(<String, Object?>{
          'list': <Object?>[
            <String, Object?>{
              'vod_id': '42',
              'vod_name': 'Demo',
              'vod_play_from': 'line',
              'vod_play_url':
                  'E1\$https://media.example.test/video/demo/index.m3u8',
            },
          ],
        });
      final CatVodRepository repo = CatVodRepository(
        api: api,
        routeMode: RouteMode.off,
      );

      final Vod? vod = await repo.detail('demo', '42');

      expect(api.detailCalls, 1);
      expect(vod, isNotNull);
      expect(vod!.vodName, 'Demo');
      expect(vod.vodId, '42');
    });
  });
}
