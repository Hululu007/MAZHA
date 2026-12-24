import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/catvod_api.dart';

void main() {
  group('P10-H search decode compatibility', () {
    test('large search payload decodes on a background isolate', () async {
      final list = <Map<String, String>>[
        for (int i = 0; i < 4000; i++)
          <String, String>{
            'vod_id': 'id-$i',
            'vod_name': '示例$i',
            'vod_play_url': '第1集\$https://media.example.test/v/$i.m3u8',
          },
      ];
      final raw = jsonEncode(<String, Object>{'list': list, 'page': 1});
      expect(raw.length, greaterThan(64 * 1024));
      await Future<void>.delayed(Duration.zero);
      final decoded = await compute(decodeKernelJson, raw);
      expect((decoded['list'] as List).length, 4000);
    });
  });
}
