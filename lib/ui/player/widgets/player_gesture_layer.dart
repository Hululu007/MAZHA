part of '../player_view.dart';

/// 手势层：只负责把原始手势翻译成回调，不含任何播放逻辑。
///
/// 手势口径与重构前一致：
/// 单击 / 双击 / 长按（临时 2×）/ 左右拖（进度预览）/ 上下拖（左亮度、右音量）。
///
/// P5-4-R4 手势仲裁：`onVerticalDragStart` 带手势层宽度回调，调用方据此在
/// **拖动开始时**锁定左右侧别；拖动过程中不再重判，避免手势中途从亮度跳到音量。
class PlayerGestureLayer extends StatelessWidget {
  const PlayerGestureLayer({
    super.key,
    required this.child,
    required this.onTap,
    required this.onDoubleTap,
    required this.onLongPressStart,
    required this.onLongPressEnd,
    required this.onHorizontalDragUpdate,
    required this.onHorizontalDragEnd,
    required this.onVerticalDragUpdate,
    required this.onVerticalDragEnd,
    this.onHorizontalDragStart,
    this.onVerticalDragStart,
    this.onVerticalDragCancel,
  });

  final Widget child;
  final VoidCallback onTap;
  final VoidCallback onDoubleTap;
  final VoidCallback onLongPressStart;
  final VoidCallback onLongPressEnd;
  final void Function(DragUpdateDetails details) onHorizontalDragUpdate;
  final VoidCallback onHorizontalDragEnd;
  final void Function(DragUpdateDetails details) onVerticalDragUpdate;
  final VoidCallback onVerticalDragEnd;
  final VoidCallback? onHorizontalDragStart;

  /// `details.localPosition` 相对于手势层；`width` 为手势层宽度（用于判左右侧）。
  final void Function(DragStartDetails details, double width)?
  onVerticalDragStart;
  final VoidCallback? onVerticalDragCancel;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          onLongPressStart: (_) => onLongPressStart(),
          onLongPressEnd: (_) => onLongPressEnd(),
          onLongPressCancel: onLongPressEnd,
          onDoubleTap: onDoubleTap,
          onHorizontalDragStart: (_) => onHorizontalDragStart?.call(),
          onHorizontalDragUpdate: onHorizontalDragUpdate,
          onHorizontalDragEnd: (_) => onHorizontalDragEnd(),
          onVerticalDragStart: (DragStartDetails details) =>
              onVerticalDragStart?.call(details, width),
          onVerticalDragUpdate: onVerticalDragUpdate,
          onVerticalDragEnd: (_) => onVerticalDragEnd(),
          onVerticalDragCancel: onVerticalDragCancel,
          child: child,
        );
      },
    );
  }
}
