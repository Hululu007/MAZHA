import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/shape.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:m3_catvod/ui/typography.dart';

/// 弹出菜单选项（FlClash 风格语言/外观选择菜单）。
class ChoiceMenuOption<T> {
  const ChoiceMenuOption({
    required this.value,
    required this.label,
    this.preview,
  });

  final T value;
  final String label;

  /// 可选的颜色预览（如配色方案 / 配色元组）。
  final int? preview;
}

/// 在 [anchor] 下方（空间不足则上方）弹出单选菜单，返回选中项。
///
/// 交互与 FlClash 弹出菜单一致：锚点下方弹出、圆角表面、选中项带勾选与
/// 主色强调；键盘与读屏可用（`PopupMenuItem` 默认语义）。
Future<T?> showChoiceMenu<T>({
  required BuildContext context,
  required BuildContext anchorContext,
  required List<ChoiceMenuOption<T>> options,
  required T? selected,
  String? title,
}) async {
  final RenderBox? anchorBox = anchorContext.findRenderObject() as RenderBox?;
  final RenderBox? overlayBox =
      Overlay.of(context).context.findRenderObject() as RenderBox?;
  if (anchorBox == null || overlayBox == null) return null;

  final Offset topLeft = anchorBox.localToGlobal(Offset.zero, ancestor: overlayBox);
  final Offset bottomRight = anchorBox.localToGlobal(
    anchorBox.size.bottomRight(Offset.zero),
    ancestor: overlayBox,
  );
  final RelativeRect position = RelativeRect.fromRect(
    Rect.fromPoints(topLeft, bottomRight),
    Offset.zero & overlayBox.size,
  );

  final ColorScheme cs = Theme.of(context).colorScheme;
  final List<PopupMenuEntry<T>> items = <PopupMenuEntry<T>>[
    if (title != null)
      PopupMenuItem<T>(
        enabled: false,
        height: 32,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
        child: Text(
          title,
          style: AppTextStyle.caption1.of(context).copyWith(
            color: cs.onSurfaceVariant,
          ),
        ),
      ),
    for (final ChoiceMenuOption<T> option in options)
      PopupMenuItem<T>(
        value: option.value,
        height: 48,
        child: Row(
          children: <Widget>[
            if (option.preview != null) ...<Widget>[
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: Color(option.preview!),
                  shape: BoxShape.circle,
                  border: Border.all(color: cs.outlineVariant),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(
                option.label,
                style: AppTextStyle.subheadline.of(context).copyWith(
                  fontWeight: option.value == selected
                      ? FontWeight.w700
                      : FontWeight.w500,
                ),
              ),
            ),
            if (option.value == selected) ...<Widget>[
              const SizedBox(width: 8),
              GlyphIcon(AppGlyphs.check, size: 18, color: cs.primary),
            ],
          ],
        ),
      ),
  ];

  return showMenu<T>(
    context: context,
    position: position,
    items: items,
    shape: RoundedRectangleBorder(borderRadius: AppRadius.all(16)),
    color: SurfaceLevel.card.colorOf(cs),
    elevation: 4,
    constraints: const BoxConstraints(minWidth: 220, maxWidth: 320),
  );
}

/// 触发 [showChoiceMenu] 的设置行控件（FlClash 设置项PopupMenu 形态）。
///
/// 一行：图标 → 标题（+ 可选说明）→ 当前值（带颜色点）→ 右箭头。
class ChoiceMenuTile<T> extends StatelessWidget {
  const ChoiceMenuTile({
    super.key,
    required this.label,
    required this.valueLabel,
    required this.onTap,
    this.caption,
    this.leadingIcon = AppGlyphs.palette,
    this.previewColor,
  });

  final String label;
  final String valueLabel;
  final VoidCallback onTap;
  final String? caption;
  final Glyph leadingIcon;
  final int? previewColor;

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: label,
      value: valueLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
              children: <Widget>[
                GlyphIcon(leadingIcon, size: 18, color: cs.onSurfaceVariant),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(label, style: AppTextStyle.subheadline.of(context)),
                      if (caption != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            caption!,
                            style: AppTextStyle.caption1.of(context).copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (previewColor != null) ...<Widget>[
                  Container(
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      color: Color(previewColor!),
                      shape: BoxShape.circle,
                      border: Border.all(color: cs.outlineVariant),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  valueLabel,
                  style: AppTextStyle.subheadline.of(context).copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 2),
                GlyphIcon(
                  AppGlyphs.chevronForward,
                  size: 16,
                  color: cs.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
