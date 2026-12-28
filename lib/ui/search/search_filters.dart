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
