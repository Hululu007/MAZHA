import 'dart:async';
import 'dart:io' show Platform;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:m3_catvod/common/idna.dart';

/// 单个订阅源的连通性检测结果。
///
/// 口径：真实 HTTP GET 的连通性（不是「解析成功」也不是站源健康）。
/// 只要拿到 2xx/3xx 响应就算连通（很多订阅地址靠 302 跳转到 CDN），
/// 超时 / 4xx / 5xx / DNS 失败 / 连接失败都算不连通。
class ConnectivityProbeResult {
  const ConnectivityProbeResult({
    required this.ok,
    required this.at,
    this.statusCode,
    this.error,
  });

  final bool ok;
  final DateTime at;
  final int? statusCode;
  final String? error;
}

/// 探测函数。返回 `null` 表示**本次不检测**（例如测试环境、或地址并不是
/// HTTP 订阅地址、或外部探测服务不可用）——该地址保持「未检测」，而不是
/// 被误算成失败。这样「未检测」与「不连通」永远是两种状态。
typedef ConnectivityProbe =
    Future<ConnectivityProbeResult?> Function(String url);

/// 同一地址的结果在多少分钟内视为新鲜，避免每次进「我的」都重测。
const int kConnectivityFreshMinutes = 10;

/// 这个订阅地址是否可以/应该参与连通性探测（只探测 HTTP(S)）。
bool isProbeableSubscriptionUrl(String url) {
  final String normalized = normalizeSubscriptionUrl(url);
  if (normalized.isEmpty) return false;
  final Uri? uri = Uri.tryParse(normalized);
  if (uri == null) return false;
  return (uri.scheme == 'http' || uri.scheme == 'https') &&
      uri.host.isNotEmpty;
}

/// 默认探测实现：Dio 发一次 GET，短超时，2xx/3xx 视为连通。
///
/// 在 `flutter test` 里不发真实网络请求（返回 null → 未检测），widget 测试
/// 通过 override [connectivityProbeProvider] 注入确定性结果。
Future<ConnectivityProbeResult?> defaultConnectivityProbe(String url) async {
  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    return null;
  }
  if (!isProbeableSubscriptionUrl(url)) {
    return null;
  }
  final String normalized = normalizeSubscriptionUrl(url);
  final DateTime startedAt = DateTime.now();
  final Dio dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 6),
      sendTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 6),
      followRedirects: true,
      maxRedirects: 4,
      validateStatus: (int? _) => true,
      responseType: ResponseType.plain,
      headers: const <String, Object?>{
        'User-Agent': 'MAZHA/1.0',
        'Accept': '*/*',
      },
    ),
  );
  try {
    final Response<String> response = await dio.get<String>(normalized);
    final int? status = response.statusCode;
    final bool ok = status != null && status >= 200 && status < 400;
    return ConnectivityProbeResult(
      ok: ok,
      at: startedAt,
      statusCode: status,
      error: ok ? null : 'HTTP ${status ?? '—'}',
    );
  } on DioException catch (e) {
    return ConnectivityProbeResult(
      ok: false,
      at: startedAt,
      error: e.message ?? e.type.name,
    );
  } catch (e) {
    return ConnectivityProbeResult(ok: false, at: startedAt, error: '$e');
  } finally {
    dio.close(force: true);
  }
}

/// 注入点：测试可 override 成确定性探测。
final Provider<ConnectivityProbe> connectivityProbeProvider =
    Provider<ConnectivityProbe>((Ref ref) => defaultConnectivityProbe);

/// 订阅源连通性状态：按归一化后的订阅地址存结果 + 在途集合。
class ConnectivityState {
  const ConnectivityState({
    this.results = const <String, ConnectivityProbeResult>{},
    this.probing = const <String>{},
  });

  final Map<String, ConnectivityProbeResult> results;
  final Set<String> probing;

  ConnectivityProbeResult? resultOf(String url) {
    final String normalized = normalizeSubscriptionUrl(url);
    return results[normalized] ?? results[url];
  }

  bool isProbing(String url) {
    final String normalized = normalizeSubscriptionUrl(url);
    return probing.contains(normalized) || probing.contains(url);
  }
}

/// 汇总一串订阅地址的连通情况（去重、跳过非 HTTP 地址）。
class ConnectivitySummary {
  const ConnectivitySummary({
    required this.total,
    required this.ok,
    required this.failed,
    required this.pending,
  });

  /// 参与统计的订阅地址数（去重后的 HTTP(S) 地址）。
  final int total;

  /// 已确认连通的地址数。
  final int ok;

  /// 已确认不连通的地址数。
  final int failed;

  /// 还没有结果的地址数（未检测 / 检测中 / 本次跳过）。
  final int pending;

  int get tested => ok + failed;

  /// 只有每个地址都有确定结果，才允许给出连通率。
  bool get complete => total > 0 && pending == 0;

  /// 连通率百分比（0–100）。未检测完成时为 null，绝不用默认 100 顶替。
  int? get percent => complete ? ((ok * 100) / total).round() : null;
}

/// 统计订阅地址的连通情况。
ConnectivitySummary summarizeConnectivity(
  List<String> urls,
  ConnectivityState state,
) {
  final Set<String> unique = <String>{};
  for (final String raw in urls) {
    if (!isProbeableSubscriptionUrl(raw)) continue;
    unique.add(normalizeSubscriptionUrl(raw));
  }
  int ok = 0;
  int failed = 0;
  int pending = 0;
  for (final String url in unique) {
    final ConnectivityProbeResult? result = state.results[url];
    if (result == null) {
      pending++;
    } else if (result.ok) {
      ok++;
    } else {
      failed++;
    }
  }
  return ConnectivitySummary(
    total: unique.length,
    ok: ok,
    failed: failed,
    pending: pending,
  );
}

class MineConnectivityNotifier extends Notifier<ConnectivityState> {
  @override
  ConnectivityState build() => const ConnectivityState();

  /// 对 [urls] 做一轮探测：跳过在途地址、清理已不在列表里的旧结果、
  /// 对 [force] 或超过 [kConnectivityFreshMinutes] 的结果重测。
  Future<void> probe(List<String> urls, {bool force = false}) async {
    final List<String> targets = <String>[];
    final Set<String> seen = <String>{};
    for (final String raw in urls) {
      if (!isProbeableSubscriptionUrl(raw)) continue;
      final String normalized = normalizeSubscriptionUrl(raw);
      if (seen.add(normalized)) {
        targets.add(normalized);
      }
    }

    final DateTime now = DateTime.now();
    final Map<String, ConnectivityProbeResult> kept =
        <String, ConnectivityProbeResult>{
      for (final MapEntry<String, ConnectivityProbeResult> entry
          in state.results.entries)
        if (targets.contains(entry.key)) entry.key: entry.value,
    };
    final Set<String> inFlight = <String>{
      for (final String url in state.probing)
        if (targets.contains(url)) url,
    };

    final List<String> due = targets
        .where((String url) {
          if (inFlight.contains(url)) return false;
          if (force) return true;
          final ConnectivityProbeResult? cached = kept[url];
          if (cached == null) return true;
          return now.difference(cached.at).inMinutes >=
              kConnectivityFreshMinutes;
        })
        .toList(growable: false);

    final bool pruned =
        kept.length != state.results.length ||
        inFlight.length != state.probing.length;
    if (pruned || due.isNotEmpty) {
      state = ConnectivityState(
        results: kept,
        probing: <String>{...inFlight, ...due},
      );
    }
    if (due.isEmpty) return;

    final ConnectivityProbe probe = ref.read(connectivityProbeProvider);
    await Future.wait(
      due.map((String url) async {
        ConnectivityProbeResult? result;
        try {
          result = await probe(url);
        } catch (e) {
          result = ConnectivityProbeResult(
            ok: false,
            at: DateTime.now(),
            error: '$e',
          );
        }
        if (!ref.mounted) return;
        final Map<String, ConnectivityProbeResult> results =
            <String, ConnectivityProbeResult>{...state.results};
        final Set<String> probing = <String>{...state.probing}..remove(url);
        if (result != null) {
          results[url] = result;
        }
        state = ConnectivityState(results: results, probing: probing);
      }),
    );
  }
}

/// 「我的」页连通率的状态源。
final NotifierProvider<MineConnectivityNotifier, ConnectivityState>
    mineConnectivityProvider =
    NotifierProvider<MineConnectivityNotifier, ConnectivityState>(
      MineConnectivityNotifier.new,
    );
