import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/metadata/tmdb_card.dart';
import 'package:m3_catvod/metadata/tmdb_discover_filter.dart';
import 'package:m3_catvod/ui/context.dart';
import 'package:m3_catvod/ui/expressive/expressive_chips.dart';
import 'package:m3_catvod/ui/expressive/expressive_icon_button.dart';
import 'package:m3_catvod/ui/expressive/expressive_loading.dart';
import 'package:m3_catvod/ui/expressive/expressive_motion.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/material_glass.dart';
import 'package:m3_catvod/ui/shape.dart';
import 'package:m3_catvod/ui/typography.dart';
import 'package:m3_catvod/ui/widgets/rating_badges.dart';
import 'package:m3_catvod/ui/widgets/tmdb_picture.dart';

/// P14-C：发现页的浏览范围。
///
/// 范围只影响本页的候选与 TMDB 模块，不改变「本周精选」hero，也不写回
/// 用户的站源或历史偏好。
enum DiscoverScope {
  all('all'),
  movie('movie'),
  tv('tv');

  const DiscoverScope(this.tmdbKind);

  final String tmdbKind;

  String get labelKey => switch (this) {
    DiscoverScope.all => 'discover.scopeAll',
    DiscoverScope.movie => 'discover.scopeMovie',
    DiscoverScope.tv => 'discover.scopeTv',
  };
}

/// 范围筛选与就地搜索入口。两者同处一行，避免发现页顶部出现多套导航。
class DiscoverScopeBar extends StatelessWidget {
  const DiscoverScopeBar({
    super.key,
    required this.scope,
    required this.onScopeChanged,
    required this.searching,
    required this.onToggleSearch,
  });

  final DiscoverScope scope;
  final ValueChanged<DiscoverScope> onScopeChanged;
  final bool searching;
  final VoidCallback onToggleSearch;

  @override
  Widget build(BuildContext context) {
    final AppStrings s = AppStrings.of(context);
    final String searchLabel = s.id(
      searching ? 'discover.searchClose' : 'discover.search',
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ExpressiveTokens.space4,
        ExpressiveTokens.space2,
        ExpressiveTokens.space3,
        ExpressiveTokens.space2,
      ),
      child: Row(
        children: <Widget>[
          // 搜索开关放在左侧：内屏竖向浮动 dock 贴在右侧，放在行尾会被遮挡。
          ExpressiveIconButton(
            key: const ValueKey<String>('discover-search-toggle'),
            icon: GlyphIcon(searching ? AppGlyphs.close : AppGlyphs.search),
            label: searchLabel,
            tooltip: searchLabel,
            selected: searching,
            visualSize: 40,
            onPressed: onToggleSearch,
          ),
          const SizedBox(width: ExpressiveTokens.space1),
          Expanded(
            child: Semantics(
              label: s.id('discover.scopeLabel'),
              container: true,
              explicitChildNodes: true,
              child: ExpressiveChipGroup<DiscoverScope>(
                values: DiscoverScope.values,
                labelOf: (DiscoverScope value) => s.id(value.labelKey),
                selected: <DiscoverScope>{scope},
                onChanged: (Set<DiscoverScope> next) {
                  if (next.isEmpty) return;
                  final DiscoverScope picked = next.first;
                  if (picked != scope) onScopeChanged(picked);
                },
                mode: ExpressiveChipGroupMode.single,
                role: ExpressiveChipRole.filter,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 候选筛选：年份与类型两组单选 chips。
///
/// 只影响「发现候选」分页，不改变 Hero 与已发布的模块区。两组都保留
/// 「不限」，筛选项可横向滚动；清空筛选只需点回「不限」。
class DiscoverFilterBar extends StatelessWidget {
  const DiscoverFilterBar({
    super.key,
    required this.year,
    required this.onYearChanged,
    required this.genre,
    required this.onGenreChanged,
  });

  final TmdbDiscoverYear year;
  final ValueChanged<TmdbDiscoverYear> onYearChanged;
  final TmdbDiscoverGenre genre;
  final ValueChanged<TmdbDiscoverGenre> onGenreChanged;

  String _yearLabel(AppStrings s, TmdbDiscoverYear value) {
    final String? numeric = value.year?.toString();
    if (numeric != null) return numeric;
    return s.id(value.labelKey);
  }

  @override
  Widget build(BuildContext context) {
    final AppStrings s = AppStrings.of(context);
    final ColorScheme colors = context.colorScheme;
    final TextStyle labelStyle = AppTextStyle.caption1
        .of(context)
        .copyWith(color: colors.onSurfaceVariant);

    Widget group({
      required Key key,
      required String labelKey,
      required Widget chips,
    }) {
      return Column(
        key: key,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(s.id(labelKey), style: labelStyle),
          const SizedBox(height: ExpressiveTokens.space1),
          Semantics(
            label: s.id(labelKey),
            container: true,
            explicitChildNodes: true,
            child: chips,
          ),
        ],
      );
    }

    return Padding(
      key: const ValueKey<String>('discover-filter-bar'),
      padding: const EdgeInsets.fromLTRB(
        ExpressiveTokens.space4,
        ExpressiveTokens.space1,
        ExpressiveTokens.space3,
        ExpressiveTokens.space2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          group(
            key: const ValueKey<String>('discover-year-filter'),
            labelKey: 'discover.filterYearLabel',
            chips: ExpressiveChipGroup<TmdbDiscoverYear>(
              values: TmdbDiscoverYear.values,
              labelOf: (TmdbDiscoverYear value) => _yearLabel(s, value),
              selected: <TmdbDiscoverYear>{year},
              onChanged: (Set<TmdbDiscoverYear> next) {
                if (next.isEmpty) return;
                final TmdbDiscoverYear picked = next.first;
                if (picked != year) onYearChanged(picked);
              },
              mode: ExpressiveChipGroupMode.single,
              role: ExpressiveChipRole.filter,
            ),
          ),
          const SizedBox(height: ExpressiveTokens.space2),
          group(
            key: const ValueKey<String>('discover-genre-filter'),
            labelKey: 'discover.filterGenreLabel',
            chips: ExpressiveChipGroup<TmdbDiscoverGenre>(
              values: TmdbDiscoverGenre.values,
              labelOf: (TmdbDiscoverGenre value) => s.id(value.labelKey),
              selected: <TmdbDiscoverGenre>{genre},
              onChanged: (Set<TmdbDiscoverGenre> next) {
                if (next.isEmpty) return;
                final TmdbDiscoverGenre picked = next.first;
                if (picked != genre) onGenreChanged(picked);
              },
              mode: ExpressiveChipGroupMode.single,
              role: ExpressiveChipRole.filter,
            ),
          ),
        ],
      ),
    );
  }
}

/// 就地搜索输入。清空与提交都留在当前页，不跳转到独立搜索路由。
class DiscoverSearchBar extends StatelessWidget {
  const DiscoverSearchBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;

  OutlineInputBorder _border(Color color, double width) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppCorner.full),
    borderSide: BorderSide(color: color, width: width),
  );

  @override
  Widget build(BuildContext context) {
    final AppStrings s = AppStrings.of(context);
    final ColorScheme colors = context.colorScheme;
    return MaterialGlass(
      borderRadius: BorderRadius.circular(AppCorner.full),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: controller,
        builder: (BuildContext context, TextEditingValue value, Widget? _) {
          final bool hasText = value.text.isNotEmpty;
          return TextField(
            key: const ValueKey<String>('discover-search-field'),
            controller: controller,
            focusNode: focusNode,
            maxLines: 1,
            textInputAction: TextInputAction.search,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            style: AppTextStyle.body.of(context),
            decoration: InputDecoration(
              hintText: s.id('discover.searchHint'),
              filled: false,
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              prefixIcon: ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: GlyphIcon(
                    AppGlyphs.search,
                    size: 20,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 48,
                minHeight: 48,
              ),
              suffixIcon: hasText
                  ? Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: ExpressiveIconButton(
                        key: const ValueKey<String>('discover-search-clear'),
                        icon: const GlyphIcon(AppGlyphs.close, size: 18),
                        label: s.id('discover.searchClear'),
                        tooltip: s.id('discover.searchClear'),
                        visualSize: 32,
                        onPressed: onClear,
                      ),
                    )
                  : null,
              border: _border(Colors.transparent, 0),
              enabledBorder: _border(Colors.transparent, 0),
              focusedBorder: _border(colors.primary, 2),
            ),
          );
        },
      ),
    );
  }
}

/// 发现候选网格。按可用宽度决定栏数，不读取设备型号或固定 dp 设备尺寸。
class DiscoverCandidateGrid extends StatelessWidget {
  const DiscoverCandidateGrid({
    super.key,
    required this.cards,
    required this.onOpen,
    this.onLongPress,
  });

  final List<TmdbCard> cards;
  final ValueChanged<TmdbCard> onOpen;
  final void Function(BuildContext cardContext, TmdbCard card)? onLongPress;

  @override
  Widget build(BuildContext context) {
    if (cards.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final ({int columns, double cardWidth}) layout = _candidateGridLayout(
          constraints.maxWidth,
        );
        final double cardWidth = layout.cardWidth;
        if (!cardWidth.isFinite || cardWidth < 72) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: ExpressiveTokens.space4,
          ),
          child: Wrap(
            spacing: ExpressiveTokens.space3,
            runSpacing: ExpressiveTokens.space4,
            children: <Widget>[
              for (final TmdbCard card in cards)
                SizedBox(
                  width: cardWidth,
                  child: _DiscoverCandidateCard(
                    card: card,
                    onOpen: onOpen,
                    onLongPress: onLongPress,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// 候选和搜索共用的加载占位，不朗读无意义的占位节点。
class DiscoverCandidateSkeletonGrid extends StatelessWidget {
  const DiscoverCandidateSkeletonGrid({super.key, this.count = 8});

  final int count;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final ({int columns, double cardWidth}) layout = _candidateGridLayout(
          constraints.maxWidth,
        );
        final double cardWidth = layout.cardWidth;
        if (!cardWidth.isFinite || cardWidth < 72) {
          return const SizedBox.shrink();
        }
        return ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: ExpressiveTokens.space4,
            ),
            child: Wrap(
              spacing: ExpressiveTokens.space3,
              runSpacing: ExpressiveTokens.space4,
              children: <Widget>[
                for (int i = 0; i < count; i++)
                  SizedBox(
                    width: cardWidth,
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        AspectRatio(
                          aspectRatio: 2 / 3,
                          child: ExpressiveSkeleton(
                            width: double.infinity,
                            height: double.infinity,
                            radius: ExpressiveTokens.cornerMd,
                          ),
                        ),
                        SizedBox(height: ExpressiveTokens.space2),
                        ExpressiveSkeleton(width: 88, height: 12),
                        SizedBox(height: ExpressiveTokens.space1),
                        ExpressiveSkeleton(width: 56, height: 10),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 单行说明，用于搜索引导、仅元数据说明与部分栏目降级。
class DiscoverNotice extends StatelessWidget {
  const DiscoverNotice(this.text, {super.key, this.error = false});

  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = context.colorScheme;
    final Color foreground = error
        ? colors.onErrorContainer
        : colors.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: ExpressiveTokens.space5,
        vertical: ExpressiveTokens.space2,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: GlyphIcon(
              error ? AppGlyphs.warning : AppGlyphs.info,
              size: 16,
              color: foreground,
            ),
          ),
          const SizedBox(width: ExpressiveTokens.space2),
          Expanded(
            child: Text(
              text,
              style: AppTextStyle.caption1
                  .of(context)
                  .copyWith(color: foreground),
            ),
          ),
        ],
      ),
    );
  }
}

({int columns, double cardWidth}) _candidateGridLayout(double width) {
  final double contentWidth = math.max(0, width - ExpressiveTokens.space4 * 2);
  final int columns = contentWidth >= 1100
      ? 6
      : contentWidth >= 820
      ? 5
      : contentWidth >= 520
      ? 4
      : contentWidth >= 300
      ? 3
      : 2;
  final double cardWidth =
      (contentWidth - ExpressiveTokens.space3 * (columns - 1)) / columns;
  return (columns: columns, cardWidth: cardWidth);
}

class _DiscoverCandidateCard extends StatelessWidget {
  const _DiscoverCandidateCard({
    required this.card,
    required this.onOpen,
    this.onLongPress,
  });

  final TmdbCard card;
  final ValueChanged<TmdbCard> onOpen;
  final void Function(BuildContext cardContext, TmdbCard card)? onLongPress;

  @override
  Widget build(BuildContext context) {
    final AppStrings s = AppStrings.of(context);
    final ColorScheme colors = context.colorScheme;
    final String kindLabel = s.id(
      card.kind == 'tv' ? 'discover.scopeTv' : 'discover.scopeMovie',
    );
    final String semanticLabel = <String>[
      card.title,
      kindLabel,
      if (card.year.trim().isNotEmpty) card.year.trim(),
      if (card.voteAverage > 0) 'TMDB ${card.voteAverage.toStringAsFixed(1)}',
    ].join(' · ');
    return MotionPressable(
      restRadius: ExpressiveTokens.cornerMd,
      semanticLabel: semanticLabel,
      onTap: () => onOpen(card),
      onLongPress: onLongPress == null
          ? null
          : () => onLongPress!(context, card),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ClipRRect(
              borderRadius: AppRadius.md,
              child: AspectRatio(
                aspectRatio: 2 / 3,
                child: card.posterUrl.isEmpty
                    ? ColoredBox(color: colors.surfaceContainerHighest)
                    : TmdbPicture.network(
                        card.posterUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            ColoredBox(color: colors.surfaceContainerHighest),
                      ),
              ),
            ),
            const SizedBox(height: ExpressiveTokens.space2),
            Text(
              card.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.caption1.of(context, emphasized: true),
            ),
            const SizedBox(height: ExpressiveTokens.space1),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              runSpacing: 2,
              children: <Widget>[
                if (card.year.trim().isNotEmpty)
                  Text(
                    card.year.trim(),
                    style: AppTextStyle.caption2
                        .of(context)
                        .copyWith(color: colors.onSurfaceVariant),
                  ),
                if (card.voteAverage > 0)
                  RatingBadgeRow(
                    values: <RatingValue>[RatingValue.tmdb(card.voteAverage)],
                    fontSize: 10.5,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
