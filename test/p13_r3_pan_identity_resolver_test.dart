import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/catvod/guard_pan_registry.dart';
import 'package:m3_catvod/catvod/pan_identity_resolver.dart';

void main() {
  const GuardPanLineMatch ucParser = GuardPanLineMatch(
    isGuard: true,
    providerId: 'uc',
    matchedLine: '优汐智',
  );
  const GuardPanLineMatch quarkParser = GuardPanLineMatch(
    isGuard: true,
    providerId: 'quark',
    matchedLine: '夸父原',
  );

  test('只有解析器证据时能确认 provider', () {
    final PanIdentityResult result = PanIdentityResolver.resolve(
      id: 'json-payload',
      lineName: '优汐智1',
      parser: ucParser,
    );
    expect(result.status, PanIdentityStatus.resolved);
    expect(result.providerId, 'uc');
    expect(result.evidence, 'parser');
    expect(result.parserLine, '优汐智');
  });

  test('分享 URL 与解析器一致时合并证据并使用分享 URL', () {
    final PanIdentityResult result = PanIdentityResolver.resolve(
      id: 'https://drive.uc.cn/s/abc',
      parser: ucParser,
    );
    expect(result.status, PanIdentityStatus.resolved);
    expect(result.providerId, 'uc');
    expect(result.evidence, 'share_url');
    expect(result.sources['uc'], containsAll(<String>['share_url', 'parser']));
  });

  test('分享 URL 与解析器冲突时不挑一个', () {
    final PanIdentityResult result = PanIdentityResolver.resolve(
      id: 'https://pan.quark.cn/s/abc',
      parser: ucParser,
    );
    expect(result.status, PanIdentityStatus.conflict);
    expect(result.providerId, isEmpty);
    expect(result.candidates, containsAll(<String>['quark', 'uc']));
  });

  test('协议与上游元数据冲突时返回 CONFLICT', () {
    final PanIdentityResult result = PanIdentityResolver.resolve(
      id: 'quark://file/abc',
      upstreamProvider: 'baidu',
    );
    expect(result.status, PanIdentityStatus.conflict);
    expect(result.candidates, containsAll(<String>['quark', 'baidu']));
  });

  test('只有上游元数据时使用 upstream 证据', () {
    final PanIdentityResult result = PanIdentityResolver.resolve(
      id: 'opaque',
      upstreamProvider: 'aliyun',
    );
    expect(result.status, PanIdentityStatus.resolved);
    expect(result.providerId, 'aliyun');
    expect(result.evidence, 'upstream');
  });

  test('只有别名证据时仍可识别单一品牌', () {
    final PanIdentityResult result = PanIdentityResolver.resolve(
      id: 'opaque',
      lineName: '夸克网盘线路',
    );
    expect(result.status, PanIdentityStatus.resolved);
    expect(result.providerId, 'quark');
    expect(result.evidence, 'alias');
  });

  test('没有证据返回 UNKNOWN', () {
    final PanIdentityResult result = PanIdentityResolver.resolve(
      id: 'opaque',
      lineName: '普通线路',
    );
    expect(result.status, PanIdentityStatus.unknown);
    expect(result.providerId, isEmpty);
  });

  test('已知但注入能力之外的 provider 返回 UNSUPPORTED', () {
    final PanIdentityResult result = PanIdentityResolver.resolve(
      id: 'opaque',
      upstreamProvider: 'pan115',
      supportedProviders: const <String>{'quark', 'uc', 'baidu'},
    );
    expect(result.status, PanIdentityStatus.unsupported);
    expect(result.providerId, 'pan115');
  });

  test('家族 scheme 不映射成具体网盘', () {
    final PanIdentityResult result = PanIdentityResolver.resolve(
      id: 'dudu://share/abc',
      lineName: '嘟嘟无限',
    );
    expect(result.status, PanIdentityStatus.unknown);
    expect(result.familyScheme, 'dudu');
    expect(result.candidates, isEmpty);
  });

  test('Quark 与本地解析器同源时不是冲突', () {
    final PanIdentityResult result = PanIdentityResolver.resolve(
      id: 'quark://file/abc',
      parser: quarkParser,
    );
    expect(result.status, PanIdentityStatus.resolved);
    expect(result.providerId, 'quark');
    expect(result.evidence, 'scheme');
  });

  test('完整 Provider Identity 覆盖来源、分享协议、认证与会话字段', () {
    final PanIdentityResult result = PanIdentityResolver.resolve(
      id: 'https://drive.uc.cn/s/abc',
      lineName: '优汐智1',
      parser: ucParser,
      sourceId: 'UC',
      sourceName: '优汐搜搜',
      sourceLineName: '优汐智1',
      accountId: 'acc-1',
      sourceMetadata: <String, Object?>{'siteType': 1},
    );
    expect(result.status, PanIdentityStatus.resolved);
    final PanProviderIdentity identity = result.identity!;
    expect(identity.providerId, 'uc');
    expect(identity.providerName, 'UC网盘');
    expect(identity.displayName, 'UC网盘');
    expect(identity.sourceId, 'UC');
    expect(identity.sourceName, '优汐搜搜');
    expect(identity.sourceLineName, '优汐智1');
    expect(identity.shareUrl, 'https://drive.uc.cn/s/abc');
    expect(identity.shareProtocol, 'https');
    expect(identity.resolverType, 'guard_registry');
    expect(identity.credentialProviderId, 'uc');
    expect(identity.authMethod, 'official_qr');
    expect(identity.sessionType, 'cookie');
    expect(identity.accountId, 'acc-1');
    expect(identity.sourceMetadata['siteType'], 1);
    expect(identity.sourceMetadata['parserLine'], '优汐智');
    expect(identity.sourceMetadata['evidenceSources'], contains('parser'));
    expect(identity.toSafeJson().keys, contains('providerId'));
    expect(identity.toSafeJson().keys, contains('sourceMetadata'));
  });

  test('Provider authMethod / sessionType 来自供应商契约', () {
    final Map<String, ({String auth, String session})> expected =
        <String, ({String auth, String session})>{
          'quark': (auth: 'official_qr', session: 'cookie'),
          'baidu': (auth: 'official_qr', session: 'cookie'),
          'uc': (auth: 'official_qr', session: 'cookie'),
          'aliyun': (auth: 'official_qr', session: 'oauth_token'),
          'pan115': (auth: 'official_qr', session: 'cookie'),
          'tianyi': (auth: 'official_qr', session: 'token'),
        };
    for (final MapEntry<String, ({String auth, String session})> entry
        in expected.entries) {
      final PanIdentityResult result = PanIdentityResolver.resolve(
        id: 'opaque',
        upstreamProvider: entry.key,
        supportedProviders: <String>{entry.key},
      );
      expect(result.status, PanIdentityStatus.resolved, reason: entry.key);
      expect(result.identity!.authMethod, entry.value.auth);
      expect(result.identity!.sessionType, entry.value.session);
    }
  });

  test('未知与冲突不伪造 identity', () {
    final PanIdentityResult unknown = PanIdentityResolver.resolve(
      id: 'opaque',
      sourceName: '优汐搜搜',
      lineName: '普通线路',
    );
    expect(unknown.status, PanIdentityStatus.unknown);
    expect(unknown.identity, isNull);

    final PanIdentityResult conflict = PanIdentityResolver.resolve(
      id: 'https://pan.quark.cn/s/abc',
      parser: ucParser,
    );
    expect(conflict.status, PanIdentityStatus.conflict);
    expect(conflict.identity, isNull);
  });

  test('站源名称不参与身份判定，显式分享协议仍保留', () {
    final PanIdentityResult opaque = PanIdentityResolver.resolve(
      id: 'opaque',
      sourceId: 'UC',
      sourceName: '优汐搜搜',
      lineName: '优汐智1',
    );
    expect(opaque.status, PanIdentityStatus.unknown);
    expect(opaque.identity, isNull);

    final PanIdentityResult scheme = PanIdentityResolver.resolve(
      id: 'quark://file/abc',
      lineName: '夸父原2',
    );
    expect(scheme.status, PanIdentityStatus.resolved);
    expect(scheme.identity!.shareUrl, isEmpty);
    expect(scheme.identity!.shareProtocol, 'quark');
  });

  test('quark_tv 凭据槽位归一到 quark，且支持显式覆盖', () {
    final PanIdentityResult tv = PanIdentityResolver.resolve(
      id: 'quarkown://file/abc',
      upstreamProvider: 'quark_tv',
      supportedProviders: const <String>{'quark_tv'},
    );
    expect(tv.status, PanIdentityStatus.resolved);
    expect(tv.identity!.credentialProviderId, 'quark');
    expect(tv.identity!.sessionType, 'cookie');

    final PanIdentityResult overridden = PanIdentityResolver.resolve(
      id: 'opaque',
      upstreamProvider: 'uc',
      authMethod: 'guard_tv_oauth',
      sessionType: 'oauth_token',
      credentialProviderId: 'ucTv',
    );
    expect(overridden.status, PanIdentityStatus.resolved);
    expect(overridden.identity!.authMethod, 'guard_tv_oauth');
    expect(overridden.identity!.sessionType, 'oauth_token');
    expect(overridden.identity!.credentialProviderId, 'ucTv');
  });
}
