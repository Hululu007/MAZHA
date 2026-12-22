/// 「换一条线路」的目标选择：**纯函数**，不碰播放器状态。
///
/// 为什么单独一层：失败卡上的文案一直写着「换一条线路试试」，
/// 但恢复决策器（`RecoveryPlanner`）在预算用尽、解码器错误、用户手动钉住线路
/// 时会返回 `askUser` —— 那一刻界面上只有「重试 / 重新解析」，
/// 用户没有任何入口去换线。这里把「下一条线路是哪条、对应的第几集」算清楚，
/// 播放页只负责把结果套上去。
library;

import 'package:m3_catvod/catvod/auto_line_switch.dart';
import 'package:m3_catvod/catvod/catvod_models.dart';

/// 集匹配的结果类型（B2）：明确区分精确匹配、规范化匹配与无法确认。
enum EpisodeMatchKind {
  /// 集名 trim 后完全一致。
  exact,

  /// 集号签名一致（如 `第3集` / `EP3` / `S01E03` / 带清晰度后缀）。
  normalized,

  /// 无法确认对应集（空线路、缺失、重复歧义）。**不得回落到第一集**。
  unmatched,
}

/// 一条目标线路里对当前集的匹配结果。
class EpisodeMatchResult {
  const EpisodeMatchResult({required this.kind, this.episode, this.index});

  static const EpisodeMatchResult unmatched = EpisodeMatchResult(
    kind: EpisodeMatchKind.unmatched,
  );

  final EpisodeMatchKind kind;
  final Episode? episode;
  final int? index;

  bool get matched => episode != null;
}

/// 在 [group] 里确认「当前这一集」：先精确集名，再集号签名，无法确认就
/// 返回 [EpisodeMatchKind.unmatched]。
///
/// - 不按当前下标硬套，也不回落到第一集：换线播错集比不换线更糟。
/// - 重复集名 / 多个不同集名归一到同一签名 → 无法确认对应集，返回 unmatched。
EpisodeMatchResult matchEpisodeInGroup(
  EpisodeGroup group, {
  required String episodeName,
}) {
  if (group.episodes.isEmpty) {
    return EpisodeMatchResult.unmatched;
  }
  final String name = episodeName.trim();
  if (name.isEmpty) {
    return EpisodeMatchResult.unmatched;
  }
  final List<int> exactHits = <int>[];
  for (int i = 0; i < group.episodes.length; i++) {
    if (group.episodes[i].name.trim() == name) {
      exactHits.add(i);
    }
  }
  if (exactHits.length == 1) {
    final int i = exactHits.single;
    return EpisodeMatchResult(
      kind: EpisodeMatchKind.exact,
      episode: group.episodes[i],
      index: i,
    );
  }
  if (exactHits.length > 1) {
    return EpisodeMatchResult.unmatched;
  }
  final String signature = episodeSignatureViaNormalizer(name);
  if (signature.isEmpty) {
    return EpisodeMatchResult.unmatched;
  }
  final List<int> normalizedHits = <int>[];
  for (int i = 0; i < group.episodes.length; i++) {
    if (episodeSignatureViaNormalizer(group.episodes[i].name) == signature) {
      normalizedHits.add(i);
    }
  }
  if (normalizedHits.length == 1) {
    final int i = normalizedHits.single;
    return EpisodeMatchResult(
      kind: EpisodeMatchKind.normalized,
      episode: group.episodes[i],
      index: i,
    );
  }
  return EpisodeMatchResult.unmatched;
}

/// 当前线路之外的**下一条**可用线路（按站源给的顺序循环）。
///
/// - 只有一条线路、或除当前线路外没有非空线路时返回 `null`；
/// - 当前 `flag` 不在列表里（例如站源改名）时，从第 1 条开始；
/// - 不合并、不删线路：就是为了让用户能一条条试过去。
EpisodeGroup? nextEpisodeGroup(
  List<EpisodeGroup> groups, {
  required String currentFlag,
}) {
  if (groups.length < 2) {
    return null;
  }
  int index = groups.indexWhere((EpisodeGroup g) => g.flag == currentFlag);
  for (int step = 1; step <= groups.length; step++) {
    final int i = index < 0 ? step - 1 : (index + step) % groups.length;
    final EpisodeGroup candidate = groups[i];
    if (candidate.flag == currentFlag && index >= 0) {
      continue;
    }
    if (candidate.episodes.isNotEmpty) {
      return candidate;
    }
  }
  return null;
}

/// 在 [group] 里确认当前集；与 [matchEpisodeInGroup] 同一套规则。
///
/// [currentIndex] 仅为兼容旧调用保留，**不参与匹配**：按序号硬套或回落
/// 第一集都可能悄悄播错集。无法确认时返回 null，由调用方明确提示并保持原播放。
Episode? episodeInGroupAt(
  EpisodeGroup group, {
  required String episodeName,
  int? currentIndex,
}) {
  return matchEpisodeInGroup(group, episodeName: episodeName).episode;
}
