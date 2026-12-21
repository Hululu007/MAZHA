import 'package:flutter_riverpod/flutter_riverpod.dart';

/// R1.1 首次启动「开始使用」流程状态。
///
/// 门禁本身不依赖持久化键：老用户已保存订阅地址（`subscription_urls` 非空）
/// 或已有可用的站点配置时直接进主界面；只有「空订阅 + 无站源」的新用户
/// 才会看到 [StartView]。
///
/// [busy] 在解析期间为 true —— 刚 `add()` 的地址立刻让 urls 变非空，
/// 若不看 busy，未校验完的新地址就会提前放行进入主界面。
class StartFlowState {
  const StartFlowState({this.busy = false});

  final bool busy;

  StartFlowState copyWith({bool? busy}) =>
      StartFlowState(busy: busy ?? this.busy);
}

class StartFlowNotifier extends Notifier<StartFlowState> {
  @override
  StartFlowState build() => const StartFlowState();

  void markBusy(bool value) {
    if (state.busy == value) {
      return;
    }
    state = state.copyWith(busy: value);
  }
}

final NotifierProvider<StartFlowNotifier, StartFlowState> startFlowProvider =
    NotifierProvider<StartFlowNotifier, StartFlowState>(StartFlowNotifier.new);
