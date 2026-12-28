import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/pan_account_store.dart';
import 'package:m3_catvod/catvod/secure_store.dart';
import 'package:m3_catvod/data/pan_credential_save.dart';
import 'package:m3_catvod/data/pan_qr_provider.dart';

class _MemoryStore implements SecureKeyValueStore {
  final Map<String, String> values = <String, String>{};

  @override
  bool get isHardwareBacked => false;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

class _ThrowWriteStore extends _MemoryStore {
  @override
  Future<void> write(String key, String value) async {
    throw StateError('write boom with secret');
  }
}

class _HideCredentialStore extends _MemoryStore {
  @override
  Future<String?> read(String key) async {
    if (key.startsWith('pan.account.v1.quark.')) {
      return null;
    }
    return super.read(key);
  }
}

PanAccountStore _accounts(SecureKeyValueStore store) {
  return PanAccountStore(
    store: store,
    now: () => DateTime.fromMillisecondsSinceEpoch(1000),
    readLegacy: (String provider) async => '',
    writeLegacy: (String provider, String credential) async {},
    clearLegacy: (String provider) async {},
  );
}

void main() {
  group('P13-R3 扫码凭据落库/读回', () {
    test('写入后真实读回一致才视为保存成功', () async {
      final _MemoryStore store = _MemoryStore();
      final PanAccountStore accounts = _accounts(store);

      await persistPanCredential(
        accounts,
        providerId: 'quark',
        credential: 'BDUSS=bduss-ok; STOKEN=stoken-ok',
        validationLabel: '夸克',
      );

      expect(
        await accounts.readActiveCredential('quark'),
        'BDUSS=bduss-ok; STOKEN=stoken-ok',
      );
    });

    test('明确校验失败时不写存储并返回 validate_rejected 阶段', () async {
      final _MemoryStore store = _MemoryStore();
      final PanAccountStore accounts = _accounts(store);

      await expectLater(
        persistPanCredential(
          accounts,
          providerId: 'baidu',
          credential: 'BDUSS=rejected',
          validated: false,
          validationLabel: '百度',
        ),
        throwsA(
          isA<PanQrCredentialSaveException>()
              .having(
                (PanQrCredentialSaveException e) => e.stage,
                'stage',
                'validate_rejected',
              )
              .having(
                (PanQrCredentialSaveException e) => e.userMessage,
                'userMessage',
                contains('登录态校验未通过'),
              ),
        ),
      );
      expect(store.values, isEmpty);
    });

    test('无法确认校验结果时不把未知当成功', () async {
      final _MemoryStore store = _MemoryStore();

      await expectLater(
        persistPanCredential(
          _accounts(store),
          providerId: 'baidu',
          credential: 'BDUSS=unknown',
          validated: null,
          validationLabel: '百度',
        ),
        throwsA(
          isA<PanQrCredentialSaveException>()
              .having(
                (PanQrCredentialSaveException e) => e.stage,
                'stage',
                'validate_unknown',
              )
              .having(
                (PanQrCredentialSaveException e) => e.userMessage,
                'userMessage',
                contains('无法确认'),
              ),
        ),
      );
      expect(store.values, isEmpty);
    });

    test('安全存储写入异常映射为 persist 阶段且不泄漏异常原文', () async {
      final PanAccountStore accounts = _accounts(_ThrowWriteStore());

      await expectLater(
        persistPanCredential(
          accounts,
          providerId: 'quark',
          credential: 'BDUSS=write-secret',
        ),
        throwsA(
          isA<PanQrCredentialSaveException>()
              .having(
                (PanQrCredentialSaveException e) => e.stage,
                'stage',
                'persist',
              )
              .having(
                (PanQrCredentialSaveException e) => e.detail,
                'detail',
                isNot(contains('secret')),
              ),
        ),
      );
    });

    test('保存后读回缺失映射为 readback 阶段', () async {
      final PanAccountStore accounts = _accounts(_HideCredentialStore());

      await expectLater(
        persistPanCredential(
          accounts,
          providerId: 'quark',
          credential: 'BDUSS=readback-secret',
        ),
        throwsA(
          isA<PanQrCredentialSaveException>()
              .having(
                (PanQrCredentialSaveException e) => e.stage,
                'stage',
                'readback',
              )
              .having(
                (PanQrCredentialSaveException e) => e.detail,
                'detail',
                'missing after write',
              ),
        ),
      );
    });

    test('脱敏摘要只显示键名，不显示任何凭据值', () {
      final String summary = panQrCredentialKeySummary(
        'BDUSS=bduss-secret-value; STOKEN=stoken-secret-value; other=other-secret',
      );
      expect(summary, contains('BDUSS'));
      expect(summary, contains('STOKEN'));
      expect(summary, isNot(contains('bduss-secret-value')));
      expect(summary, isNot(contains('stoken-secret-value')));
      expect(summary, isNot(contains('other-secret')));
    });
  });
}
