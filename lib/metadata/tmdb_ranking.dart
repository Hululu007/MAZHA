import 'dart:math' as math;

import 'tmdb_card.dart';

/// 贝叶斯平均分的先验评分（与 TMDB 常见加权口径一致）。
const double kTmdbRatingPrior = 6.5;

/// 贝叶斯平均分的先验票数：票数越少，向先验评分收缩得越多。
const int kTmdbRatingPriorVotes = 300;

/// 新近作品加分上限；只影响资料候选的展示顺序。
const double kTmdbRecencyBonus = 0.5;

/// 热度加分上限；按当前候选池的对数热度归一化。
const double kTmdbPopularityBonus = 0.3;

/// 新近度半衰期：180 天前的新片加分为满分的一半。
const double kTmdbRecencyHalfLifeDays = 180;

String tmdbCardKey(TmdbCard card) => '${card.kind}:${card.id}';

/// 加权评分 = 贝叶斯平均分 + 新近度加分 + 热度加分。
///
/// 加权评分先除以 10 归一到 0..1，再加 [kTmdbRecencyBonus] 与
/// [kTmdbPopularityBonus]；这样投票不足的作品不会凭 10 分霸榜。
double tmdbCandidateScore(
  TmdbCard card, {
  required double popularityCeiling,
  required DateTime now,
}) {
  final int votes = card.voteCount < 0 ? 0 : card.voteCount;
  final double average = card.voteAverage.isFinite
      ? card.voteAverage.clamp(0, 10).toDouble()
      : 0;
  final double weighted =
      (average * votes + kTmdbRatingPrior * kTmdbRatingPriorVotes) /
      (votes + kTmdbRatingPriorVotes);
  final double popularityNorm = popularityCeiling <= 0
      ? 0
      : (math.log(1 + math.max(0, card.popularity)) / popularityCeiling).clamp(
          0,
          1,
        );
  return weighted / 10 +
      kTmdbRecencyBonus * tmdbRecency(card.releaseDate, now) +
      kTmdbPopularityBonus * popularityNorm;
}

DateTime? _dateOnly(String raw) {
  final String value = raw.trim();
  if (value.length < 10) return null;
  final DateTime? parsed = DateTime.tryParse(value.substring(0, 10));
  return parsed == null
      ? null
      : DateTime(parsed.year, parsed.month, parsed.day);
}

/// 上映日期到 [now] 的新近度，0..1；未来日期按 1 处理，缺失为 0。
double tmdbRecency(String releaseDate, DateTime now) {
  final DateTime? date = _dateOnly(releaseDate);
  if (date == null) return 0;
  final DateTime today = DateTime(now.year, now.month, now.day);
  final int age = today.difference(date).inDays;
  if (age <= 0) return 1;
  return math.pow(0.5, age / kTmdbRecencyHalfLifeDays).toDouble();
}

double _popularityCeiling(Iterable<TmdbCard> cards) {
  double ceiling = 0;
  for (final TmdbCard card in cards) {
    final double popularity = card.popularity.isFinite
        ? math.max(0, card.popularity)
        : 0;
    ceiling = math.max(ceiling, math.log(1 + popularity));
  }
  return ceiling;
}

/// 对一个候选池做去重、加权评分和稳定排序。
///
/// 平局依次看票数、原始热度、上映日期（新在前）、类型、id；同一作品
/// （`kind:id`）只保留首次出现的卡片。只做展示排序，不改播放源数据。
List<TmdbCard> rankTmdbCandidates(
  Iterable<TmdbCard> cards, {
  DateTime? now,
  int? limit,
}) {
  if (limit != null && limit <= 0) return const <TmdbCard>[];
  final DateTime clock = now ?? DateTime.now();
  final List<TmdbCard> unique = <TmdbCard>[];
  final Set<String> seen = <String>{};
  for (final TmdbCard card in cards) {
    if (card.id <= 0 || card.title.trim().isEmpty) continue;
    if (seen.add(tmdbCardKey(card))) unique.add(card);
  }
  if (unique.isEmpty) return const <TmdbCard>[];
  final double ceiling = _popularityCeiling(unique);
  final List<({TmdbCard card, double score})> scored =
      <({TmdbCard card, double score})>[
        for (final TmdbCard card in unique)
          (
            card: card,
            score: tmdbCandidateScore(
              card,
              popularityCeiling: ceiling,
              now: clock,
            ),
          ),
      ];
  scored.sort((a, b) {
    final int byScore = b.score.compareTo(a.score);
    if (byScore != 0) return byScore;
    final int byVotes = b.card.voteCount.compareTo(a.card.voteCount);
    if (byVotes != 0) return byVotes;
    final int byPopularity = b.card.popularity.compareTo(a.card.popularity);
    if (byPopularity != 0) return byPopularity;
    final int byDate = b.card.releaseDate.compareTo(a.card.releaseDate);
    if (byDate != 0) return byDate;
    final int byKind = a.card.kind.compareTo(b.card.kind);
    if (byKind != 0) return byKind;
    return a.card.id.compareTo(b.card.id);
  });
  final Iterable<TmdbCard> ordered = scored.map(
    (({TmdbCard card, double score}) entry) => entry.card,
  );
  return (limit == null ? ordered : ordered.take(limit)).toList(
    growable: false,
  );
}

/// 发现候选的增量装填器：新页只追加未见作品，绝不重排已有卡片。
class TmdbCardDeck {
  TmdbCardDeck({this.maxItems = 120});

  final int maxItems;
  final List<TmdbCard> _items = <TmdbCard>[];
  final Set<String> _seen = <String>{};

  List<TmdbCard> get items => List<TmdbCard>.unmodifiable(_items);
  int get length => _items.length;
  bool get isEmpty => _items.isEmpty;
  bool get isFull => maxItems <= 0 || _items.length >= maxItems;

  /// 追加一页新作品，返回实际新增数量；重复、空标题、非法 id 会被跳过。
  int addPage(Iterable<TmdbCard> page) {
    int added = 0;
    for (final TmdbCard card in page) {
      if (isFull) break;
      if (card.id <= 0 || card.title.trim().isEmpty) continue;
      if (!_seen.add(tmdbCardKey(card))) continue;
      _items.add(card);
      added++;
    }
    return added;
  }

  void clear() {
    _items.clear();
    _seen.clear();
  }
}

/// 电影与剧集交替合并，避免某一类连续刷屏；同一作品只保留一次。
List<TmdbCard> interleaveTmdbCandidates(
  List<TmdbCard> movies,
  List<TmdbCard> tv, {
  int? limit,
}) {
  if (limit != null && limit <= 0) return const <TmdbCard>[];
  final List<TmdbCard> result = <TmdbCard>[];
  final Set<String> seen = <String>{};
  final int longest = math.max(movies.length, tv.length);
  for (int i = 0; i < longest; i++) {
    for (final List<TmdbCard> source in <List<TmdbCard>>[movies, tv]) {
      if (i >= source.length) continue;
      if (limit != null && result.length >= limit) return result;
      final TmdbCard card = source[i];
      if (card.id <= 0 || card.title.trim().isEmpty) continue;
      if (seen.add(tmdbCardKey(card))) result.add(card);
    }
  }
  return result;
}
