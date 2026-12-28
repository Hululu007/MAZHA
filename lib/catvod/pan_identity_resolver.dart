import 'cloud_provider.dart';
import 'guard_pan_registry.dart';
import 'pan_provider.dart';

/// 一条线路/请求的网盘身份结论。
///
/// 与 [PanDetection] 的单证据结果不同，这里汇总所有可用证据；只要出现
/// 两个不同的明确 provider，就不允许上层挑一个继续注入凭据。
enum PanIdentityStatus { resolved, conflict, unknown, unsupported }

/// 可注入 Guard 的 provider 默认集合；调用方可以传入更窄的集合。
const Set<String> kPanIdentitySupportedProviders = <String>{
  'quark',
  'uc',
  'baidu',
  'aliyun',
  'pan115',
};

/// P13-R3：统一的 Provider Identity 数据模型。
///
/// 识别阶段的身份不等于登录态：这里只描述「这是哪家网盘 / 来源是哪条线路 /
/// 走什么认证与会话」，不保存 Cookie、Token、BDUSS、STOKEN 等凭据。
/// [accountId] 在进入账号选择前为空，由上层选定账号后填入。
class PanProviderIdentity {
  const PanProviderIdentity({
    required this.providerId,
    required this.providerName,
    required this.displayName,
    required this.sourceId,
    required this.sourceName,
    required this.sourceLineName,
    required this.shareUrl,
    required this.shareProtocol,
    required this.resolverType,
    required this.credentialProviderId,
    required this.authMethod,
    required this.sessionType,
    required this.accountId,
    required this.sourceMetadata,
  });

  /// 稳定机器 ID（quark / uc / baidu / aliyun / pan115 ...）。
  final String providerId;

  /// 规范供应商名称（用于文档、日志与后续持久化）。
  final String providerName;

  /// 界面展示名（与 providerName 同源于供应商契约，不取站源名）。
  final String displayName;

  /// 站源 ID（例如 `UC` / 玩偶站源 key）。
  final String sourceId;

  /// 站源名称（仅作为来源描述，绝不作为 Provider 身份）。
  final String sourceName;

  /// 站源原始线路名（含槽位后缀，原样保留）。
  final String sourceLineName;

  /// 真实分享 URL（只有 http/https 分享链接才会填入）。
  final String shareUrl;

  /// 目标协议：真实分享链接为 http/https，私有协议为 quark/uc 等。
  final String shareProtocol;

  /// 实际解析入口：guard_registry / request / share_url / scheme / upstream / alias / none。
  final String resolverType;

  /// 需要读取凭据的 Provider 槽位（quark_tv → quark 等）。
  final String credentialProviderId;

  /// 认证方式：official_qr / web_session / plugin_login / unknown 等。
  final String authMethod;

  /// 会话形态：cookie / oauth_token / token / plugin_session / unknown。
  final String sessionType;

  /// 选定后的账号 ID；识别阶段为空。
  final String accountId;

  /// 来源相关安全元数据（站点类型、请求 host/path、解析器线路等），不含凭据。
  final Map<String, Object?> sourceMetadata;

  /// 只输出非敏感标识，便于诊断日志与报告。
  Map<String, Object?> toSafeJson() => <String, Object?>{
    'providerId': providerId,
    'providerName': providerName,
    'displayName': displayName,
    'sourceId': sourceId,
    'sourceName': sourceName,
    'sourceLineName': sourceLineName,
    'shareUrl': shareUrl,
    'shareProtocol': shareProtocol,
    'resolverType': resolverType,
    'credentialProviderId': credentialProviderId,
    'authMethod': authMethod,
    'sessionType': sessionType,
    'accountId': accountId,
    'sourceMetadata': sourceMetadata,
  };

  String get summary =>
      'provider=$providerId name=$providerName source=$sourceId '
      'line=$sourceLineName share=${shareProtocol.isEmpty ? '-' : shareProtocol} '
      'resolver=$resolverType credential=$credentialProviderId '
      'auth=$authMethod session=$sessionType'
      '${accountId.isEmpty ? '' : ' account=$accountId'}';

  @override
  String toString() => 'PanProviderIdentity($summary)';
}

/// 汇总后的网盘身份。
class PanIdentityResult {
  const PanIdentityResult({
    required this.status,
    this.providerId = '',
    this.evidence = 'none',
    this.candidates = const <String>{},
    this.sources = const <String, Set<String>>{},
    this.familyScheme = '',
    this.parserLine = '',
    this.identity,
  });

  final PanIdentityStatus status;

  /// 仅 [PanIdentityStatus.resolved]/[unsupported] 时有值。
  final String providerId;

  /// 最强证据来源（share_url / scheme / upstream / parser / alias / request）。
  final String evidence;

  final Set<String> candidates;
  final Map<String, Set<String>> sources;
  final String familyScheme;
  final String parserLine;

  /// resolved/unsupported 时的统一身份；conflict/unknown 时为 null。
  final PanProviderIdentity? identity;

  bool get resolved => status == PanIdentityStatus.resolved;
  bool get conflict => status == PanIdentityStatus.conflict;
  bool get unsupported => status == PanIdentityStatus.unsupported;

  String get summary {
    final String who = providerId.isEmpty ? 'unknown' : providerId;
    final String list = candidates.isEmpty
        ? '-'
        : (candidates.toList()..sort()).join('+');
    return 'status=${status.name} provider=$who evidence=$evidence '
        'candidates=$list${familyScheme.isEmpty ? '' : ' family=$familyScheme'}'
        '${parserLine.isEmpty ? '' : ' parser=$parserLine'}';
  }

  @override
  String toString() => 'PanIdentityResult($summary)';
}

/// P13-R3：证据驱动的网盘身份解析。
///
/// 证据优先级（越靠前越强）：
///  1. 实际请求（request，取到手时最真实）
///  2. 分享 URL host
///  3. 线路 scheme
///  4. 上游 Provider 元数据
///  5. 实际解析器类型（Guard 线路注册表）
///  6. 别名/站源线路名
///
/// 注意这里不是“按优先级取一个然后忽略其余”：只要任何两个来源给出不同的
/// 明确 provider，就返回 CONFLICT，上层不得挑一个注入登录态。
class PanIdentityResolver {
  const PanIdentityResolver._();

  static const Map<String, int> _rank = <String, int>{
    'request': 0,
    'share_url': 1,
    'scheme': 2,
    'upstream': 3,
    'parser': 4,
    'alias': 5,
  };

  static const Set<String> _knownIds = <String>{
    'quark',
    'quark_tv',
    'baidu',
    'uc',
    'aliyun',
    'pan115',
    'tianyi',
    'pan123',
    'wex',
  };

  static PanIdentityResult resolve({
    required String id,
    String lineName = '',
    String shareUrl = '',
    Uri? request,
    String upstreamProvider = '',
    GuardPanLineMatch? parser,
    Set<String> supportedProviders = kPanIdentitySupportedProviders,
    String sourceId = '',
    String sourceName = '',
    String sourceLineName = '',
    String accountId = '',
    Map<String, Object?> sourceMetadata = const <String, Object?>{},
    String? authMethod,
    String? sessionType,
    String? credentialProviderId,
  }) {
    final Map<String, Set<String>> facts = <String, Set<String>>{};
    void add(String provider, String source) {
      final String p = provider.trim().toLowerCase();
      if (p.isEmpty) return;
      facts.putIfAbsent(p, () => <String>{}).add(source);
    }

    String familyScheme = '';
    Uri? requestUri;

    // 1) 实际请求 host/path。
    if (request != null) {
      requestUri = request;
      final PanDetection hit = identifyPanRequest(request);
      if (hit.known) add(hit.providerId, 'request');
      if (hit.familyScheme.isNotEmpty) familyScheme = hit.familyScheme;
    }

    // 2) id 自带的 scheme 或分享 URL。
    final PanDetection idHit = detectPanProvider(id: id);
    if (idHit.familyScheme.isNotEmpty) familyScheme = idHit.familyScheme;
    if (idHit.known && idHit.evidence != PanEvidence.none) {
      final String source = switch (idHit.evidence) {
        PanEvidence.scheme => 'scheme',
        PanEvidence.shareUrl => 'share_url',
        PanEvidence.label => 'alias',
        PanEvidence.request => 'request',
        PanEvidence.none => 'none',
      };
      if (source != 'none') add(idHit.providerId, source);
    }

    // 3) 显式分享地址（单独识别，保留 id 与 shareUrl 的证据冲突）。
    if (shareUrl.trim().isNotEmpty) {
      final PanDetection shareHit = detectPanProvider(
        id: '',
        shareUrl: shareUrl,
      );
      if (shareHit.familyScheme.isNotEmpty) {
        familyScheme = shareHit.familyScheme;
      }
      if (shareHit.known && shareHit.evidence != PanEvidence.none) {
        final String source = switch (shareHit.evidence) {
          PanEvidence.scheme => 'scheme',
          PanEvidence.shareUrl => 'share_url',
          PanEvidence.label => 'alias',
          PanEvidence.request => 'request',
          PanEvidence.none => 'none',
        };
        if (source != 'none') add(shareHit.providerId, source);
      }
    }

    // 4) 上游 Provider 元数据（宿主/订阅给出的 provider id）。
    final String upper = upstreamProvider.trim().toLowerCase();
    if (_knownIds.contains(upper)) add(upper, 'upstream');

    // 5) 真实解析器注册表（Guard）。
    final String parserLine = parser?.matchedLine ?? '';
    if (parser != null && parser.isGuard) {
      if (parser.conflict) {
        for (final String provider in parser.conflictProviders) {
          add(provider, 'parser');
        }
      } else if (parser.resolved) {
        add(parser.providerId, 'parser');
      }
    }

    // 6) 别名/线路名里的品牌词（最弱证据）。
    for (final PanProvider provider in panProvidersFromLabel(lineName)) {
      add(panProviderId(provider), 'alias');
    }

    final List<String> candidates = facts.keys.toList()..sort();
    if (candidates.length > 1) {
      return PanIdentityResult(
        status: PanIdentityStatus.conflict,
        evidence: _strongestEvidence(facts),
        candidates: candidates.toSet(),
        sources: _unmodifiableSources(facts),
        familyScheme: familyScheme,
        parserLine: parserLine,
      );
    }
    if (candidates.isEmpty) {
      return PanIdentityResult(
        status: PanIdentityStatus.unknown,
        candidates: const <String>{},
        sources: const <String, Set<String>>{},
        familyScheme: familyScheme,
        parserLine: parserLine,
      );
    }

    final String provider = candidates.single;
    final String evidence = _strongestEvidence(facts);
    final bool supported =
        _knownIds.contains(provider) && supportedProviders.contains(provider);

    String pickedShareUrl = '';
    String shareProtocol = '';
    for (final String candidate in <String>[shareUrl.trim(), id.trim()]) {
      if (candidate.isEmpty) continue;
      final Uri? uri = Uri.tryParse(candidate);
      if (uri == null || uri.scheme.isEmpty) continue;
      final String scheme = uri.scheme.toLowerCase();
      if (scheme == 'http' || scheme == 'https') {
        pickedShareUrl = candidate;
        shareProtocol = scheme;
        break;
      }
      if (shareProtocol.isEmpty) shareProtocol = scheme;
    }

    final String resolverType = _resolverType(
      parser: parser,
      request: requestUri,
      idHit: idHit,
      evidence: evidence,
      hasUpstream: upper.isNotEmpty,
    );
    final CloudProviderSpec? spec = cloudProviderById(provider);
    final Map<String, Object?> metadata = <String, Object?>{
      ...sourceMetadata,
      if (familyScheme.isNotEmpty) 'familyScheme': familyScheme,
      if (parserLine.isNotEmpty) 'parserLine': parserLine,
      if (requestUri != null) 'requestHost': requestUri.host.toLowerCase(),
      if (requestUri != null && requestUri.path.isNotEmpty)
        'requestPath': requestUri.path,
      if (idHit.scheme.isNotEmpty) 'targetScheme': idHit.scheme,
      if (idHit.shareHost.isNotEmpty) 'shareHost': idHit.shareHost,
      'evidenceSources': facts[provider]?.toList() ?? const <String>[],
    };

    final PanProviderIdentity identity = PanProviderIdentity(
      providerId: provider,
      providerName: _providerNameOf(provider),
      displayName: _providerNameOf(provider),
      sourceId: sourceId,
      sourceName: sourceName,
      sourceLineName: sourceLineName.isEmpty ? lineName : sourceLineName,
      shareUrl: pickedShareUrl,
      shareProtocol: shareProtocol,
      resolverType: resolverType,
      credentialProviderId: (credentialProviderId ?? '').trim().isNotEmpty
          ? credentialProviderId!.trim()
          : (provider == 'quark_tv' ? 'quark' : provider),
      authMethod: (authMethod ?? '').trim().isNotEmpty
          ? authMethod!.trim()
          : _authMethodOf(provider, spec),
      sessionType: (sessionType ?? '').trim().isNotEmpty
          ? sessionType!.trim()
          : _sessionTypeOf(provider),
      accountId: accountId.trim(),
      sourceMetadata: Map<String, Object?>.unmodifiable(metadata),
    );

    return PanIdentityResult(
      status: supported
          ? PanIdentityStatus.resolved
          : PanIdentityStatus.unsupported,
      providerId: provider,
      evidence: evidence,
      candidates: candidates.toSet(),
      sources: _unmodifiableSources(facts),
      familyScheme: familyScheme,
      parserLine: parserLine,
      identity: identity,
    );
  }

  static String _resolverType({
    required GuardPanLineMatch? parser,
    required Uri? request,
    required PanDetection idHit,
    required String evidence,
    required bool hasUpstream,
  }) {
    if (parser != null && parser.isGuard) return 'guard_registry';
    if (request != null && identifyPanRequest(request).known) return 'request';
    switch (evidence) {
      case 'share_url':
        return 'share_url';
      case 'scheme':
        return 'scheme';
      case 'upstream':
        return 'upstream';
      case 'alias':
        return 'alias';
      case 'request':
        return 'request';
    }
    if (idHit.known) return 'scheme';
    if (hasUpstream) return 'upstream';
    return 'none';
  }

  static String _providerNameOf(String providerId) => switch (providerId) {
    'quark' || 'quark_tv' => '夸克网盘',
    'baidu' => '百度网盘',
    'uc' => 'UC网盘',
    'aliyun' => '阿里云盘',
    'pan115' => '115',
    'tianyi' => '天翼云盘',
    'pan123' => '123云盘',
    'wex' => '玩偶配置中心',
    _ => '未知网盘',
  };

  static String _authMethodOf(String providerId, CloudProviderSpec? spec) {
    if (providerId == 'quark_tv') return 'official_qr';
    if (spec == null) return 'unknown';
    return switch (spec.login) {
      CloudLoginMechanism.qr => 'official_qr',
      CloudLoginMechanism.pluginConfigCenter => 'plugin_login',
      CloudLoginMechanism.webSession => 'web_session',
      CloudLoginMechanism.unknown => 'unknown',
    };
  }

  static String _sessionTypeOf(String providerId) => switch (providerId) {
    'quark' || 'quark_tv' || 'baidu' || 'uc' || 'pan115' => 'cookie',
    'aliyun' => 'oauth_token',
    'tianyi' || 'pan123' => 'token',
    'wex' => 'plugin_session',
    _ => 'unknown',
  };

  static Map<String, Set<String>> _unmodifiableSources(
    Map<String, Set<String>> facts,
  ) => Map<String, Set<String>>.unmodifiable(
    facts.map(
      (String key, Set<String> value) =>
          MapEntry<String, Set<String>>(key, Set<String>.unmodifiable(value)),
    ),
  );

  static String _strongestEvidence(Map<String, Set<String>> facts) {
    int best = 1 << 30;
    String name = 'none';
    for (final Set<String> sources in facts.values) {
      for (final String source in sources) {
        final int rank = _rank[source] ?? 100;
        if (rank < best) {
          best = rank;
          name = source;
        }
      }
    }
    return name;
  }
}
