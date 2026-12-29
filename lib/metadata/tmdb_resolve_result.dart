/// 按标题匹配 TMDB 影视资料时的**可诊断结果**。
///
/// 旧的 [TmdbClient.resolve] 为保持「资料层不阻断资源层」的契约仍返回
/// `TmdbInfo?`；详情页需要区分「没有匹配」「网络失败」「解析失败」并给出
/// 重试按钮，因此新增本结果类型承载失败分类与脱敏说明。
library;

import 'package:m3_catvod/metadata/tmdb_diag.dart';
import 'package:m3_catvod/metadata/tmdb_models.dart';

class TmdbResolveResult {
  const TmdbResolveResult({
    this.info,
    this.failure = TmdbFailureKind.ok,
    this.message = '',
  });

  const TmdbResolveResult.found(TmdbInfo this.info)
    : failure = TmdbFailureKind.ok,
      message = '';

  const TmdbResolveResult.unmatched({this.message = ''})
    : info = null,
      failure = TmdbFailureKind.match;

  const TmdbResolveResult.notConfigured()
    : info = null,
      failure = TmdbFailureKind.notConfigured,
      message = '';

  final TmdbInfo? info;

  /// 成功找到资料时为 [TmdbFailureKind.ok]。
  final TmdbFailureKind failure;

  /// 脱敏后的失败说明，只用于诊断，不直接展示给用户。
  final String message;

  bool get hasInfo => info != null;

  /// 已配置且请求失败（区别于「没有匹配」与「未配置」），可展示重试。
  bool get hasError =>
      failure != TmdbFailureKind.ok &&
      failure != TmdbFailureKind.match &&
      failure != TmdbFailureKind.notConfigured;

  bool get isUnmatched => info == null && failure == TmdbFailureKind.match;
}
