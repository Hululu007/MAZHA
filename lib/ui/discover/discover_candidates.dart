import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:m3_catvod/l10n/app_strings.dart';
import 'package:m3_catvod/metadata/tmdb_card.dart';
import 'package:m3_catvod/metadata/tmdb_diag.dart';
import 'package:m3_catvod/metadata/tmdb_discover_filter.dart';
import 'package:m3_catvod/metadata/tmdb_ranking.dart';
import 'package:m3_catvod/providers/app_providers.dart';
import 'package:m3_catvod/providers/tmdb_providers.dart';
import 'package:m3_catvod/ui/context.dart';
import 'package:m3_catvod/ui/discover/discover_explorer.dart';
import 'package:m3_catvod/ui/expressive/expressive_buttons.dart';
import 'package:m3_catvod/ui/expressive/expressive_loading.dart';
import 'package:m3_catvod/ui/expressive/expressive_state.dart';
import 'package:m3_catvod/ui/expressive/expressive_tokens.dart';
import 'package:m3_catvod/ui/icons/app_glyphs.dart';
import 'package:m3_catvod/ui/icons/glyph_icon.dart';
import 'package:m3_catvod/ui/typography.dart';

/// 发现候选（P14-F）：按语言/地区重建分页、评分排序与去重。
///
/// 初始页自动加载；后续页只在用户点「加载更多」时追加。加载失败保留
/// 已显示卡片，只把失败状态放在页脚；同一作品不会跨页重复，旧卡片不会
/// 因新页分数变化而被重排。
class DiscoverCandidateSection extends ConsumerStatefulWidget {
  const DiscoverCandidateSection({
    super.key,
    required this.scope,
    required this.onOpen,
    this.onLongPress,
    this.year = TmdbDiscoverYear.any,
    this.genre = TmdbDiscoverGenre.any,
  });

  final DiscoverScope scope;
  final ValueChanged<TmdbCard> onOpen;
  final void Function(BuildContext cardContext, TmdbCard card)? onLongPress;
  final TmdbDiscoverYear year;
  final TmdbDiscoverGenre genre;

  @override
  ConsumerState<DiscoverCandidateSection> createState() =>
      _DiscoverCandidateSectionState();
}

class _DiscoverCandidateSectionState
    extends ConsumerState<DiscoverCandidateSection> {
  final TmdbCardDeck _deck = TmdbCardDeck();
  int _generation = 0;
  int _nextPage = 1;
  bool _hasMore = true;
  bool _paginationKnown = false;
  bool _loading = true;
  bool _loadingMore = false;
  bool _failed = false;
  bool _partialFailure = false;
  TmdbFailureKind? _failure;
  String _failureMessage = '';

  List<String> get _kinds => widget.scope == DiscoverScope.all
      ? const <String>['movie', 'tv']
      : <String>[widget.scope.tmdbKind];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _reset();
    });
  }

  @override
  void didUpdateWidget(covariant DiscoverCandidateSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scope != widget.scope ||
        oldWidget.year != widget.year ||
        oldWidget.genre != widget.genre) {
      _reset();
    }
  }

  TmdbCandidatePageRequest _request(String kind, int page) {
    return TmdbCandidatePageRequest(
      kind: kind,
      page: page,
      year: widget.year,
      genre: widget.genre,
    );
  }

  void _invalidatePage(int page) {
    for (final String kind in _kinds) {
      ref.invalidate(tmdbCandidatePageProvider(_request(kind, page)));
    }
  }

  void _reset() {
    final int generation = ++_generation;
    _deck.clear();
    _nextPage = 1;
    _hasMore = true;
    _paginationKnown = false;
    _loading = true;
    _loadingMore = false;
    _failed = false;
    _partialFailure = false;
    _failure = null;
    _failureMessage = '';
    if (mounted) setState(() {});
    unawaited(_fetch(1, append: false, generation: generation));
  }

  Future<void> _fetch(
    int page, {
    required bool append,
    required int generation,
  }) async {
    if (mounted) {
      setState(() {
        if (append) {
          _loadingMore = true;
        } else {
          _loading = true;
        }
        _failed = false;
        _failure = null;
        _failureMessage = '';
      });
    }
    final List<String> kinds = _kinds;
    final List<TmdbFeed<TmdbCard>> results;
    try {
      results = await Future.wait<TmdbFeed<TmdbCard>>(
        kinds.map(
          (String kind) =>
              ref.read(tmdbCandidatePageProvider(_request(kind, page)).future),
        ),
      );
    } on Object {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        _failed = true;
        _failure = TmdbFailureKind.unknown;
        _failureMessage = '';
      });
      return;
    }
    if (!mounted || generation != _generation) return;

    TmdbFeed<TmdbCard>? hardFailure;
    for (final TmdbFeed<TmdbCard> feed in results) {
      if (feed.failure != null &&
          feed.failure != TmdbFailureKind.ok &&
          feed.failure != TmdbFailureKind.match) {
        hardFailure = feed;
        break;
      }
    }
    final List<TmdbFeed<TmdbCard>> usable = results
        .where((TmdbFeed<TmdbCard> feed) => !identical(feed, hardFailure))
        .toList(growable: false);
    final bool usableHasItems = usable.any(
      (TmdbFeed<TmdbCard> feed) => feed.items.isNotEmpty,
    );
    if (hardFailure != null && !usableHasItems) {
      setState(() {
        _loading = false;
        _loadingMore = false;
        _failed = true;
        _failure = hardFailure!.failure;
        _failureMessage = hardFailure.message;
        _partialFailure = false;
      });
      return;
    }

    final DateTime clock = DateTime.now();
    final List<TmdbCard> newCards;
    if (kinds.length == 1) {
      newCards = rankTmdbCandidates(results.first.items, now: clock);
    } else {
      List<TmdbCard> movies = const <TmdbCard>[];
      List<TmdbCard> tv = const <TmdbCard>[];
      for (int i = 0; i < results.length; i++) {
        final TmdbFeed<TmdbCard> feed = results[i];
        if (identical(feed, hardFailure)) continue;
        final List<TmdbCard> ranked = rankTmdbCandidates(
          feed.items,
          now: clock,
        );
        if (kinds[i] == 'movie') {
          movies = ranked;
        } else {
          tv = ranked;
        }
      }
      newCards = interleaveTmdbCandidates(movies, tv);
    }

    _deck.addPage(newCards);
    final List<TmdbFeed<TmdbCard>> paginated = usable;
    _nextPage = page + 1;
    _hasMore =
        !_deck.isFull &&
        paginated.any(
          (TmdbFeed<TmdbCard> feed) => feed.hasMore && feed.items.isNotEmpty,
        );
    _paginationKnown =
        _deck.isFull ||
        (hardFailure == null &&
            paginated.every((TmdbFeed<TmdbCard> feed) => feed.totalPages > 0));

    TmdbFailureKind? displayFailure;
    String displayMessage = '';
    if (_deck.isEmpty) {
      for (final TmdbFeed<TmdbCard> feed in results) {
        if (feed.failure != null && feed.failure != TmdbFailureKind.ok) {
          displayFailure = feed.failure;
          displayMessage = feed.message;
          break;
        }
      }
      displayFailure ??= TmdbFailureKind.match;
    }

    setState(() {
      _loading = false;
      _loadingMore = false;
      _failed = false;
      _partialFailure = hardFailure != null;
      _failure = displayFailure;
      _failureMessage = displayMessage;
    });
  }

  void _loadMore() {
    if (_loading || _loadingMore || _failed || !_hasMore) return;
    unawaited(_fetch(_nextPage, append: true, generation: _generation));
  }

  void _retry() {
    if (_loading || _loadingMore) return;
    if (_deck.isEmpty) {
      _invalidatePage(1);
      _reset();
      return;
    }
    _invalidatePage(_nextPage);
    unawaited(_fetch(_nextPage, append: true, generation: _generation));
  }

  String _reason(AppStrings strings) {
    final String detail = _failureMessage.trim();
    final Map<String, String> args = <String, String>{
      'suffix': detail.isEmpty ? '' : ' · $detail',
    };
    switch (_failure) {
      case TmdbFailureKind.notConfigured:
        return strings.id('discover.tmdbNoCredentials');
      case TmdbFailureKind.auth:
        return strings.idf('discover.tmdbAuthFail', args);
      case TmdbFailureKind.network:
        return strings.idf('discover.tmdbNetworkFail', args);
      case TmdbFailureKind.http:
        return strings.idf('discover.tmdbHttpFail', args);
      case TmdbFailureKind.parse:
        return strings.idf('discover.tmdbParseFail', args);
      case TmdbFailureKind.match:
        return strings.id('discover.tmdbZeroMatch');
      case TmdbFailureKind.ok:
      case null:
        return strings.id('discover.tmdbNoData');
      case TmdbFailureKind.ui:
      case TmdbFailureKind.unknown:
        return strings.idf('discover.tmdbRequestFail', args);
    }
  }

  Widget _emptyState(BuildContext context, AppStrings strings) {
    final ColorScheme colors = context.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: ExpressiveTokens.space2),
      child: ExpressiveEmptyState(
        leading: GlyphIcon(
          AppGlyphs.warning,
          size: 26,
          color: colors.onSurfaceVariant,
        ),
        title: strings.id('discover.candidatesTitle'),
        description: _reason(strings),
        action: ExpressiveButton(
          label: strings.id('discover.retry'),
          onPressed: _retry,
          variant: ExpressiveButtonVariant.tonal,
          icon: const GlyphIcon(AppGlyphs.refresh, size: 16),
        ),
      ),
    );
  }

  Widget _footer(BuildContext context, AppStrings strings) {
    final ColorScheme colors = context.colorScheme;
    if (_loadingMore) {
      return Padding(
        key: const ValueKey<String>('discover-candidates-loading-more'),
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            ExpressiveInlineLoading(
              size: 18,
              semanticsLabel: strings.id('discover.loadingMore'),
            ),
            const SizedBox(width: ExpressiveTokens.space2),
            Text(
              strings.id('discover.loadingMore'),
              style: AppTextStyle.footnote
                  .of(context)
                  .copyWith(color: colors.onSurfaceVariant),
            ),
          ],
        ),
      );
    }
    if (_failed) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Column(
          children: <Widget>[
            Text(
              _reason(strings),
              textAlign: TextAlign.center,
              style: AppTextStyle.footnote
                  .of(context)
                  .copyWith(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: ExpressiveTokens.space2),
            ExpressiveButton(
              key: const ValueKey<String>('discover-candidates-retry'),
              label: strings.id('discover.retry'),
              onPressed: _retry,
              variant: ExpressiveButtonVariant.tonal,
              size: ExpressiveButtonSize.small,
              icon: const GlyphIcon(AppGlyphs.refresh, size: 16),
            ),
          ],
        ),
      );
    }
    if (_hasMore) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Center(
          child: ExpressiveButton(
            key: const ValueKey<String>('discover-candidates-load-more'),
            label: strings.id('discover.loadMore'),
            onPressed: _loadMore,
            variant: ExpressiveButtonVariant.tonal,
            size: ExpressiveButtonSize.small,
            icon: const GlyphIcon(AppGlyphs.arrowDown, size: 16),
          ),
        ),
      );
    }
    if (_paginationKnown) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
        child: Center(
          child: Text(
            strings.id('discover.candidatesEnd'),
            style: AppTextStyle.footnote
                .of(context)
                .copyWith(color: colors.onSurfaceVariant),
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final AppStrings strings = AppStrings.of(context);
    ref.listen<AppearanceSettings>(appearanceProvider, (
      AppearanceSettings? previous,
      AppearanceSettings next,
    ) {
      if (previous == null) return;
      if (previous.language != next.language ||
          previous.region != next.region) {
        _reset();
      }
    });

    Widget content;
    if (_deck.isEmpty) {
      if (_loading) {
        content = const DiscoverCandidateSkeletonGrid(count: 8);
      } else {
        content = _emptyState(context, strings);
      }
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (_partialFailure)
            DiscoverNotice(
              strings.id('discover.partialUnavailable'),
              error: true,
            ),
          DiscoverCandidateGrid(
            cards: _deck.items,
            onOpen: widget.onOpen,
            onLongPress: widget.onLongPress,
          ),
          _footer(context, strings),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                strings.id('discover.candidatesTitle'),
                style: AppTextStyle.title2.of(context, emphasized: true),
              ),
              const SizedBox(height: ExpressiveTokens.space1),
              Text(
                strings.id('discover.candidatesSubtitle'),
                style: AppTextStyle.caption1
                    .of(context)
                    .copyWith(color: context.colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        content,
      ],
    );
  }
}
