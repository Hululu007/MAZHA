import 'package:m3_catvod/ui/motion.dart';
import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/ui/typography.dart';

/// 全局分段选择器：胶囊外观 + 独立高亮块平滑移动。
///
/// 设计要点：
/// - 外框一个整胶囊，内部高亮块用 `AnimatedAlign` + `AnimatedContainer` 移动，
///   位置与宽度一起过渡，避免「先跳位再变色」的闪烁；
/// - 文字层始终占据固定槽位（`Expanded`），只有颜色与字重在变，
///   因此不会因为高亮块移动而重排、抖动；
/// - 高亮块用 `IgnorePointer`，点击永远落在槽位上，快速连点不会丢事件。
class CapsuleSegmented<T> extends StatelessWidget {
  const CapsuleSegmented({
    super.key,
    required this.values,
    required this.labels,
    required this.selected,
    required this.onChanged,
    this.height = 38,
    this.padding = 3,
    this.scrollable = false,
  });

  final List<T> values;
  final List<String> labels;
  final T selected;
  final ValueChanged<T> onChanged;
  final double height;
  final double padding;

  /// 选项较多（如 9 档色盲模拟）时横向滚动，每项按文字宽度自适应。
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final int index = values.indexOf(selected).clamp(0, values.length - 1);
    if (scrollable) {
      return Container(
        height: height,
        padding: EdgeInsets.all(padding),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(height / 2),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: <Widget>[
              for (int i = 0; i < values.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 2),
                Semantics(
                  button: true,
                  selected: i == index,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(values[i]),
                    child: AnimatedContainer(
                      duration: AppMotion.fast,
                      curve: AppMotion.standard,
                      height: height - padding * 2,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: i == index ? scheme.primary : Colors.transparent,
                        borderRadius: BorderRadius.circular(height / 2),
                      ),
                      child: AnimatedDefaultTextStyle(
                        duration: AppMotion.instant,
                        style: AppTextStyle.footnote.of(context).copyWith(
                          fontWeight: i == index ? FontWeight.w700 : FontWeight.w500,
                          color: i == index ? scheme.onPrimary : scheme.onSurfaceVariant,
                        ),
                        child: Text(labels[i]),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }
    final double fraction = values.length == 1 ? 1 : 1 / values.length;
    final double alignX = values.length == 1
        ? 0
        : (index / (values.length - 1)) * 2 - 1;

    return Container(
      height: height,
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(height / 2),
      ),
      child: Stack(
        children: <Widget>[
          AnimatedAlign(
            duration: AppMotion.fast,
            curve: AppMotion.standard,
            alignment: Alignment(alignX, 0),
            child: FractionallySizedBox(
              widthFactor: fraction,
              heightFactor: 1,
              child: AnimatedContainer(
                duration: AppMotion.fast,
                curve: AppMotion.standard,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(height / 2),
                ),
              ),
            ),
          ),
          Row(
            children: <Widget>[
              for (int i = 0; i < values.length; i++)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(values[i]),
                    child: Center(
                      child: AnimatedDefaultTextStyle(
                        duration: AppMotion.instant,
                        style: AppTextStyle.footnote
                            .of(context)
                            .copyWith(
                              fontWeight: i == index
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: i == index
                                  ? scheme.onPrimary
                                  : scheme.onSurfaceVariant,
                            ),
                        child: Text(labels[i]),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
