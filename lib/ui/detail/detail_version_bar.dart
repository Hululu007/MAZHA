import 'package:m3_catvod/catvod/catvod_models.dart';
import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/ui/context.dart';
import 'package:m3_catvod/ui/detail/line_chips.dart';
import 'package:m3_catvod/ui/expressive/expressive_chips.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/typography.dart';
import 'package:material_ui/material_ui.dart';

/// 详情页的「片源与线路」区。
///
/// 只有真实存在可选对象时才出现：至少两个站源、或至少两条线路。
/// 单个站源且单条线路时不渲染标题和占位，避免出现点了没反应的空切换条。
/// 站源切换是独立动作（[ExpressiveChipRole.assist]），线路是互斥选择
/// （[ExpressiveChipRole.choice]），两者都不与主播放按钮争抢首屏密度。
class DetailVersionBar extends StatelessWidget {
  const DetailVersionBar({
    super.key,
    required this.sourceCount,
    required this.currentSourceName,
    required this.onPickSource,
    required this.groups,
    required this.selectedLineIndex,
    required this.onSelectLine,
  });

  final int sourceCount;
  final String currentSourceName;
  final VoidCallback onPickSource;
  final List<EpisodeGroup> groups;
  final int selectedLineIndex;
  final ValueChanged<int> onSelectLine;

  @override
  Widget build(BuildContext context) {
    final bool hasSourceChoices = sourceCount > 1;
    final bool hasLineChoices = groups.length > 1;
    if (!hasSourceChoices && !hasLineChoices) {
      return const SizedBox.shrink();
    }

    final AppStrings strings = AppStrings.of(context);
    final ColorScheme colors = context.colorScheme;
    final String sourceSemantic = strings.idf(
      'detail.switchSiteSemantic',
      <String, String>{'current': currentSourceName, 'n': '$sourceCount'},
    );

    return Material(
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(
              strings.id('detail.sourcesAndLines'),
              style: AppTextStyle.caption1
                  .of(context, emphasized: true)
                  .copyWith(color: colors.onSurfaceVariant),
            ),
          ),
          if (hasSourceChoices)
            Padding(
              padding: const EdgeInsets.only(top: ExpressiveTokens.space1),
              child: ExpressiveChip(
                key: const ValueKey<String>('detail-source-picker'),
                label: strings.idf('detail.switchSourceCount', <String, String>{
                  'n': '$sourceCount',
                }),
                role: ExpressiveChipRole.assist,
                dense: true,
                semanticLabel: sourceSemantic,
                onTap: onPickSource,
              ),
            ),
          if (hasLineChoices)
            LineChips(
              groups: groups,
              selectedIndex: selectedLineIndex,
              onSelected: onSelectLine,
            ),
        ],
      ),
    );
  }
}
