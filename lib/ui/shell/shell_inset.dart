import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:m3_catvod/ui/inherited.dart';
import 'package:m3_catvod/ui/navigation_dock.dart';

/// 窄窗口阈值：低于这个宽度时纵向浮动 dock 会盖住列表卡片（320dp 实测压住
/// 第三列），因此退回底部横向栏。阈值只看窗口可用宽度，不看机型。
const double kFloatingDockMinWidth = 600;

/// 是否使用「右下角纵向浮动 dock」。
///
/// 三个条件同时成立才用：内屏（展开态）、窗口够宽、用户没选横向导航。
bool verticalDockFor({
  required bool innerDisplay,
  required double width,
  required String navMode,
}) => innerDisplay && width >= kFloatingDockMinWidth && navMode != 'horizontal';

/// 外壳底部要给页面让出的「系统」空间 —— 只回答系统底部安全区。
///
/// 内屏（展开态）的竖向悬浮 Dock 不参与页面布局占位，也不改变页面高度；
/// 这里保持 P2 的语义不变：`inset == MediaQuery.padding.bottom`，与窗口
/// 形态、Dock 高度无关。
double shellBottomInset(BuildContext context) {
  final double bottom = MediaQuery.paddingOf(context).bottom;
  return bottom.isFinite && bottom > 0 ? bottom : 0;
}

/// 外屏底部横向 Dock 的全部占位（从窗口底边到阴影上沿）。
///
/// 单一来源是 [NavigationDock.bottomReservedHeightOf]：Dock 本体高度 +
/// Dock 底部边距（已含 `max(21, padding.bottom)`）+ 上方阴影。
/// 系统手势区若比整段 Dock 更高，页面还要让出更高的一截；两者取并集，
/// 不相加。
double shellHorizontalDockInset(BuildContext context) {
  final double dock = NavigationDock.bottomReservedHeightOf(context);
  final double gesture = MediaQuery.systemGestureInsetsOf(context).bottom;
  final double safeGesture = gesture.isFinite && gesture > 0 ? gesture : 0;
  return math.max(dock, safeGesture);
}

/// 页面实际使用的底部占位（由 Shell 安装进 [BottomInsetScope]）。
///
/// - `floatingDock == true`（内屏竖向悬浮 Dock）：零 Dock 占位，只剩系统安全区；
/// - `floatingDock == false`（外屏底部横栏 / 其他横栏）：整段 Dock 占位。
double shellPageBottomInset(
  BuildContext context, {
  required bool floatingDock,
}) {
  return floatingDock
      ? shellBottomInset(context)
      : shellHorizontalDockInset(context);
}

/// 列表/滚动容器**末尾**要留的全部空白 —— E1 的唯一出口。
///
/// 外壳内：直接用 Shell 安装的 [BottomInsetScope]（内屏 = 系统安全区；
/// 外屏 = 横向 Dock 占位）；外壳外（推入的路由）：回退到系统底部安全区。
/// 这里不再叠加系统 padding —— 外屏的 Dock 占位本身已含底部边距，
/// 再叠一层就会重复。
double shellTailGap(BuildContext context, {double contentGap = 0}) {
  final double gap = contentGap.isFinite && contentGap > 0 ? contentGap : 0;
  final double inset =
      BottomInsetScope.maybeOf(context) ?? shellBottomInset(context);
  return gap + inset;
}
