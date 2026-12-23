import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:m3_catvod/config/subscription_envelope.dart';
import 'package:m3_catvod/config/tvbox_config.dart';
import 'tvbox_config_repository.dart';
import 'tvbox_network_guard.dart';
import 'trusted_proxy_policy.dart';

enum ConfigSourceRole { primary, backup, mirror }

extension ConfigSourceRoleLabel on ConfigSourceRole {
  String get label => switch (this) {
    ConfigSourceRole.primary => '主源',
    ConfigSourceRole.backup => '备用源',
    ConfigSourceRole.mirror => '镜像',
  };
}

class ConfigSourceEntry {
  const ConfigSourceEntry({
    required this.id,
    required this.name,
    required this.url,
    required this.role,
    this.enabled = true,
    this.priority = 100,
    this.expectedSha256,
    this.timeoutMs = 20000,
  });

  final String id;
  final String name;
  final String url;
  final ConfigSourceRole role;
  final bool enabled;
  final int priority;
  final String? expectedSha256;
  final int timeoutMs;

  ConfigSourceEntry copyWith({
    String? name,
    String? url,
    ConfigSourceRole? role,
    bool? enabled,
    int? priority,
    String? expectedSha256,
    int? timeoutMs,
  }) => ConfigSourceEntry(
    id: id,
    name: name ?? this.name,
    url: url ?? this.url,
    role: role ?? this.role,
    enabled: enabled ?? this.enabled,
    priority: priority ?? this.priority,
    expectedSha256: expectedSha256 ?? this.expectedSha256,
    timeoutMs: timeoutMs ?? this.timeoutMs,
  );

  String validate() {
    if (id.trim().isEmpty) return 'id 为空';
    if (name.trim().isEmpty) return 'name 为空';
    final Uri? parsed = Uri.tryParse(url.trim());
    if (parsed == null ||
        !(parsed.scheme == 'http' || parsed.scheme == 'https') ||
        parsed.host.isEmpty ||
        parsed.userInfo.isNotEmpty) {
      return 'url 仅支持不含账号信息的 http/https';
    }
    final String? sha = expectedSha256?.trim().toLowerCase();
    if (sha != null && sha.isNotEmpty) {
      if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(sha)) {
        return 'expectedSha256 必须为 64 位十六进制';
      }
    }
    if (timeoutMs < 1000 || timeoutMs > 120000) return 'timeoutMs 超范围';
    return '';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'name': name,
    'url': url,
    'role': role.name,
    'enabled': enabled,
    'priority': priority,
    if (expectedSha256 != null && expectedSha256!.trim().isNotEmpty)
      'expectedSha256': expectedSha256,
    'timeoutMs': timeoutMs,
  };

  factory ConfigSourceEntry.fromJson(Map<String, dynamic> json) {
    final String roleName = '${json['role'] ?? 'primary'}';
    final ConfigSourceRole role = ConfigSourceRole.values.firstWhere(
      (ConfigSourceRole r) => r.name == roleName,
      orElse: () => ConfigSourceRole.primary,
    );
    return ConfigSourceEntry(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      url: '${json['url'] ?? ''}',
      role: role,
      enabled: json['enabled'] is bool ? json['enabled'] as bool : true,
      priority: (json['priority'] as num?)?.toInt() ?? 100,
      expectedSha256: json['expectedSha256']?.toString(),
      timeoutMs: (json['timeoutMs'] as num?)?.toInt() ?? 20000,
    );
  }
}

class ConfigSourceStatus {
  const ConfigSourceStatus({
    required this.url,
    required this.lastAttemptAt,
    this.role = ConfigSourceRole.primary,
    this.lastSuccessAt,
    this.lastVersion,
    this.lastDependencyCount,
    this.lastHttpStatus,
    this.lastDurationMs,
    this.lastErrorStage = '',
    this.lastError = '',
    this.stale = false,
  });

  final String url;
  final ConfigSourceRole role;
  final DateTime lastAttemptAt;
  final DateTime? lastSuccessAt;
  final String? lastVersion;
  final int? lastDependencyCount;
  final int? lastHttpStatus;
  final int? lastDurationMs;
  final String lastErrorStage;
  final String lastError;
  final bool stale;

  bool get ok => lastError.isEmpty;

  ConfigSourceStatus copyWith({
    ConfigSourceRole? role,
    DateTime? lastAttemptAt,
    DateTime? lastSuccessAt,
    String? lastVersion,
    int? lastDependencyCount,
    int? lastHttpStatus,
    int? lastDurationMs,
    String? lastErrorStage,
    String? lastError,
    bool? stale,
  }) => ConfigSourceStatus(
    url: url,
    role: role ?? this.role,
    lastAttemptAt: lastAttemptAt ?? this.lastAttemptAt,
    lastSuccessAt: lastSuccessAt ?? this.lastSuccessAt,
    lastVersion: lastVersion ?? this.lastVersion,
    lastDependencyCount: lastDependencyCount ?? this.lastDependencyCount,
    lastHttpStatus: lastHttpStatus ?? this.lastHttpStatus,
    lastDurationMs: lastDurationMs ?? this.lastDurationMs,
    lastErrorStage: lastErrorStage ?? this.lastErrorStage,
    lastError: lastError ?? this.lastError,
    stale: stale ?? this.stale,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'url': url,
    'role': role.name,
    'lastAttemptAt': lastAttemptAt.toUtc().toIso8601String(),
    if (lastSuccessAt != null)
      'lastSuccessAt': lastSuccessAt!.toUtc().toIso8601String(),
    if (lastVersion != null) 'lastVersion': lastVersion,
    if (lastDependencyCount != null)
      'lastDependencyCount': lastDependencyCount,
    if (lastHttpStatus != null) 'lastHttpStatus': lastHttpStatus,
    if (lastDurationMs != null) 'lastDurationMs': lastDurationMs,
    if (lastErrorStage.isNotEmpty) 'lastErrorStage': lastErrorStage,
    if (lastError.isNotEmpty) 'lastError': lastError,
    'stale': stale,
  };

  factory ConfigSourceStatus.fromJson(Map<String, dynamic> json) {
    final String roleName = '${json['role'] ?? 'primary'}';
    return ConfigSourceStatus(
      url: '${json['url'] ?? ''}',
      role: ConfigSourceRole.values.firstWhere(
        (ConfigSourceRole r) => r.name == roleName,
        orElse: () => ConfigSourceRole.primary,
      ),
      lastAttemptAt:
          DateTime.tryParse('${json['lastAttemptAt'] ?? ''}') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      lastSuccessAt: DateTime.tryParse('${json['lastSuccessAt'] ?? ''}'),
      lastVersion: json['lastVersion']?.toString(),
      lastDependencyCount: (json['lastDependencyCount'] as num?)?.toInt(),
      lastHttpStatus: (json['lastHttpStatus'] as num?)?.toInt(),
      lastDurationMs: (json['lastDurationMs'] as num?)?.toInt(),
      lastErrorStage: '${json['lastErrorStage'] ?? ''}',
      lastError: '${json['lastError'] ?? ''}',
      stale: json['stale'] == true,
    );
  }
}

class ConfigConnectionDiagnostic {
  const ConfigConnectionDiagnostic({
    required this.url,
    required this.checkedAt,
    required this.durationMs,
    this.ok = false,
    this.role = ConfigSourceRole.primary,
    this.dnsAddresses = const <String>[],
    this.ipv4 = const <String>[],
    this.ipv6 = const <String>[],
    this.httpStatus,
    this.redirects = const <Map<String, String>>[],
    this.contentType = '',
    this.contentEncoding = '',
    this.bodyBytes,
    this.jsonValid = false,
    this.configVersion,
    this.proxyStatus = 'direct',
    this.tlsSubject = '',
    this.tlsIssuer = '',
    this.tlsNotBefore = '',
    this.tlsNotAfter = '',
    this.errorStage = '',
    this.errorClass = '',
    this.errorMessage = '',
  });

  final String url;
  final ConfigSourceRole role;
  final DateTime checkedAt;
  final int durationMs;
  final bool ok;
  final List<String> dnsAddresses;
  final List<String> ipv4;
  final List<String> ipv6;
  final int? httpStatus;
  final List<Map<String, String>> redirects;
  final String contentType;
  final String contentEncoding;
  final int? bodyBytes;
  final bool jsonValid;
  final String? configVersion;
  final String proxyStatus;
  final String tlsSubject;
  final String tlsIssuer;
  final String tlsNotBefore;
  final String tlsNotAfter;
  final String errorStage;
  final String errorClass;
  final String errorMessage;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'url': url,
    'role': role.name,
    'checkedAt': checkedAt.toUtc().toIso8601String(),
    'durationMs': durationMs,
    'ok': ok,
    'dnsAddresses': dnsAddresses,
    'ipv4': ipv4,
    'ipv6': ipv6,
    if (httpStatus != null) 'httpStatus': httpStatus,
    'redirects': redirects,
    'contentType': contentType,
    'contentEncoding': contentEncoding,
    if (bodyBytes != null) 'bodyBytes': bodyBytes,
    'jsonValid': jsonValid,
    if (configVersion != null) 'configVersion': configVersion,
    'proxyStatus': proxyStatus,
    'tlsSubject': tlsSubject,
    'tlsIssuer': tlsIssuer,
    'tlsNotBefore': tlsNotBefore,
    'tlsNotAfter': tlsNotAfter,
    'errorStage': errorStage,
    'errorClass': errorClass,
    'errorMessage': errorMessage,
  };
}

class ConfigRefreshOutcome {
  const ConfigRefreshOutcome({
    required this.snapshot,
    required this.entry,
    required this.fromCache,
    required this.stale,
    required this.triedUrls,
    this.error = '',
  });

  final ConfigSnapshot snapshot;
  final ConfigSourceEntry entry;
  final bool fromCache;
  final bool stale;
  final List<String> triedUrls;
  final String error;
}

class ConfigSourceStore {
  const ConfigSourceStore();

  static const String sourcesKey = 'p10f_config_sources_v1';
  static const String statusKey = 'p10f_config_source_status_v1';

  Future<List<ConfigSourceEntry>> readSources() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final List<ConfigSourceEntry> out = <ConfigSourceEntry>[];
      for (final String raw in prefs.getStringList(sourcesKey) ?? <String>[]) {
        try {
          final Object? decoded = jsonDecode(raw);
          if (decoded is Map) {
            final ConfigSourceEntry entry = ConfigSourceEntry.fromJson(
              decoded.cast<String, dynamic>(),
            );
            if (entry.validate().isEmpty) out.add(entry);
          }
        } on Object {
          continue;
        }
      }
      return out;
    } on Object {
      return const <ConfigSourceEntry>[];
    }
  }

  Future<void> writeSources(List<ConfigSourceEntry> entries) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      sourcesKey,
      entries.map((ConfigSourceEntry e) => jsonEncode(e.toJson())).toList(),
    );
  }

  Future<Map<String, ConfigSourceStatus>> readStatuses() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final Object? decoded = jsonDecode(prefs.getString(statusKey) ?? '{}');
      final Map<String, ConfigSourceStatus> out = <String, ConfigSourceStatus>{};
      if (decoded is Map && decoded is! List) {
        for (final MapEntry<Object?, Object?> entry in decoded.entries) {
          final Object? value = entry.value;
          if (value is Map) {
            final ConfigSourceStatus status = ConfigSourceStatus.fromJson(
              value.cast<String, dynamic>(),
            );
            if (status.url.isNotEmpty) out[status.url] = status;
          }
        }
      }
      return out;
    } on Object {
      return <String, ConfigSourceStatus>{};
    }
  }

  Future<void> writeStatuses(Map<String, ConfigSourceStatus> statuses) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      statusKey,
      jsonEncode(
        statuses.map(
          (String key, ConfigSourceStatus value) =>
              MapEntry<String, dynamic>(key, value.toJson()),
        ),
      ),
    );
  }

  Future<void> clear() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(sourcesKey);
    await prefs.remove(statusKey);
  }
}

String redactUrl(String raw) {
  final Uri? uri = Uri.tryParse(raw);
  if (uri == null) return raw;
  final StringBuffer out = StringBuffer()
    ..write(uri.scheme)
    ..write('://')
    ..write(uri.host);
  if (uri.hasPort) out..write(':')..write(uri.port);
  out.write(uri.path.isEmpty ? '/' : uri.path);
  if (uri.query.isNotEmpty) {
    out.write('?');
    final List<String> parts = <String>[];
    for (final String pair in uri.query.split('&')) {
      final int eq = pair.indexOf('=');
      final String key = eq < 0 ? pair : pair.substring(0, eq);
      parts.add(eq < 0 ? key : '$key=***');
    }
    out.write(parts.join('&'));
  }
  return out.toString();
}

class ConfigSourceManager {
  ConfigSourceManager({
    required this.repository,
    this.store = const ConfigSourceStore(),
    this.guard = const TvBoxNetworkGuard(),
  });

  final TvBoxConfigRepository repository;
  final ConfigSourceStore store;
  final TvBoxNetworkGuard guard;

  Future<List<ConfigSourceEntry>> loadSources({String? activeUrl}) async {
    final List<ConfigSourceEntry> entries = await store.readSources();
    final String active = (activeUrl ?? '').trim();
    if (entries.isEmpty) {
      if (active.isEmpty) return entries;
      final ConfigSourceEntry primary = ConfigSourceEntry(
        id: 'primary_${_shortHash(active)}',
        name: '当前主配置源',
        url: active,
        role: ConfigSourceRole.primary,
        priority: 0,
      );
      await store.writeSources(<ConfigSourceEntry>[primary]);
      return <ConfigSourceEntry>[primary];
    }
    if (active.isNotEmpty &&
        !entries.any((ConfigSourceEntry e) => e.url == active)) {
      final List<ConfigSourceEntry> next = <ConfigSourceEntry>[
        ConfigSourceEntry(
          id: 'primary_${_shortHash(active)}',
          name: '当前主配置源',
          url: active,
          role: ConfigSourceRole.primary,
          priority: 0,
        ),
        for (final ConfigSourceEntry e in entries)
          if (e.role == ConfigSourceRole.primary)
            e.copyWith(role: ConfigSourceRole.backup)
          else
            e,
      ];
      await _writeValidated(next);
      return next;
    }
    return entries;
  }

  Future<void> saveSources(List<ConfigSourceEntry> entries) =>
      _writeValidated(entries);

  Future<void> _writeValidated(List<ConfigSourceEntry> entries) async {
    final Set<String> ids = <String>{};
    final Set<String> urls = <String>{};
    for (final ConfigSourceEntry entry in entries) {
      final String error = entry.validate();
      if (error.isNotEmpty) throw ConfigLoadException('invalidSource', error);
      if (!ids.add(entry.id) || !urls.add(entry.url)) {
        throw const ConfigLoadException('invalidSource', '配置源 id/url 必须唯一');
      }
    }
    if (entries.where((ConfigSourceEntry e) => e.enabled).isEmpty) {
      throw const ConfigLoadException('invalidSource', '至少需要一个启用的配置源');
    }
    await store.writeSources(entries);
  }

  Future<Map<String, ConfigSourceStatus>> readStatuses() =>
      store.readStatuses();

  Future<ConfigSourceStatus?> statusFor(String url) async =>
      (await store.readStatuses())[url];

  /// Full connection diagnostic. Uses the same guard/proxy policy as actual
  /// traffic; does not mutate the cached config snapshot.
  Future<ConfigConnectionDiagnostic> testSource(
    ConfigSourceEntry entry,
  ) async {
    final Stopwatch watch = Stopwatch()..start();
    final DateTime checkedAt = DateTime.now().toUtc();
    final String url = entry.url.trim();
    final Uri? uri = Uri.tryParse(url);
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
      return ConfigConnectionDiagnostic(
        url: redactUrl(url),
        role: entry.role,
        checkedAt: checkedAt,
        durationMs: 0,
        errorStage: 'url',
        errorClass: 'invalid_url',
        errorMessage: '仅支持 http/https 配置地址',
      );
    }
    final String safeUrl = redactUrl(url);
    final String host = uri.host;
    String stage = 'dns';
    final List<String> dnsAddresses = <String>[];
    final List<String> ipv4 = <String>[];
    final List<String> ipv6 = <String>[];
    final List<Map<String, String>> redirects = <Map<String, String>>[];
    String proxyStatus = 'direct';
    String contentType = '';
    String contentEncoding = '';
    String tlsSubject = '';
    String tlsIssuer = '';
    String tlsNotBefore = '';
    String tlsNotAfter = '';
    int? bodyBytes;
    int? httpStatus;
    bool jsonValid = false;
    String? configVersion;
    String errorStage = '';
    String errorClass = '';
    String errorMessage = '';
    try {
      final List<InternetAddress> addresses = await guard
          .lookup(host)
          .timeout(const Duration(seconds: 5));
      for (final InternetAddress a in addresses) {
        final String text = a.address;
        if (!dnsAddresses.contains(text)) dnsAddresses.add(text);
        if (a.type == InternetAddressType.IPv4) {
          if (!ipv4.contains(text)) ipv4.add(text);
        } else if (a.type == InternetAddressType.IPv6) {
          if (!ipv6.contains(text)) ipv6.add(text);
        }
      }
      if (addresses.isEmpty) {
        throw const SocketException('DNS 无结果');
      }
      stage = 'security';
      await guard.check(uri);
      final TrustedProxyPolicy? policy = guard.proxyPolicyFor(uri);
      if (policy != null) {
        proxyStatus = 'trusted-proxy ${policy.proxyHost}:${policy.proxyPort}';
      }
      if (uri.scheme == 'https' && policy == null) {
        stage = 'tls';
        try {
          final SecureSocket tls = await SecureSocket.connect(
            uri.host,
            uri.hasPort ? uri.port : 443,
            timeout: const Duration(seconds: 8),
          );
          final X509Certificate? cert = tls.peerCertificate;
          if (cert != null) {
            tlsSubject = cert.subject;
            tlsIssuer = cert.issuer;
            tlsNotBefore = cert.startValidity.toUtc().toIso8601String();
            tlsNotAfter = cert.endValidity.toUtc().toIso8601String();
          }
          tls.destroy();
        } on Object catch (error) {
          // The HTTPS request below is authoritative; a standalone probe may
          // fail on servers that restrict idle TLS connections.
          errorMessage = 'TLS probe: $error';
        }
      }
      stage = 'http';
      Uri current = uri;
      const int maxBytes = 2 * 1024 * 1024;
      for (int hop = 0; hop <= 5; hop++) {
        await guard.check(current);
        final HttpClient client = HttpClient()
          ..connectionTimeout = Duration(milliseconds: entry.timeoutMs);
        try {
          client.findProxy = (Uri target) {
            final TrustedProxyPolicy? p = guard.proxyPolicyFor(target);
            if (p == null) return 'DIRECT';
            final String h = p.proxyHost.contains(':')
                ? '[${p.proxyHost}]'
                : p.proxyHost;
            return 'PROXY $h:${p.proxyPort}';
          };
          client.connectionFactory =
              (Uri target, String? proxyHost, int? proxyPort) async {
                if (proxyHost == null || proxyPort == null) {
                  final ConnectionTask<Socket> task = await Socket.startConnect(
                    target.host,
                    target.port,
                  );
                  return ConnectionTask.fromSocket<Socket>(
                    task.socket,
                    task.cancel,
                  );
                }
                final TrustedProxyPolicy? p = guard.proxyPolicyFor(target);
                if (p == null ||
                    !p.matchesProxyEndpoint(proxyHost, proxyPort)) {
                  throw const SocketException('可信代理端点不匹配');
                }
                final ConnectionTask<Socket> task = await Socket.startConnect(
                  proxyHost,
                  proxyPort,
                );
                final Future<Socket> checked = () async {
                  final Socket socket = await task.socket;
                  if (!p.matchesPeer(socket.remoteAddress)) {
                    socket.destroy();
                    throw const SocketException('可信代理 peer 地址校验失败');
                  }
                  return socket;
                }();
                return ConnectionTask.fromSocket<Socket>(checked, task.cancel);
              };
          final HttpClientRequest request = await client
              .openUrl('GET', current)
              .timeout(Duration(milliseconds: entry.timeoutMs));
          request.followRedirects = false;
          request.headers.set('User-Agent', 'okhttp/3.15');
          request.headers.set('Accept', '*/*');
          final HttpClientResponse response = await request
              .close()
              .timeout(Duration(milliseconds: entry.timeoutMs));
          httpStatus = response.statusCode;
          final String? location = response.headers.value('location');
          redirects.add(<String, String>{
            'url': safeUrl,
            'status': '${response.statusCode}',
            if (location != null && location.isNotEmpty) 'location': location,
          });
          if (response.isRedirect &&
              location != null &&
              location.isNotEmpty &&
              hop < 5) {
            current = current.resolve(location);
            await response.drain<void>();
            continue;
          }
          contentType = response.headers.value('content-type') ?? '';
          contentEncoding = response.headers.value('content-encoding') ?? '';
          final BytesBuilder body = BytesBuilder(copy: false);
          int total = 0;
          await for (final List<int> chunk in response.timeout(
            Duration(milliseconds: entry.timeoutMs),
          )) {
            total += chunk.length;
            if (total > maxBytes) break;
            body.add(chunk);
          }
          final List<int> bytes = body.takeBytes();
          bodyBytes = bytes.length;
          if (response.statusCode < 200 || response.statusCode >= 300) {
            throw HttpException('配置源 HTTP ${response.statusCode}');
          }
          String text = '';
          try {
            text = decodeSubscriptionBytes(bytes);
          } on SubscriptionEnvelopeException catch (error) {
            throw FormatException('配置解码失败: $error');
          }
          final int start = text.indexOf('{');
          final int end = text.lastIndexOf('}');
          if (start < 0 || end <= start) {
            throw const FormatException('配置正文没有 JSON 对象');
          }
          final Object? decoded = jsonDecode(text.substring(start, end + 1));
          if (decoded is! Map) throw const FormatException('JSON 顶层不是对象');
          final TvBoxConfig config = TvBoxConfig.fromJson(
            decoded.cast<String, dynamic>(),
          );
          jsonValid = config.isValid;
          if (!jsonValid) throw const FormatException('配置缺少 sites/parses/lives');
          final TvBoxConfig normalized = TvBoxConfigRepository.normalizeConfig(
            config,
            current.toString(),
          );
          configVersion = sha256
              .convert(utf8.encode(jsonEncode(normalized.toJson())))
              .toString();
          break;
        } finally {
          client.close(force: true);
        }
      }
      stage = 'done';
    } on TimeoutException catch (error) {
      errorStage = stage;
      errorClass = 'timeout';
      errorMessage = error.toString();
    } on FormatException catch (error) {
      errorStage = stage;
      errorClass = stage == 'security' ? 'blocked_address' : 'format';
      errorMessage = error.message.toString();
    } on HandshakeException catch (error) {
      errorStage = 'tls';
      errorClass = 'tls';
      errorMessage = error.message;
    } on TlsException catch (error) {
      errorStage = 'tls';
      errorClass = 'tls';
      errorMessage = error.message;
    } on HttpException catch (error) {
      errorStage = stage;
      errorClass = 'http';
      errorMessage = error.message;
    } on SocketException catch (error) {
      errorStage = stage;
      errorClass = 'connect';
      errorMessage = error.message;
    } on Object catch (error) {
      errorStage = stage;
      errorClass = stage == 'security' ? 'blocked_address' : 'unknown';
      errorMessage = error.toString();
    } finally {
      watch.stop();
    }
    final bool ok = errorStage.isEmpty && httpStatus != null && jsonValid;
    if (ok) errorMessage = '';
    return ConfigConnectionDiagnostic(
      url: safeUrl,
      role: entry.role,
      checkedAt: checkedAt,
      durationMs: watch.elapsedMilliseconds,
      ok: ok,
      dnsAddresses: dnsAddresses,
      ipv4: ipv4,
      ipv6: ipv6,
      httpStatus: httpStatus,
      redirects: redirects,
      contentType: contentType,
      contentEncoding: contentEncoding,
      bodyBytes: bodyBytes,
      jsonValid: jsonValid,
      configVersion: configVersion,
      proxyStatus: proxyStatus,
      tlsSubject: tlsSubject,
      tlsIssuer: tlsIssuer,
      tlsNotBefore: tlsNotBefore,
      tlsNotAfter: tlsNotAfter,
      errorStage: errorStage,
      errorClass: errorClass,
      errorMessage: errorMessage,
    );
  }

  /// Try enabled sources in primary → backup → mirror order. A stale snapshot
  /// is kept as fallback but the next source is still tried so a working backup
  /// can replace an unreachable primary.
  Future<ConfigRefreshOutcome> refresh({
    bool force = false,
    bool verifyDependencies = true,
    String? activeUrl,
  }) async {
    final List<ConfigSourceEntry> entries = await loadSources(
      activeUrl: activeUrl,
    );
    final List<ConfigSourceEntry> ordered =
        entries.where((ConfigSourceEntry e) => e.enabled).toList()
          ..sort((ConfigSourceEntry a, ConfigSourceEntry b) {
            final int role = a.role.index.compareTo(b.role.index);
            if (role != 0) return role;
            final int priority = a.priority.compareTo(b.priority);
            if (priority != 0) return priority;
            return a.url.compareTo(b.url);
          });
    if (ordered.isEmpty) {
      throw const ConfigLoadException('noSources', '没有启用的配置源');
    }
    final Map<String, ConfigSourceStatus> statuses =
        Map<String, ConfigSourceStatus>.from(await store.readStatuses());
    final List<String> tried = <String>[];
    ConfigRefreshOutcome? staleOutcome;
    String lastError = '';
    String lastStage = '';
    Stopwatch? watch;

    for (final ConfigSourceEntry entry in ordered) {
      tried.add(entry.url);
      watch = Stopwatch()..start();
      final DateTime attemptAt = DateTime.now().toUtc();
      try {
        final ConfigLoadResult result = await repository.load(
          entry.url,
          force: force,
          expectedSha256: entry.expectedSha256,
          verifyDependencies: verifyDependencies,
        );
        watch.stop();
        final ConfigSnapshot snapshot = result.snapshot;
        if (!result.stale) {
          statuses[entry.url] = ConfigSourceStatus(
            url: entry.url,
            role: entry.role,
            lastAttemptAt: attemptAt,
            lastSuccessAt: DateTime.now().toUtc(),
            lastVersion: snapshot.version,
            lastDependencyCount: snapshot.dependencies.length,
            lastDurationMs: watch.elapsedMilliseconds,
          );
          await store.writeStatuses(statuses);
          return ConfigRefreshOutcome(
            snapshot: snapshot,
            entry: entry,
            fromCache: result.fromCache,
            stale: false,
            triedUrls: tried,
          );
        }
        lastError = result.error;
        lastStage = _classifyLoadError(result.error);
        statuses[entry.url] = ConfigSourceStatus(
          url: entry.url,
          role: entry.role,
          lastAttemptAt: attemptAt,
          lastSuccessAt: snapshot.fetchedAt,
          lastVersion: snapshot.version,
          lastDependencyCount: snapshot.dependencies.length,
          lastDurationMs: watch.elapsedMilliseconds,
          lastErrorStage: lastStage,
          lastError: lastError,
          stale: true,
        );
        staleOutcome ??= ConfigRefreshOutcome(
          snapshot: snapshot,
          entry: entry,
          fromCache: true,
          stale: true,
          triedUrls: List<String>.of(tried),
          error: lastError,
        );
      } on ConfigLoadException catch (error) {
        watch.stop();
        lastError = '${error.kind}: ${error.message}';
        lastStage = error.kind;
        statuses[entry.url] = ConfigSourceStatus(
          url: entry.url,
          role: entry.role,
          lastAttemptAt: attemptAt,
          lastDurationMs: watch.elapsedMilliseconds,
          lastErrorStage: lastStage,
          lastError: lastError,
          stale: true,
        );
      } on Object catch (error) {
        watch.stop();
        lastError = error.toString();
        lastStage = 'unknown';
        statuses[entry.url] = ConfigSourceStatus(
          url: entry.url,
          role: entry.role,
          lastAttemptAt: attemptAt,
          lastDurationMs: watch.elapsedMilliseconds,
          lastErrorStage: lastStage,
          lastError: lastError,
          stale: true,
        );
      }
    }
    await store.writeStatuses(statuses);
    if (staleOutcome != null) return staleOutcome;
    throw ConfigLoadException(
      'allSourcesFailed',
      lastError.isEmpty ? '所有配置源均失败' : lastError,
    );
  }

  Future<ConfigSnapshot?> rollback(String url, {ConfigSourceRole? role}) async {
    final ConfigSnapshot? snapshot = await repository.rollback(url.trim());
    if (snapshot == null) return null;
    final Map<String, ConfigSourceStatus> statuses =
        Map<String, ConfigSourceStatus>.from(await store.readStatuses());
    statuses[snapshot.url] = (statuses[snapshot.url] ??
            ConfigSourceStatus(
              url: snapshot.url,
              role: role ?? ConfigSourceRole.primary,
              lastAttemptAt: DateTime.now().toUtc(),
            ))
        .copyWith(
          lastSuccessAt: snapshot.fetchedAt,
          lastVersion: snapshot.version,
          lastDependencyCount: snapshot.dependencies.length,
          lastErrorStage: '',
          lastError: '',
          stale: false,
        );
    await store.writeStatuses(statuses);
    return snapshot;
  }

  static String _classifyLoadError(String error) {
    for (final String kind in const <String>[
      'checksum',
      'dependency',
      'http',
      'decode',
      'json',
      'format',
      'empty',
      'invalidUrl',
    ]) {
      if (error.contains(kind)) return kind;
    }
    return error.isEmpty ? '' : 'fetch';
  }
}

class ConfigSourceAutoRefresher {
  ConfigSourceAutoRefresher(
    this.manager, {
    this.interval = const Duration(seconds: 60),
    this.onlineProbe,
    this.onRefreshed,
  });

  final ConfigSourceManager manager;
  final Duration interval;
  final Future<bool> Function(String host)? onlineProbe;
  final Future<void> Function()? onRefreshed;

  Timer? _timer;
  bool _running = false;
  bool _lastOnline = false;
  DateTime? _lastCheck;
  String? _lastOutcome;

  String? get lastOutcome => _lastOutcome;

  void start({String? activeUrl}) {
    _timer?.cancel();
    Timer.periodic(interval, (_) {
      unawaited(tick(activeUrl: activeUrl));
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> tick({String? activeUrl}) async {
    if (_running) return;
    _running = true;
    try {
      final List<ConfigSourceEntry> sources = await manager.loadSources(
        activeUrl: activeUrl,
      );
      if (sources.isEmpty) return;
      final Uri? uri = Uri.tryParse(sources.first.url);
      if (uri == null || uri.host.isEmpty) return;
      bool online;
      try {
        if (onlineProbe != null) {
          online = await onlineProbe!(uri.host);
        } else {
          final List<InternetAddress> addresses = await manager.guard
              .lookup(uri.host)
              .timeout(const Duration(seconds: 4));
          online = addresses.isNotEmpty;
        }
      } on Object {
        online = false;
      }
      if (!online) {
        _lastOnline = false;
        _lastOutcome = 'offline';
        return;
      }
      final bool recovered = !_lastOnline;
      _lastOnline = true;
      final Map<String, ConfigSourceStatus> statuses =
          await manager.readStatuses();
      final bool hasFailure = statuses.values.any(
        (ConfigSourceStatus s) => s.lastError.isNotEmpty || s.stale,
      );
      final DateTime now = DateTime.now().toUtc();
      final bool due =
          _lastCheck == null ||
          now.difference(_lastCheck!) >= interval ||
          recovered ||
          hasFailure;
      if (!due) return;
      _lastCheck = now;
      try {
        final ConfigRefreshOutcome outcome = await manager.refresh(
          force: true,
          verifyDependencies: true,
          activeUrl: activeUrl,
        );
        if (!outcome.stale) {
          try {
            await onRefreshed?.call();
          } on Object {
            // Applying the refreshed config is best-effort; the cached
            // snapshot remains available for the next parse.
          }
        }
        _lastOutcome = outcome.stale ? 'stale' : 'ok';
      } on Object catch (error) {
        _lastOutcome = 'failed: $error';
      }
    } finally {
      _running = false;
    }
  }
}

String _shortHash(String input) =>
    sha256.convert(utf8.encode(input)).toString().substring(0, 12);
