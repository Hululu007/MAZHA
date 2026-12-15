import '../stage_v2/ref_level_slider.dart' show PlayerLevelKind;

/// 一次竖向亮度/音量手势的结果（纯数据，便于测试）。
class PlayerLevelStep {
  const PlayerLevelStep({
    required this.value,
    required this.overscroll,
    required this.boundaryHaptic,
  });

  /// 新的 0..1 值（亮度下限 0.01，避免窗口全黑）。
  final double value;

  /// 越界位移（dp，正=超过上限、负=低于下限），供 UI 做过冲反馈。
  final double overscroll;

  /// 是否刚刚到达 0% / 100% 边界（一次手势内同一侧只触发一次触觉）。
  final bool boundaryHaptic;
}

/// P5-4-R7：竖向亮度/音量手势的**纯状态机**（不依赖 Widget 树）。
///
/// 约定：
/// - 手势归属只在 `begin` 时由按下的水平位置决定（左半屏=亮度、右半屏=音量），
///   之后（即使手指滑过中线）**不切换**——一次手势只有一个所有者；
/// - 竖直行程 [travelDp] 对应 0..1 全量程；
/// - 到达 0% / 100% 边界只触发一次 `boundaryHaptic`。
class PlayerLevelGesture {
  /// 走完整条 0..1 全量程所需的竖直行程（dp）。
  static const double travelDp = 300;

  PlayerLevelKind? _kind;
  double _value = 0;
  double _overscroll = 0;
  int _boundary = 0;

  bool get active => _kind != null;
  PlayerLevelKind? get kind => _kind;
  double get value => _value;
  double get overscroll => _overscroll;

  double get _minValue =>
      _kind == PlayerLevelKind.brightness ? 0.01 : 0.0;

  /// 开始一次竖向手势：仅此时按水平位置决定归属。
  PlayerLevelKind begin({
    required double dx,
    required double width,
    required double value,
  }) {
    final PlayerLevelKind kind =
        dx < width / 2 ? PlayerLevelKind.brightness : PlayerLevelKind.volume;
    _kind = kind;
    _value = value.isNaN ? 0.0 : value.clamp(_minFor(kind), 1.0);
    _overscroll = 0;
    _boundary = _boundaryOf(_value);
    return kind;
  }

  /// 更新：`deltaDp` 为手指向上移动的正值（向上=增大）。
  PlayerLevelStep update(double deltaDp) {
    if (_kind == null) {
      return PlayerLevelStep(
        value: _value,
        overscroll: 0,
        boundaryHaptic: false,
      );
    }
    final double min = _minValue;
    final double raw = _value + deltaDp / travelDp;
    final double clamped = raw.clamp(min, 1.0);
    _overscroll = ((raw - clamped) * travelDp).clamp(-10.0, 10.0);
    final int boundary = clamped >= 1.0
        ? 1
        : (clamped <= min ? -1 : 0);
    final bool haptic = boundary != 0 && boundary != _boundary;
    _boundary = boundary;
    _value = clamped;
    return PlayerLevelStep(
      value: clamped,
      overscroll: _overscroll,
      boundaryHaptic: haptic,
    );
  }

  /// 结束手势：清空本次归属与边界（下一次手势重新仲裁）。
  void end() {
    _kind = null;
    _overscroll = 0;
    _boundary = 0;
  }

  static double _minFor(PlayerLevelKind kind) =>
      kind == PlayerLevelKind.brightness ? 0.01 : 0.0;

  int _boundaryOf(double value) {
    if (value >= 1.0) return 1;
    if (value <= _minValue) return -1;
    return 0;
  }
}
