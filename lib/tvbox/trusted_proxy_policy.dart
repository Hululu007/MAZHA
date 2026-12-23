import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

/// One explicitly trusted host → fake-IP mapping for a local Clash-style proxy.
///
/// Rules are intentionally narrow: a rule only applies to one exact hostname
/// and only to addresses inside the RFC 2544 fake-IP range. A whole
/// `198.18.0.0/15` rule (or any broader prefix) is rejected by [validate].
class TrustedProxyRule {
  const TrustedProxyRule({required this.host, required this.cidrs});

  final String host;
  final List<String> cidrs;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'host': host,
    if (cidrs.isNotEmpty) 'cidrs': cidrs,
  };

  factory TrustedProxyRule.fromJson(Map<String, dynamic> json) =>
      TrustedProxyRule(
        host: '${json['host'] ?? ''}'.trim().toLowerCase(),
        cidrs: <String>[
          for (final Object? value in (json['cidrs'] as List? ?? const <Object?>[]))
            '${value ?? ''}'.trim(),
        ],
      );

  bool matchesHost(String value) =>
      host.trim().isNotEmpty &&
      host.trim().toLowerCase() == value.trim().toLowerCase();

  /// Whether [address] is in one of this rule's validated fake-IP CIDRs.
  bool allows(InternetAddress address) {
    if (address.type != InternetAddressType.IPv4) return false;
    final List<int> raw = address.rawAddress;
    if (raw.length != 4) return false;
    for (final String cidr in cidrs) {
      final _Cidr? parsed = _Cidr.tryParse(cidr);
      if (parsed != null && parsed.contains(raw)) return true;
    }
    return false;
  }

  List<String> validate() {
    final List<String> errors = <String>[];
    if (host.isEmpty || host.contains('/') || host.contains(' ')) {
      errors.add('host 必须是精确域名');
    } else if (host == 'localhost' || host.endsWith('.localhost')) {
      errors.add('host 不能是 localhost');
    }
    if (cidrs.isEmpty) {
      errors.add('至少需要一个可信 fake-IP CIDR');
    }
    for (final String cidr in cidrs) {
      final _Cidr? parsed = _Cidr.tryParse(cidr);
      if (parsed == null) {
        errors.add('CIDR 格式无效: $cidr');
        continue;
      }
      if (!parsed.inFakeIpRange || parsed.prefixLength < 24) {
        errors.add('CIDR 必须位于 198.18.0.0/15 且前缀长度 ≥ 24: $cidr');
      }
    }
    return errors;
  }
}

/// Default-off, persisted and auditable fake-IP compatibility policy.
///
/// When disabled the normal strict [TvBoxNetworkGuard] behaviour is unchanged.
/// When enabled, only the explicitly listed hostname/CIDR pairs may resolve to
/// fake-IP addresses, and traffic for those hostnames is forced through the
/// configured proxy endpoint whose peer address is verified again after the
/// socket connects.
class TrustedProxyPolicy {
  const TrustedProxyPolicy({
    this.enabled = false,
    this.proxyHost = '127.0.0.1',
    this.proxyPort = 7890,
    this.rules = const <TrustedProxyRule>[],
  });

  static const TrustedProxyPolicy disabled = TrustedProxyPolicy();

  final bool enabled;
  final String proxyHost;
  final int proxyPort;
  final List<TrustedProxyRule> rules;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'version': 1,
    'enabled': enabled,
    'proxyHost': proxyHost,
    'proxyPort': proxyPort,
    'rules': rules.map((TrustedProxyRule r) => r.toJson()).toList(),
  };

  factory TrustedProxyPolicy.fromJson(Map<String, dynamic> json) =>
      TrustedProxyPolicy(
        enabled: json['enabled'] == true,
        proxyHost: '${json['proxyHost'] ?? '127.0.0.1'}'.trim(),
        proxyPort: int.tryParse('${json['proxyPort'] ?? 7890}') ?? 7890,
        rules: <TrustedProxyRule>[
          for (final Object? item in (json['rules'] as List? ?? const <Object?>[]))
            if (item is Map)
              TrustedProxyRule.fromJson(item.cast<String, dynamic>()),
        ],
      );

  factory TrustedProxyPolicy.fromJsonString(String raw) {
    final Object? decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException('可信代理配置必须是 JSON 对象');
    }
    return TrustedProxyPolicy.fromJson(decoded.cast<String, dynamic>());
  }

  List<String> validate() {
    final List<String> errors = <String>[];
    final InternetAddress? proxy = InternetAddress.tryParse(proxyHost);
    if (proxy == null) {
      errors.add('proxyHost 必须是 IP 字面量（禁止通过 DNS 指向任意主机）');
    } else if (!_isLoopbackOrPrivate(proxy)) {
      errors.add('proxyHost 只能是回环或私网地址');
    }
    if (proxyPort < 1 || proxyPort > 65535) {
      errors.add('proxyPort 必须在 1..65535');
    }
    if (enabled && rules.isEmpty) {
      errors.add('启用可信代理时至少需要一条 host/CIDR 规则');
    }
    if (rules.length > 32) {
      errors.add('规则数量不能超过 32 条');
    }
    final Set<String> seen = <String>{};
    for (final TrustedProxyRule rule in rules) {
      errors.addAll(rule.validate().map((String e) => '${rule.host}: $e'));
      if (!seen.add(rule.host)) {
        errors.add('重复的 host 规则: ${rule.host}');
      }
    }
    return errors;
  }

  bool get isValid => validate().isEmpty;

  /// Returns the matching rule when this policy is enabled and structurally valid.
  TrustedProxyRule? ruleForHost(String host) {
    if (!enabled || validate().isNotEmpty) return null;
    final String normalized = host.trim().toLowerCase();
    for (final TrustedProxyRule rule in rules) {
      if (rule.matchesHost(normalized)) return rule;
    }
    return null;
  }

  bool allowsHost(String host) => ruleForHost(host) != null;

  bool allowsResolvedAddress(String host, InternetAddress address) {
    final TrustedProxyRule? rule = ruleForHost(host);
    return rule != null && rule.allows(address);
  }

  /// Peer verification after `Socket.connect`: the connected address must equal
  /// the configured IP literal (not merely another loopback alias).
  bool matchesPeer(InternetAddress address) {
    final InternetAddress? configured = InternetAddress.tryParse(proxyHost);
    if (configured == null) return false;
    final List<int> a = configured.rawAddress;
    final List<int> b = address.rawAddress;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  bool matchesProxyEndpoint(String? host, int? port) {
    if (host == null || port == null || port != proxyPort) return false;
    final InternetAddress? configured = InternetAddress.tryParse(proxyHost);
    final InternetAddress? actual = InternetAddress.tryParse(host);
    if (configured == null || actual == null) return false;
    final List<int> a = configured.rawAddress;
    final List<int> b = actual.rawAddress;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _isLoopbackOrPrivate(InternetAddress address) {
    if (address.type == InternetAddressType.IPv6) {
      return address.isLoopback || address.isLinkLocal;
    }
    final List<int> b = address.rawAddress;
    if (b.length != 4) return false;
    final int a0 = b[0], a1 = b[1];
    return a0 == 127 ||
        a0 == 10 ||
        (a0 == 172 && a1 >= 16 && a1 <= 31) ||
        (a0 == 192 && a1 == 168);
  }
}

/// Runtime holder so the UI can enable/disable the policy and the very next
/// request observes the change without restarting the process.
class TrustedProxyRuntime {
  static TrustedProxyPolicy active = TrustedProxyPolicy.disabled;

  static void reset() => active = TrustedProxyPolicy.disabled;
}

/// SharedPreferences persistence for the trusted proxy policy.
class TrustedProxyPolicyStore {
  static const String prefsKey = 'tvbox_trusted_proxy_policy_v1';

  Future<TrustedProxyPolicy> load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(prefsKey);
      if (raw == null || raw.trim().isEmpty) {
        TrustedProxyRuntime.active = TrustedProxyPolicy.disabled;
        return TrustedProxyRuntime.active;
      }
      final TrustedProxyPolicy policy = TrustedProxyPolicy.fromJsonString(raw);
      if (!policy.isValid) {
        TrustedProxyRuntime.active = TrustedProxyPolicy.disabled;
        return TrustedProxyRuntime.active;
      }
      TrustedProxyRuntime.active = policy;
      return policy;
    } on Object {
      TrustedProxyRuntime.active = TrustedProxyPolicy.disabled;
      return TrustedProxyRuntime.active;
    }
  }

  Future<void> save(TrustedProxyPolicy policy) async {
    final List<String> errors = policy.validate();
    if (errors.isNotEmpty) {
      throw FormatException('可信代理配置无效: ${errors.join('; ')}');
    }
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey, jsonEncode(policy.toJson()));
    TrustedProxyRuntime.active = policy;
  }

  Future<void> disable() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(prefsKey);
    TrustedProxyRuntime.active = TrustedProxyPolicy.disabled;
  }
}

class _Cidr {
  const _Cidr(this.network, this.prefixLength);

  final int network;
  final int prefixLength;

  bool get inFakeIpRange {
    // 198.18.0.0/15 = 0xC6120000 .. 0xC613FFFF.
    const int base = 198 << 24 | 18 << 16;
    const int mask = 0xFFFE0000;
    return (network & mask) == base;
  }

  bool contains(List<int> raw) {
    final int value =
        (raw[0] & 0xFF) << 24 |
        (raw[1] & 0xFF) << 16 |
        (raw[2] & 0xFF) << 8 |
        (raw[3] & 0xFF);
    final int mask = prefixLength == 0
        ? 0
        : (0xFFFFFFFF << (32 - prefixLength)) & 0xFFFFFFFF;
    return (value & mask) == network;
  }

  static _Cidr? tryParse(String value) {
    final List<String> parts = value.split('/');
    if (parts.length != 2) return null;
    final InternetAddress? ip = InternetAddress.tryParse(parts[0]);
    if (ip == null || ip.type != InternetAddressType.IPv4) return null;
    final int? prefix = int.tryParse(parts[1]);
    if (prefix == null || prefix < 0 || prefix > 32) return null;
    final List<int> raw = ip.rawAddress;
    if (raw.length != 4) return null;
    final int addr =
        (raw[0] & 0xFF) << 24 |
        (raw[1] & 0xFF) << 16 |
        (raw[2] & 0xFF) << 8 |
        (raw[3] & 0xFF);
    final int mask = prefix == 0
        ? 0
        : (0xFFFFFFFF << (32 - prefix)) & 0xFFFFFFFF;
    return _Cidr(addr & mask, prefix);
  }
}
