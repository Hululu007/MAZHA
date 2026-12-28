import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/guard_pan_registry.dart';

void main() {
  group('GuardPanRegistry', () {
    test(
      'uses the real Guard resolver registry instead of Chinese aliases',
      () {
        final String raw = jsonEncode(<String, Object?>{
          'guard': true,
          'lines': <String, Object?>{
            'quark': <String>['夸父原', '夸父智'],
            'uc': <String>['优汐智', '优汐无限'],
            'aliyun': <String>['阿狸原', '阿狸智'],
            'baidu': <String>['嘟嘟无限'],
          },
        });

        expect(GuardPanRegistry.resolve(raw, '夸父原1').providerId, 'quark');
        expect(GuardPanRegistry.resolve(raw, '夸父智2').providerId, 'quark');
        expect(GuardPanRegistry.resolve(raw, '优汐无限3').providerId, 'uc');
        expect(GuardPanRegistry.resolve(raw, '阿狸智1').providerId, 'aliyun');
        expect(GuardPanRegistry.resolve(raw, '嘟嘟无限4').providerId, 'baidu');
      },
    );

    test(
      'returns UNKNOWN for an unregistered line and CONFLICT for shared names',
      () {
        final String raw = jsonEncode(<String, Object?>{
          'guard': true,
          'lines': <String, Object?>{
            'quark': <String>['共享线路'],
            'baidu': <String>['共享线路'],
          },
        });

        final GuardPanLineMatch unknown = GuardPanRegistry.resolve(raw, '别的线路');
        expect(unknown.status, 'UNKNOWN');
        expect(unknown.resolved, isFalse);

        final GuardPanLineMatch conflict = GuardPanRegistry.resolve(
          raw,
          '共享线路1',
        );
        expect(conflict.status, 'CONFLICT');
        expect(conflict.conflictProviders, <String>['baidu', 'quark']);
        expect(conflict.resolved, isFalse);
      },
    );

    test('non-guard or malformed registry output never guesses a provider', () {
      expect(GuardPanRegistry.resolve('', '夸父原1').isGuard, isFalse);
      expect(GuardPanRegistry.resolve('not-json', '夸父原1').providerId, isEmpty);
      expect(
        GuardPanRegistry.resolve(
          jsonEncode(<String, Object?>{'guard': false}),
          '夸父原1',
        ).isGuard,
        isFalse,
      );
    });

    test('rejects a loose prefix without a numeric slot suffix', () {
      final String raw = jsonEncode(<String, Object?>{
        'guard': true,
        'lines': <String, Object?>{
          'quark': <String>['夸父原'],
        },
      });
      expect(GuardPanRegistry.resolve(raw, '夸父原A').status, 'UNKNOWN');
      expect(GuardPanRegistry.resolve(raw, '夸父原').providerId, 'quark');
      expect(GuardPanRegistry.resolve(raw, '夸父原12').providerId, 'quark');
    });
  });
}
