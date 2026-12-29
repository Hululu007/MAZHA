import 'package:flutter/foundation.dart';
import 'package:m3_catvod/catvod/aggregate_models.dart';
import 'package:m3_catvod/catvod/aggregate_search_coordinator.dart';

/// 搜索结果的媒体类型筛选。
///
/// 站源返回的 `type_name` 没有统一枚举，因此按 [typeBucketOf] 的同一套
/// 归类做筛选；[all] 不读取类型，[other] 覆盖无法归类的条目。
enum SearchScope {
  all('all', 'search.all'),
  movie('movie', 'search.scopeMovie'),
  tv('tv', 'search.scopeTv'),
  anime('anime', 'search.scopeAnime'),
  variety('variety', 'search.scopeVariety'),
  other('other', 'search.scopeOther');

  const SearchScope(this.value, this.labelKey);

  final String value;
  final String labelKey;

  bool matches(String typeName) {
    if (this == SearchScope.all) {
      return true;
    }
    final String bucket = typeBucketOf(typeName);
    if (this == SearchScope.other) {
      return bucket == 'unknown';
    }
    return bucket == value;
  }

  static SearchScope fromValue(String? value) {
    for (final SearchScope scope in values) {
      if (scope.value == value) {
        return scope;
      }
    }
    return SearchScope.all;
  }
}

/// 本地年份筛选：按 Lumora SearchFilters 的年代语义，十年一档，1990 前归入 older。
enum SearchYearFilter {
  any('any', 'search.yearAny'),
  y2020s('2020s', 'search.year2020s'),
  y2010s('2010s', 'search.year2010s'),
  y2000s('2000s', 'search.year2000s'),
  y1990s('1990s', 'search.year1990s'),
  older('older', 'search.yearOlder');

  const SearchYearFilter(this.value, this.labelKey);

  final String value;
  final String labelKey;

  bool get isActive => this != SearchYearFilter.any;

  static SearchYearFilter fromValue(String? value) {
    for (final SearchYearFilter filter in values) {
      if (filter.value == value) return filter;
    }
    return SearchYearFilter.any;
  }
}

/// 结果排序。relevance 保持聚合源的返回顺序（稳定排序）。
enum SearchSort {
  relevance('relevance', 'search.sortRelevance'),
  title('title', 'search.sortTitle'),
  newest('newest', 'search.sortYear'),
  sources('sources', 'search.sortSources');

  const SearchSort(this.value, this.labelKey);

  final String value;
  final String labelKey;

  static SearchSort fromValue(String? value) {
    for (final SearchSort sort in values) {
      if (sort.value == value) return sort;
    }
    return SearchSort.relevance;
  }
}

@immutable
class SearchGenreOption {
  const SearchGenreOption({required this.label, required this.count});

  final String label;
  final int count;
}

/// Search 的本地筛选/排序纯函数（不依赖 UI，便于单测）。
class SearchResultFilters {
  SearchResultFilters._();

  static final RegExp _yearPattern = RegExp(r'(?<!\d)(\d{4})(?!\d)');

  /// 从 vod_year / 标题年份里取一个可信的首个 4 位年份（1870..2199）。
  static int? yearOf(String raw) {
    final String text = raw.trim();
    if (text.isEmpty) return null;
    final RegExpMatch? match = _yearPattern.firstMatch(text);
    final int? year = match == null ? null : int.tryParse(match.group(1)!);
    if (year == null || year < 1870 || year > 2199) return null;
    return year;
  }

  static SearchYearFilter? yearBucketOf(String raw) {
    final int? year = yearOf(raw);
    if (year == null) return null;
    if (year >= 2020) return SearchYearFilter.y2020s;
    if (year >= 2010) return SearchYearFilter.y2010s;
    if (year >= 2000) return SearchYearFilter.y2000s;
    if (year >= 1990) return SearchYearFilter.y1990s;
    return SearchYearFilter.older;
  }

  static const Map<String, List<String>> _genreAliases = <String, List<String>>{
    '动作': <String>['动作', 'action'],
    '喜剧': <String>['喜剧', 'comedy'],
    '爱情': <String>['爱情', '恋爱', 'romance'],
    '科幻': <String>['科幻', 'sci-fi', 'science fiction', 'scifi'],
    '恐怖': <String>['恐怖', 'horror'],
    '悬疑': <String>['悬疑', '推理', 'mystery', 'suspense'],
    '惊悚': <String>['惊悚', 'thriller'],
    '剧情': <String>['剧情', 'drama'],
    '动画': <String>['动画', '动漫', '番剧', 'anime', 'animation'],
    '犯罪': <String>['犯罪', 'crime'],
    '战争': <String>['战争', 'war'],
    '奇幻': <String>['奇幻', 'fantasy'],
    '冒险': <String>['冒险', 'adventure'],
    '武侠': <String>['武侠', '功夫', 'martial'],
    '古装': <String>['古装', 'costume', 'period'],
    '家庭': <String>['家庭', 'family'],
    '儿童': <String>['儿童', 'kids', 'children'],
    '灾难': <String>['灾难', 'disaster'],
    '传记': <String>['传记', 'biography'],
    '历史': <String>['历史', 'history'],
    '音乐': <String>['音乐', 'music'],
    '纪录': <String>['纪录', '记录', 'documentary', 'doc'],
    '歌舞': <String>['歌舞', 'musical'],
    '真人秀': <String>['真人秀', '综艺', 'variety', 'reality'],
    '脱口秀': <String>['脱口秀', 'talk show'],
    '短剧': <String>['短剧', 'short'],
  };

  /// 从 typeName 和 vodTag 里提取可确认的类型；未知类型返回空，筛选开启时
  /// 不把未知当作匹配项（与 Lumora SearchFilters 一致）。
  static List<String> genresOf(AggregateHit hit) {
    final String text = '${hit.vod.typeName} ${hit.vod.vodTag}'.toLowerCase();
    if (text.trim().isEmpty) return const <String>[];
    final List<String> found = <String>[];
    for (final MapEntry<String, List<String>> entry in _genreAliases.entries) {
      if (entry.value.any((alias) => text.contains(alias))) {
        found.add(entry.key);
      }
    }
    return found;
  }

  static bool matches(
    AggregateHit hit, {
    SearchYearFilter year = SearchYearFilter.any,
    String? genre,
  }) {
    if (year.isActive) {
      final SearchYearFilter? bucket = yearBucketOf(hit.vod.vodYear);
      if (bucket != year) return false;
    }
    if (genre != null && genre.isNotEmpty) {
      if (!genresOf(hit).contains(genre)) return false;
    }
    return true;
  }

  static List<AggregateHit> apply(
    List<AggregateHit> hits, {
    SearchYearFilter year = SearchYearFilter.any,
    String? genre,
  }) {
    if (!year.isActive && (genre == null || genre.isEmpty)) return hits;
    return hits
        .where((hit) => matches(hit, year: year, genre: genre))
        .toList(growable: false);
  }

  /// 当前结果集中出现过的类型及计数，按数量降序、名称排序。
  static List<SearchGenreOption> genreOptions(List<AggregateHit> hits) {
    final Map<String, int> counts = <String, int>{};
    for (final AggregateHit hit in hits) {
      for (final String genre in genresOf(hit).toSet()) {
        counts.update(genre, (value) => value + 1, ifAbsent: () => 1);
      }
    }
    final List<SearchGenreOption> options = counts.entries
        .map((entry) => SearchGenreOption(label: entry.key, count: entry.value))
        .toList();
    options.sort((a, b) {
      final int byCount = b.count.compareTo(a.count);
      return byCount != 0 ? byCount : a.label.compareTo(b.label);
    });
    return options;
  }

  static List<SearchGroup> sortGroups(
    List<SearchGroup> groups,
    SearchSort sort,
  ) {
    final List<SearchGroup> result = [...groups];
    if (sort == SearchSort.relevance) return result;
    result.sort((a, b) {
      int compare;
      switch (sort) {
        case SearchSort.title:
          compare = a.title.toLowerCase().compareTo(b.title.toLowerCase());
          break;
        case SearchSort.newest:
          final int? ay = yearOf(a.year);
          final int? by = yearOf(b.year);
          if (ay == null && by == null) {
            compare = 0;
          } else if (ay == null) {
            compare = 1;
          } else if (by == null) {
            compare = -1;
          } else {
            compare = by.compareTo(ay);
          }
          break;
        case SearchSort.sources:
          compare = b.sourceCount.compareTo(a.sourceCount);
          break;
        case SearchSort.relevance:
          compare = 0;
          break;
      }
      if (compare != 0) return compare;
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });
    return result;
  }

  static List<AggregateHit> sortHits(List<AggregateHit> hits, SearchSort sort) {
    final List<AggregateHit> result = [...hits];
    if (sort == SearchSort.relevance || sort == SearchSort.sources) {
      return result;
    }
    result.sort((a, b) {
      int compare;
      if (sort == SearchSort.title) {
        compare = a.vod.vodName.toLowerCase().compareTo(
          b.vod.vodName.toLowerCase(),
        );
      } else {
        final int? ay = yearOf(a.vod.vodYear);
        final int? by = yearOf(b.vod.vodYear);
        if (ay == null && by == null) {
          compare = 0;
        } else if (ay == null) {
          compare = 1;
        } else if (by == null) {
          compare = -1;
        } else {
          compare = by.compareTo(ay);
        }
      }
      if (compare != 0) return compare;
      return a.vod.vodName.toLowerCase().compareTo(b.vod.vodName.toLowerCase());
    });
    return result;
  }
}
