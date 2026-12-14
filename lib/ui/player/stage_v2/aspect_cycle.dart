import 'package:m3_catvod/ui/player/controller/player_facade.dart'
    show PlayerAspectMode;

/// 画面比例的**确定性循环顺序**（P5-4-R1 §五）。
///
/// 与 HUD 胶囊标签、舞台 `_aspectLabels` 一一对应：自适应 → 16:9 → 4:3 → 充满 →
/// 回到自适应。顺序只在这里定义一次，UI 只负责显示与点击，避免面板/胶囊/舞台各
/// 自维护一份顺序而产生矛盾状态。
const List<PlayerAspectMode> kPlayerAspectCycle = <PlayerAspectMode>[
  PlayerAspectMode.auto,
  PlayerAspectMode.ratio16x9,
  PlayerAspectMode.ratio4x3,
  PlayerAspectMode.fill,
];

/// 比例切换的**状态反馈窗口**（P5-4-R4 §三·3）：点击后图标先给 150ms 的轻量
/// 状态反馈，再执行真实比例切换。窗口太短读不出反馈，太长会让操作显得迟钝。
const Duration kAspectTransitionDelay = Duration(milliseconds: 150);

/// 返回 `current` 在循环里的**下一个**模式；已经在末尾则回到第一个。
///
/// `current` 不在顺序表里（例如未来新增了枚举值但忘了登记）时不抛异常、也不
/// 吞掉点击：直接回到第一档，让用户至少能回到一个确定状态。
PlayerAspectMode nextAspectMode(
  PlayerAspectMode current, {
  List<PlayerAspectMode> order = kPlayerAspectCycle,
}) {
  assert(order.isNotEmpty, '画面比例循环顺序不能为空');
  final int index = order.indexOf(current);
  if (index < 0) {
    return order.first;
  }
  return order[(index + 1) % order.length];
}
