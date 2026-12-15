import 'package:flutter/foundation.dart';

/// 一条时间轴 Stop 的来源。
///
/// 只记录「这条标记从哪来」，解析规则与展示策略由调用方（播放业务层）决定；
/// 进度条本身不解析任何影视源数据。
enum PlayerStopSource {
  /// 集内章节（例如播放器内核/流媒体元数据里的 chapters）。
  chapter,

  /// 视频内时间轴标记（例如片头、片尾、广告标记）。
  marker,

  /// 外部扩展提供的时间轴分段。
  external,
}

/// Stop 的有效性状态。
enum PlayerStopValidity {
  /// 可用：会进入规范化结果。
  valid,

  /// 无效（数据源缺项、解析失败或已失效）：不得显示，也不进入规范化结果。
  invalid,
}

/// 时间轴 Stop 的统一数据结构。
///
/// 字段约定：
/// - [id] 稳定标识：同一集内不随重建改变，用于去重与后续跳转；
/// - [position] 相对本集起点的播放时间；
/// - [title] 可选标题（无标题的标记为空串）；
/// - [source] 数据来源；
/// - [validity] 有效性状态。
@immutable
class PlayerTimelineStop {
  const PlayerTimelineStop({
    required this.id,
    required this.position,
    this.title = '',
    required this.source,
    this.validity = PlayerStopValidity.valid,
  });

  final String id;
  final Duration position;
  final String title;
  final PlayerStopSource source;
  final PlayerStopValidity validity;

  bool get isValid => validity == PlayerStopValidity.valid;

  @override
  bool operator ==(Object other) {
    return other is PlayerTimelineStop &&
        other.id == id &&
        other.position == position &&
        other.title == title &&
        other.source == source &&
        other.validity == validity;
  }

  @override
  int get hashCode => Object.hash(id, position, title, source, validity);

  @override
  String toString() =>
      'PlayerTimelineStop(id: $id, position: $position, title: $title, '
      'source: $source, validity: $validity)';
}

/// 规范化停下点：过滤无效条目与越界时间，处理重复时间点，按时间升序输出。
///
/// 规则（与 R7 验收要求的"明确规则"一致）：
/// 1. 总时长未知（`duration <= Duration.zero`）→ 返回空；
/// 2. 丢弃：无效状态、空 id、时间点 `<= 0` 或 `>= duration`；
/// 3. 重复时间点：同一时间只保留**输入顺序里的第一条**（稳定），其余丢弃；
/// 4. 结果按时间升序排列。
List<PlayerTimelineStop> normalizePlayerStops(
  Iterable<PlayerTimelineStop> raw, {
  required Duration duration,
}) {
  if (duration <= Duration.zero) {
    return const <PlayerTimelineStop>[];
  }
  final List<(int, PlayerTimelineStop)> indexed = <(int, PlayerTimelineStop)>[];
  int order = 0;
  for (final PlayerTimelineStop stop in raw) {
    final bool inRange = stop.position > Duration.zero && stop.position < duration;
    if (stop.isValid && stop.id.trim().isNotEmpty && inRange) {
      indexed.add((order, stop));
    }
    order++;
  }
  indexed.sort(((int, PlayerTimelineStop) a, (int, PlayerTimelineStop) b) {
    final int byPosition = a.$2.position.compareTo(b.$2.position);
    return byPosition != 0 ? byPosition : a.$1.compareTo(b.$1);
  });
  final List<PlayerTimelineStop> out = <PlayerTimelineStop>[];
  for (final (int _, PlayerTimelineStop stop) in indexed) {
    if (out.isNotEmpty && out.last.position == stop.position) {
      continue;
    }
    out.add(stop);
  }
  return out;
}

/// 把规范化后的 Stops 投影为进度条需要的「时间点列表」。
///
/// 进度条只做几何渲染（`position / duration`），业务解析全部在这里完成。
List<Duration> resolvePlayerStopPositions(
  Iterable<PlayerTimelineStop> raw, {
  required Duration duration,
}) {
  return <Duration>[
    for (final PlayerTimelineStop stop in normalizePlayerStops(raw, duration: duration))
      stop.position,
  ];
}

/// 把规范化后的 Stops 投影成 0..1 的比例（供需要比例值的渲染层使用）。
List<double> playerStopFractions(
  Iterable<PlayerTimelineStop> raw, {
  required Duration duration,
}) {
  final List<PlayerTimelineStop> stops =
      normalizePlayerStops(raw, duration: duration);
  if (duration <= Duration.zero) {
    return const <double>[];
  }
  final int total = duration.inMicroseconds;
  return <double>[
    for (final PlayerTimelineStop stop in stops)
      (stop.position.inMicroseconds / total).clamp(0.0, 1.0),
  ];
}
