import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/pan_account_store.dart';
import 'package:m3_catvod/catvod/secure_store.dart';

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

PanAccountStore _store(
  _MemoryStore store,
  Map<String, String> legacy,
  DateTime Function() now,
) {
  return PanAccountStore(
    store: store,
    now: now,
    readLegacy: (String provider) async => legacy[provider] ?? '',
    writeLegacy: (String provider, String credential) async {
      legacy[provider] = credential;
    },
    clearLegacy: (String provider) async {
      legacy.remove(provider);
    },
  );
}

void main() {
  test('五家 Provider 契约之外的读写全部拒绝', () async {
    final _MemoryStore store = _MemoryStore();
    final Map<String, String> legacy = <String, String>{};
    final PanAccountStore accounts = _store(
      store,
      legacy,
      () => DateTime.utc(2026, 1, 1),
    );

    expect(() => accounts.upsert('ucTv', 'token=1'), throwsArgumentError);
    expect(await accounts.accounts('ucTv'), isEmpty);
    expect(await accounts.readActiveCredential('ucTv'), isNull);
    expect(await accounts.switchActive('ucTv', 'id'), isFalse);
    expect(await accounts.removeAccount('ucTv', 'id'), isFalse);
    expect(await accounts.clearProvider('ucTv'), 0);
    await accounts.signOutActive('ucTv');
    expect(legacy, isEmpty);
  });

  test('活动账号过期后不读出旧凭据，切回有效账号后恢复', () async {
    final _MemoryStore store = _MemoryStore();
    final Map<String, String> legacy = <String, String>{};
    DateTime now = DateTime.utc(2026, 1, 1, 8);
    final PanAccountStore accounts = _store(store, legacy, () => now);

    final PanAccountInfo expiring = await accounts.upsert(
      'quark',
      '__puus=expiring',
      expiresAt: now.add(const Duration(hours: 1)),
      setActive: false,
    );
    final PanAccountInfo valid = await accounts.upsert('quark', '__puus=valid');
    expect(await accounts.readActiveCredential('quark'), '__puus=valid');
    expect(legacy['quark'], '__puus=valid');

    expect(await accounts.switchActive('quark', expiring.accountId), isTrue);
    expect(await accounts.readActiveCredential('quark'), '__puus=expiring');
    expect(legacy['quark'], '__puus=expiring');

    now = now.add(const Duration(hours: 2));
    expect(await accounts.readActiveCredential('quark'), isNull);
    expect(legacy.containsKey('quark'), isFalse);
    final List<PanAccountInfo> afterExpiry = await accounts.accounts('quark');
    expect(
      afterExpiry
          .firstWhere(
            (PanAccountInfo info) => info.accountId == expiring.accountId,
          )
          .expired,
      isTrue,
    );

    expect(await accounts.switchActive('quark', valid.accountId), isTrue);
    expect(await accounts.readActiveCredential('quark'), '__puus=valid');
    expect(legacy['quark'], '__puus=valid');
  });

  test('无活动账号时优先选择未过期账号而不是最新过期账号', () async {
    final _MemoryStore store = _MemoryStore();
    final Map<String, String> legacy = <String, String>{};
    final DateTime now = DateTime.utc(2026, 1, 1, 8);
    final PanAccountStore accounts = _store(store, legacy, () => now);

    await accounts.upsert('uc', '__puus=valid', setActive: false);
    await accounts.upsert(
      'uc',
      '__puus=expired',
      expiresAt: now.subtract(const Duration(minutes: 1)),
      setActive: false,
    );

    expect(await accounts.readActiveCredential('uc'), '__puus=valid');
    final PanAccountInfo? active = await accounts.activeAccount('uc');
    expect(active, isNotNull);
    expect(active!.expired, isFalse);
  });

  test('写入已过期的活动账号不会污染旧单槽', () async {
    final _MemoryStore store = _MemoryStore();
    final Map<String, String> legacy = <String, String>{'baidu': 'BDUSS=old'};
    final DateTime now = DateTime.utc(2026, 1, 1, 8);
    final PanAccountStore accounts = _store(store, legacy, () => now);

    final PanAccountInfo expired = await accounts.upsert(
      'baidu',
      'BDUSS=new',
      expiresAt: now.subtract(const Duration(seconds: 1)),
    );
    expect(expired.expired, isTrue);
    expect(await accounts.readActiveCredential('baidu'), isNull);
    expect(legacy.containsKey('baidu'), isFalse);
  });
}
