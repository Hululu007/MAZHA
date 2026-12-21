import 'package:material_ui/material_ui.dart';
import 'package:m3_catvod/ui/expressive/expressive_chips.dart';
import 'package:m3_catvod/ui/expressive/expressive_sheet.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/shape.dart';
import 'package:m3_catvod/ui/surface.dart';
import 'package:m3_catvod/ui/typography.dart';

/// Emoji 主色的分组（ImageToolbox `EmojiSettingItem` 的分类选择器）。
enum EmojiPrimaryCategory {
  fruit('水果'),
  nature('自然'),
  food('美食'),
  animal('动物'),
  symbol('符号');

  const EmojiPrimaryCategory(this.label);

  final String label;
}

/// 一个 Emoji 主色选项：emoji 字形 + 主题种子色。
class EmojiPrimaryOption {
  const EmojiPrimaryOption(this.emoji, this.argb, this.category);

  final String emoji;
  final int argb;
  final EmojiPrimaryCategory category;
}

/// 全量 Emoji 主色种子（R1.1 扩展；与 R1 `kEmojiPrimaries` 16 项兼容——
/// 前 16 项颜色与顺序一致，索引可直接复用）。
const List<EmojiPrimaryOption> kEmojiPrimaryOptions = <EmojiPrimaryOption>[
  // 前 16 项：与 R1 `kEmojiPrimaries` / ImageToolbox 预设保持索引一致。
  EmojiPrimaryOption('🍎', 0xFFE53935, EmojiPrimaryCategory.fruit),
  EmojiPrimaryOption('🍊', 0xFFFB8C00, EmojiPrimaryCategory.fruit),
  EmojiPrimaryOption('🍋', 0xFFFDD835, EmojiPrimaryCategory.fruit),
  EmojiPrimaryOption('🥑', 0xFF7CB342, EmojiPrimaryCategory.fruit),
  EmojiPrimaryOption('🌿', 0xFF2E7D32, EmojiPrimaryCategory.nature),
  EmojiPrimaryOption('🐬', 0xFF29B6F6, EmojiPrimaryCategory.animal),
  EmojiPrimaryOption('🫐', 0xFF3949AB, EmojiPrimaryCategory.fruit),
  EmojiPrimaryOption('🍇', 0xFF8E24AA, EmojiPrimaryCategory.fruit),
  EmojiPrimaryOption('🌸', 0xFFEC407A, EmojiPrimaryCategory.nature),
  EmojiPrimaryOption('🔥', 0xFFD84315, EmojiPrimaryCategory.nature),
  EmojiPrimaryOption('☕', 0xFF6D4C41, EmojiPrimaryCategory.food),
  EmojiPrimaryOption('🌙', 0xFF303F9F, EmojiPrimaryCategory.nature),
  EmojiPrimaryOption('⭐', 0xFFFFB300, EmojiPrimaryCategory.symbol),
  EmojiPrimaryOption('🍀', 0xFF43A047, EmojiPrimaryCategory.nature),
  EmojiPrimaryOption('🧊', 0xFF4DD0E1, EmojiPrimaryCategory.nature),
  EmojiPrimaryOption('🎨', 0xFFAB47BC, EmojiPrimaryCategory.symbol),
  // 水果扩展
  EmojiPrimaryOption('🍉', 0xFFEF5350, EmojiPrimaryCategory.fruit),
  EmojiPrimaryOption('🍓', 0xFFE91E63, EmojiPrimaryCategory.fruit),
  EmojiPrimaryOption('🍑', 0xFFFF7043, EmojiPrimaryCategory.fruit),
  EmojiPrimaryOption('🥝', 0xFF8BC34A, EmojiPrimaryCategory.fruit),
  EmojiPrimaryOption('🍍', 0xFFF9A825, EmojiPrimaryCategory.fruit),
  EmojiPrimaryOption('🍌', 0xFFFDD835, EmojiPrimaryCategory.fruit),
  EmojiPrimaryOption('🥥', 0xFF8D6E63, EmojiPrimaryCategory.fruit),
  EmojiPrimaryOption('🍒', 0xFFC62828, EmojiPrimaryCategory.fruit),
  EmojiPrimaryOption('🍈', 0xFFAED581, EmojiPrimaryCategory.fruit),
  EmojiPrimaryOption('🥭', 0xFFFFB74D, EmojiPrimaryCategory.fruit),
  // 自然扩展
  EmojiPrimaryOption('🌱', 0xFF43A047, EmojiPrimaryCategory.nature),
  EmojiPrimaryOption('🌵', 0xFF2E7D32, EmojiPrimaryCategory.nature),
  EmojiPrimaryOption('🌲', 0xFF1B5E20, EmojiPrimaryCategory.nature),
  EmojiPrimaryOption('🍁', 0xFFD84315, EmojiPrimaryCategory.nature),
  EmojiPrimaryOption('🌊', 0xFF0288D1, EmojiPrimaryCategory.nature),
  EmojiPrimaryOption('☀️', 0xFFF57F17, EmojiPrimaryCategory.nature),
  EmojiPrimaryOption('🌈', 0xFF7CB342, EmojiPrimaryCategory.nature),
  EmojiPrimaryOption('❄️', 0xFF4DD0E1, EmojiPrimaryCategory.nature),
  EmojiPrimaryOption('🌻', 0xFFFFB300, EmojiPrimaryCategory.nature),
  EmojiPrimaryOption('🍂', 0xFFBF360C, EmojiPrimaryCategory.nature),
  // 美食扩展
  EmojiPrimaryOption('🍵', 0xFF33691E, EmojiPrimaryCategory.food),
  EmojiPrimaryOption('🍫', 0xFF4E342E, EmojiPrimaryCategory.food),
  EmojiPrimaryOption('🍰', 0xFFF06292, EmojiPrimaryCategory.food),
  EmojiPrimaryOption('🍕', 0xFFE64A19, EmojiPrimaryCategory.food),
  EmojiPrimaryOption('🍔', 0xFFFF7043, EmojiPrimaryCategory.food),
  EmojiPrimaryOption('🍣', 0xFFF48FB1, EmojiPrimaryCategory.food),
  EmojiPrimaryOption('🍜', 0xFFD84315, EmojiPrimaryCategory.food),
  EmojiPrimaryOption('🍺', 0xFFFFA000, EmojiPrimaryCategory.food),
  EmojiPrimaryOption('🍷', 0xFF7B1FA2, EmojiPrimaryCategory.food),
  EmojiPrimaryOption('🍦', 0xFF90CAF9, EmojiPrimaryCategory.food),
  // 动物扩展
  EmojiPrimaryOption('🐳', 0xFF0277BD, EmojiPrimaryCategory.animal),
  EmojiPrimaryOption('🐦', 0xFF03A9F4, EmojiPrimaryCategory.animal),
  EmojiPrimaryOption('🦋', 0xFF7E57C2, EmojiPrimaryCategory.animal),
  EmojiPrimaryOption('🐝', 0xFFFBC02D, EmojiPrimaryCategory.animal),
  EmojiPrimaryOption('🐞', 0xFFD32F2F, EmojiPrimaryCategory.animal),
  EmojiPrimaryOption('🐢', 0xFF388E3C, EmojiPrimaryCategory.animal),
  EmojiPrimaryOption('🐘', 0xFF78909C, EmojiPrimaryCategory.animal),
  EmojiPrimaryOption('🦊', 0xFFFB8C00, EmojiPrimaryCategory.animal),
  EmojiPrimaryOption('🐼', 0xFF616161, EmojiPrimaryCategory.animal),
  EmojiPrimaryOption('🐙', 0xFF880E4F, EmojiPrimaryCategory.animal),
  EmojiPrimaryOption('🐠', 0xFF26C6DA, EmojiPrimaryCategory.animal),
  EmojiPrimaryOption('🦄', 0xFF9C27B0, EmojiPrimaryCategory.animal),
  // 符号扩展
  EmojiPrimaryOption('🎵', 0xFF7E57C2, EmojiPrimaryCategory.symbol),
  EmojiPrimaryOption('❤️', 0xFFE53935, EmojiPrimaryCategory.symbol),
  EmojiPrimaryOption('💙', 0xFF1E88E5, EmojiPrimaryCategory.symbol),
  EmojiPrimaryOption('💚', 0xFF43A047, EmojiPrimaryCategory.symbol),
  EmojiPrimaryOption('💜', 0xFF8E24AA, EmojiPrimaryCategory.symbol),
  EmojiPrimaryOption('🧡', 0xFFFB8C00, EmojiPrimaryCategory.symbol),
  EmojiPrimaryOption('💛', 0xFFFDD835, EmojiPrimaryCategory.symbol),
  EmojiPrimaryOption('🎯', 0xFFD32F2F, EmojiPrimaryCategory.symbol),
  EmojiPrimaryOption('🎮', 0xFF5C6BC0, EmojiPrimaryCategory.symbol),
  EmojiPrimaryOption('🎁', 0xFFD81B60, EmojiPrimaryCategory.symbol),
  EmojiPrimaryOption('✨', 0xFFFFC107, EmojiPrimaryCategory.symbol),
  EmojiPrimaryOption('💎', 0xFF00ACC1, EmojiPrimaryCategory.symbol),
];

/// 弹出 Emoji 主色选择器（搜索 + 分类筛选 + 网格）。
///
/// 返回选中的 `kEmojiPrimaryOptions` 索引；关闭不做选择时返回 null。
Future<int?> showEmojiPrimaryPicker(
  BuildContext context, {
  required int selectedIndex,
}) {
  return showMazhaSheet<int>(
    context: context,
    builder: (BuildContext sheetContext) =>
        _EmojiPrimaryPicker(selectedIndex: selectedIndex),
  );
}

class _EmojiPrimaryPicker extends StatefulWidget {
  const _EmojiPrimaryPicker({required this.selectedIndex});

  final int selectedIndex;

  @override
  State<_EmojiPrimaryPicker> createState() => _EmojiPrimaryPickerState();
}

class _EmojiPrimaryPickerState extends State<_EmojiPrimaryPicker> {
  final TextEditingController _query = TextEditingController();
  EmojiPrimaryCategory? _category;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  bool _matches(EmojiPrimaryOption option, String query) {
    if (_category != null && option.category != _category) return false;
    if (query.isEmpty) return true;
    if (option.emoji.contains(query)) return true;
    if (option.category.label.contains(query)) return true;
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme cs = Theme.of(context).colorScheme;
    final String query = _query.text.trim();
    final List<int> matches = <int>[
      for (int i = 0; i < kEmojiPrimaryOptions.length; i++)
        if (_matches(kEmojiPrimaryOptions[i], query)) i,
    ];
    final double sheetHeight = MediaQuery.sizeOf(context).height * 0.62;
    return SizedBox(
      height: sheetHeight,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('选择 Emoji 主色', style: AppTextStyle.title2.of(context)),
            const SizedBox(height: 10),
            TextField(
              controller: _query,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                isDense: true,
                prefixIcon: Icon(Icons.search_rounded, size: 20),
                hintText: '搜索分类或 Emoji',
              ),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ExpressiveChip(
                      label: '全部',
                      role: ExpressiveChipRole.choice,
                      selected: _category == null,
                      onTap: () => setState(() => _category = null),
                    ),
                  ),
                  for (final EmojiPrimaryCategory c in EmojiPrimaryCategory.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ExpressiveChip(
                        label: c.label,
                        role: ExpressiveChipRole.choice,
                        selected: _category == c,
                        onTap: () => setState(() => _category = c),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: matches.isEmpty
                  ? Center(
                      child: Text(
                        '没有匹配的 Emoji',
                        style: AppTextStyle.subheadline.of(context).copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.only(bottom: 8),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 6,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        mainAxisExtent: 56,
                      ),
                      itemCount: matches.length,
                      itemBuilder: (BuildContext context, int i) {
                        final int index = matches[i];
                        final EmojiPrimaryOption option =
                            kEmojiPrimaryOptions[index];
                        final bool selected = index == widget.selectedIndex;
                        return Semantics(
                          button: true,
                          selected: selected,
                          label: '${option.emoji} ${option.category.label}',
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => Navigator.of(context).pop(index),
                            child: AnimatedContainer(
                              duration: ExpressiveTokens.durationFast,
                              decoration: BoxDecoration(
                                color: selected
                                    ? Color(option.argb).withValues(alpha: 0.28)
                                    : SurfaceLevel.card.colorOf(cs),
                                borderRadius: AppRadius.all(14),
                                border: Border.all(
                                  color: selected
                                      ? Color(option.argb)
                                      : cs.outlineVariant.withValues(alpha: 0.6),
                                  width: selected ? 2 : 1,
                                ),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                option.emoji,
                                style: AppTextStyle.custom(
                                  context,
                                  size: 26,
                                  leading: 32,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
