import 'dart:convert';

/// Guard 原生解析器注册表里的一条线路归属。
///
/// 证据来自 Guard 自己的 Cloud_* 初始化代码写入的线路表，而不是中文家族名
/// 或站点名。无法唯一命中时返回 UNKNOWN / CONFLICT，调用方不得猜测 provider。
class GuardPanLineMatch {
  const GuardPanLineMatch({
    required this.isGuard,
    this.providerId = '',
    this.matchedLine = '',
    this.conflictProviders = const <String>[],
  });

  final bool isGuard;
  final String providerId;
  final String matchedLine;
  final List<String> conflictProviders;

  bool get resolved => providerId.isNotEmpty;
  bool get conflict => conflictProviders.length > 1;
  String get status =>
      conflict ? 'CONFLICT' : (resolved ? 'RESOLVED' : 'UNKNOWN');

  String get summary {
    final String providers = conflictProviders.isEmpty
        ? '-'
        : conflictProviders.join('+');
    return 'guard=$isGuard status=$status provider=${resolved ? providerId : 'unknown'} '
        'line=${matchedLine.isEmpty ? '-' : matchedLine} conflicts=$providers';
  }
}

/// 解析并匹配 Guard 的网盘线路注册表。
class GuardPanRegistry {
  const GuardPanRegistry._();

  static const Set<String> supportedProviders = <String>{
    'quark',
    'uc',
    'aliyun',
    'baidu',
  };

  /// [raw] 是原生 `guardPanLineMap` 返回的 JSON；格式不可读时返回 guard=false。
  static GuardPanLineMatch resolve(String raw, String flag) {
    if (raw.trim().isEmpty) {
      return const GuardPanLineMatch(isGuard: false);
    }
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on Object {
      return const GuardPanLineMatch(isGuard: false);
    }
    if (decoded is! Map) {
      return const GuardPanLineMatch(isGuard: false);
    }
    if (decoded['guard'] != true) {
      return const GuardPanLineMatch(isGuard: false);
    }

    final Object? rawLines = decoded['lines'];
    if (rawLines is! Map) {
      return const GuardPanLineMatch(isGuard: true);
    }

    final Map<String, String> matches = <String, String>{};
    for (final MapEntry<Object?, Object?> entry in rawLines.entries) {
      final String provider = (entry.key?.toString() ?? '')
          .trim()
          .toLowerCase();
      if (!supportedProviders.contains(provider)) continue;
      final Object? value = entry.value;
      if (value is! List) continue;
      for (final Object? item in value) {
        if (item is! String) continue;
        final String line = item.trim();
        if (line.isEmpty) continue;
        if (_lineMatches(flag, line)) {
          matches.putIfAbsent(provider, () => line);
        }
      }
    }

    final List<String> providers = matches.keys.toList()..sort();
    if (providers.length == 1) {
      final String provider = providers.single;
      return GuardPanLineMatch(
        isGuard: true,
        providerId: provider,
        matchedLine: matches[provider] ?? '',
      );
    }
    return GuardPanLineMatch(isGuard: true, conflictProviders: providers);
  }

  /// Guard 选中集通常把槽位序号追加在线路名后，如「夸父原1」对应「夸父原」。
  /// 只接受「线路名 + 空白/连接符 + 数字」这种后缀，避免前缀误命中。
  static bool _lineMatches(String flag, String line) {
    final String f = flag.trim().toLowerCase();
    final String l = line.trim().toLowerCase();
    if (f.isEmpty || l.isEmpty) return false;
    if (f == l) return true;
    final RegExp slot = RegExp(r'^[\s·•._#\-]*[0-9０-９]+$');
    if (f.startsWith(l) && slot.hasMatch(f.substring(l.length))) return true;
    if (l.startsWith(f) && slot.hasMatch(l.substring(f.length))) return true;
    return false;
  }
}
