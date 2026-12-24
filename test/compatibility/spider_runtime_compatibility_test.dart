// P10-H H10: spider runtime routing / registry lifecycle compatibility.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'package:m3_catvod/tvbox/site_registry.dart';

void main() {
  group('SpiderRuntimeCompatibility', () {
    test(
      'csp, js_ and direct .js api values are classified as spider sites',
      () {
        expect(
          const TvBoxSite(
            key: 'a',
            name: 'A',
            type: 3,
            api: 'csp_T4Guard',
          ).isSpiderSite,
          isTrue,
        );
        expect(
          const TvBoxSite(
            key: 'b',
            name: 'B',
            type: 4,
            api: 'js_rule',
          ).isSpiderSite,
          isTrue,
        );
        expect(
          const TvBoxSite(
            key: 'c',
            name: 'C',
            type: 4,
            api: 'https://cdn.example.test/drpy2.min.js',
          ).isSpiderSite,
          isTrue,
        );
        expect(
          const TvBoxSite(
            key: 'd',
            name: 'D',
            type: 1,
            api: 'https://api.example.test/list',
          ).isSpiderSite,
          isFalse,
        );
      },
    );

    test('registry keeps first duplicate key, isolates failures and honours disable', () async {
      final SiteRegistry registry = SiteRegistry(maxConcurrent: 1);
      registry.update(const <TvBoxSite>[
        TvBoxSite(key: 'a', name: 'First', type: 3, api: 'csp_DemoGuard'),
        TvBoxSite(key: 'a', name: 'Duplicate', type: 3, api: 'csp_OtherGuard'),
        TvBoxSite(key: 'b', name: 'B', type: 3, api: 'csp_DemoGuard'),
      ]);
      expect(registry.bindings.length, 2);
      expect(registry.of('a')?.site.name, 'First');
      expect(registry.of('a')?.state, SiteLifecycle.registered);

      await expectLater(
        registry.run<int>('b', (TvBoxSite site) async {
          throw StateError('site-b-boom');
        }),
        throwsA(isA<StateError>()),
      );
      expect(registry.of('b')?.state, SiteLifecycle.error);
      expect(registry.of('a')?.state, SiteLifecycle.registered);

      registry.setDisabled('a', true);
      await expectLater(
        registry.run<void>('a', (TvBoxSite site) async {}),
        throwsA(isA<StateError>()),
      );

      final List<int> started = <int>[];
      final Completer<void> gate = Completer<void>();
      final Future<int> first = registry.run<int>('b', (TvBoxSite site) async {
        started.add(1);
        await gate.future;
        return 1;
      });
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(started, <int>[1]);
      gate.complete();
      expect(await first, 1);
      expect(registry.of('b')?.state, SiteLifecycle.ready);

      registry.update(const <TvBoxSite>[
        TvBoxSite(key: 'b', name: 'B2', type: 3, api: 'csp_DemoGuard'),
      ]);
      expect(registry.of('a')?.state, SiteLifecycle.disabled);
      expect(registry.of('a')?.usable, isFalse);
      expect(registry.of('b')?.state, SiteLifecycle.ready);
    });
  });
}
