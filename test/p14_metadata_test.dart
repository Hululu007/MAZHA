import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/metadata/tmdb_card.dart';
import 'package:m3_catvod/metadata/tmdb_client.dart';
import 'package:m3_catvod/metadata/tmdb_diag.dart';
import 'package:m3_catvod/metadata/tmdb_ranking.dart';

class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter(this.body);

  final Map<String, Object?> body;
  final List<Uri> calls = <Uri>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls.add(options.uri);
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

TmdbClient _client(
  _RecordingAdapter adapter, {
  String language = 'en-US',
  String region = 'US',
  String imageLanguage = 'en',
}) {
  final Dio dio = Dio(BaseOptions(baseUrl: 'https://api.themoviedb.org/3'));
  dio.httpClientAdapter = adapter;
  return TmdbClient(
    apiKey: 'test-key',
    language: language,
    region: region,
    imageLanguage: imageLanguage,
    dio: dio,
  );
}

String _date(DateTime value) {
  String two(int part) => part.toString().padLeft(2, '0');
  return '${value.year}-${two(value.month)}-${two(value.day)}';
}

TmdbCard _card(
  int id, {
  String kind = 'movie',
  String title = 'Title',
  double average = 0,
  int votes = 0,
  double popularity = 0,
  String date = '',
}) {
  return TmdbCard(
    id: id,
    kind: kind,
    title: title,
    voteAverage: average,
    voteCount: votes,
    popularity: popularity,
    releaseDate: date,
  );
}

void main() {
  group('TmdbCard 与 TmdbFeed 模型', () {
    test('解析评分票数、热度、日期与原语言', () {
      final TmdbCard movie = TmdbCard.fromJson(<String, Object?>{
        'id': 42,
        'title': 'Dune',
        'release_date': '2024-03-01',
        'vote_average': 8.3,
        'vote_count': 1200,
        'popularity': 321.5,
        'original_language': ' en ',
        'poster_path': '/dune.jpg',
      }, 'movie');
      expect(movie.id, 42);
      expect(movie.year, '2024');
      expect(movie.releaseDate, '2024-03-01');
      expect(movie.voteAverage, 8.3);
      expect(movie.voteCount, 1200);
      expect(movie.popularity, 321.5);
      expect(movie.originalLanguage, 'en');

      final TmdbCard show = TmdbCard.fromJson(<String, Object?>{
        'id': 7,
        'name': 'Severance',
        'first_air_date': '2022-02-18',
      }, 'tv');
      expect(show.title, 'Severance');
      expect(show.year, '2022');
      expect(show.releaseDate, '2022-02-18');
      expect(show.voteCount, 0);
      expect(show.popularity, 0);
    });

    test('TmdbFeed.hasMore 仅在总页数大于当前页时为真', () {
      const TmdbFeed<int> more = TmdbFeed<int>(
        items: <int>[1],
        page: 2,
        totalPages: 3,
        totalResults: 60,
      );
      const TmdbFeed<int> last = TmdbFeed<int>(
        items: <int>[1],
        page: 3,
        totalPages: 3,
        totalResults: 60,
      );
      const TmdbFeed<int> unknown = TmdbFeed<int>.empty();
      expect(more.hasMore, isTrue);
      expect(last.hasMore, isFalse);
      expect(unknown.hasMore, isFalse);
    });
  });

  group('TMDB 候选排序与去重', () {
    final DateTime now = DateTime(2026, 12, 28);

    test('新近度按 180 天半衰期衰减，缺失与未来日期安全处理', () {
      expect(tmdbRecency('', now), 0);
      expect(tmdbRecency('not-a-date', now), 0);
      expect(tmdbRecency(_date(now), now), 1);
      expect(tmdbRecency(_date(now.add(const Duration(days: 90))), now), 1);
      expect(
        tmdbRecency(_date(now.subtract(const Duration(days: 180))), now),
        closeTo(0.5, 1e-9),
      );
      expect(
        tmdbRecency(_date(now.subtract(const Duration(days: 90))), now),
        closeTo(math.sqrt(0.5), 1e-9),
      );
    });

    test('贝叶斯加权评分让低票高分向先验收缩，并叠加新鲜度与热度', () {
      final TmdbCard oneVote = _card(1, average: 10, votes: 1);
      final double lowVoteExpected =
          (10 + kTmdbRatingPrior * kTmdbRatingPriorVotes) /
          (1 + kTmdbRatingPriorVotes) /
          10;
      expect(
        tmdbCandidateScore(oneVote, popularityCeiling: 0, now: now),
        closeTo(lowVoteExpected, 1e-9),
      );

      final TmdbCard hit = _card(
        2,
        average: 8,
        votes: 1000,
        date: _date(now),
        popularity: 99,
      );
      final double weighted =
          (8 * 1000 + kTmdbRatingPrior * kTmdbRatingPriorVotes) /
          (1000 + kTmdbRatingPriorVotes);
      final double expected =
          weighted / 10 + kTmdbRecencyBonus + kTmdbPopularityBonus;
      expect(
        tmdbCandidateScore(hit, popularityCeiling: math.log(100), now: now),
        closeTo(expected, 1e-9),
      );
    });

    test('评分降序、去重、过滤非法条目，同分按类型与 id 稳定排序', () {
      final TmdbCard better = _card(
        10,
        average: 9,
        votes: 1000,
        date: _date(now),
      );
      final TmdbCard worse = _card(11, average: 0, votes: 1000);

      final TmdbCard movie4 = _card(4, title: 'Original');
      final TmdbCard tv2 = _card(2, kind: 'tv', title: 'TV2');
      final TmdbCard movie1 = _card(1, title: 'Movie1');
      final TmdbCard tv3 = _card(3, kind: 'tv', title: 'TV3');
      final TmdbCard duplicate = _card(4, title: 'Duplicate');

      final List<TmdbCard> ranked = rankTmdbCandidates(<TmdbCard>[
        worse,
        better,
        tv2,
        movie4,
        duplicate,
        _card(0, title: 'Invalid id'),
        _card(5, title: '   '),
        movie1,
        tv3,
      ], now: now);
      expect(ranked.map((TmdbCard c) => c.id).toList(), <int>[
        10,
        1,
        4,
        2,
        3,
        11,
      ]);
      expect(ranked[2].title, 'Original');

      final List<TmdbCard> limited = rankTmdbCandidates(
        <TmdbCard>[tv2, movie4, movie1],
        now: now,
        limit: 2,
      );
      expect(limited.map((TmdbCard c) => c.id).toList(), <int>[1, 4]);
      expect(
        rankTmdbCandidates(<TmdbCard>[movie1], now: now, limit: 0),
        isEmpty,
      );
    });

    test('候选 deck 只追加新作品，绝不重排既有卡片', () {
      final TmdbCardDeck deck = TmdbCardDeck(maxItems: 3);
      final TmdbCard a = _card(1, title: 'A');
      final TmdbCard b = _card(2, title: 'B');
      final TmdbCard c = _card(3, title: 'C');
      final TmdbCard d = _card(4, title: 'D');

      expect(deck.addPage(<TmdbCard>[a, b, a]), 2);
      expect(deck.items.map((TmdbCard card) => card.title).toList(), <String>[
        'A',
        'B',
      ]);
      expect(deck.addPage(<TmdbCard>[b, c]), 1);
      expect(deck.items.map((TmdbCard card) => card.title).toList(), <String>[
        'A',
        'B',
        'C',
      ]);
      expect(deck.isFull, isTrue);
      expect(deck.addPage(<TmdbCard>[d]), 0);
      expect(deck.items.map((TmdbCard card) => card.id).toList(), <int>[
        1,
        2,
        3,
      ]);
      expect(() => deck.items.add(d), throwsUnsupportedError);

      deck.clear();
      expect(deck.isEmpty, isTrue);
      expect(deck.addPage(<TmdbCard>[d]), 1);
      expect(deck.items.single.id, 4);
    });

    test('电影与剧集交替合并且去重，遵守 limit', () {
      final TmdbCard m1 = _card(1, title: 'M1');
      final TmdbCard m2 = _card(2, title: 'M2');
      final TmdbCard m3 = _card(3, title: 'M3');
      final TmdbCard t1 = _card(1, kind: 'tv', title: 'T1');
      final TmdbCard t2 = _card(2, kind: 'tv', title: 'T2');

      final List<TmdbCard> merged = interleaveTmdbCandidates(
        <TmdbCard>[m1, m2, m3],
        <TmdbCard>[t1, t2, t1],
      );
      expect(merged.map((TmdbCard c) => c.title).toList(), <String>[
        'M1',
        'T1',
        'M2',
        'T2',
        'M3',
      ]);
      expect(
        interleaveTmdbCandidates(
          <TmdbCard>[m1, m2, m3],
          <TmdbCard>[t1, t2, t1],
          limit: 3,
        ).map((TmdbCard c) => c.title).toList(),
        <String>['M1', 'T1', 'M2'],
      );
      expect(
        interleaveTmdbCandidates(<TmdbCard>[m1], <TmdbCard>[t1], limit: 0),
        isEmpty,
      );
    });
  });

  group('TMDB 请求与缓存的语言/地区隔离', () {
    test('搜索缓存键区分关键词、语言、地区与图片语言', () {
      String key({
        List<String> keywords = const <String>['dune', '沙丘'],
        String language = 'zh-CN',
        String region = 'CN',
        String imageLanguage = 'zh',
      }) {
        return tmdbSearchCacheKey(
          keywords: keywords,
          language: language,
          region: region,
          imageLanguage: imageLanguage,
        );
      }

      final String base = key();
      expect(base, key());
      expect(base, isNot(key(keywords: <String>['dune'])));
      expect(base, isNot(key(language: 'en-US')));
      expect(base, isNot(key(region: 'HK')));
      expect(base, isNot(key(imageLanguage: 'en')));
      expect(base, isNot(key(keywords: <String>['dune 沙丘'])));
    });

    test('discover 发送 language/region 与分页参数，不强制英语过滤', () async {
      final _RecordingAdapter adapter = _RecordingAdapter(<String, Object?>{
        'page': 2,
        'total_pages': 5,
        'total_results': 123,
        'results': <Object?>[
          <String, Object?>{
            'id': 11,
            'name': 'Dune: Prophecy',
            'first_air_date': '2024-11-17',
            'vote_average': 8.1,
            'vote_count': 900,
            'popularity': 250.5,
            'original_language': 'en',
            'overview': ' Spice ',
          },
        ],
      });
      final TmdbClient client = _client(
        adapter,
        language: 'zh-CN',
        region: 'CN',
        imageLanguage: 'zh',
      );

      final TmdbFeed<TmdbCard> feed = await client.discover(
        kind: 'tv',
        query: <String, Object?>{'with_genres': 16},
        page: 2,
        sortBy: 'vote_average.desc',
      );
      final Uri uri = adapter.calls.single;
      expect(uri.path, endsWith('/discover/tv'));
      expect(uri.queryParameters['language'], 'zh-CN');
      expect(uri.queryParameters['region'], 'CN');
      expect(uri.queryParameters['sort_by'], 'vote_average.desc');
      expect(uri.queryParameters['page'], '2');
      expect(uri.queryParameters['with_genres'], '16');
      expect(
        uri.queryParameters.containsKey('with_original_language'),
        isFalse,
      );

      expect(feed.failure, TmdbFailureKind.ok);
      expect(feed.page, 2);
      expect(feed.totalPages, 5);
      expect(feed.totalResults, 123);
      expect(feed.hasMore, isTrue);
      expect(feed.items, hasLength(1));
      final TmdbCard card = feed.items.single;
      expect(card.kind, 'tv');
      expect(card.title, 'Dune: Prophecy');
      expect(card.year, '2024');
      expect(card.releaseDate, '2024-11-17');
      expect(card.voteCount, 900);
      expect(card.popularity, 250.5);
      expect(card.originalLanguage, 'en');
      expect(card.overview, 'Spice');

      await client.discover(
        kind: 'movie',
        query: <String, Object?>{
          'region': 'HK',
          'with_original_language': 'zh',
        },
      );
      final Uri overridden = adapter.calls.last;
      expect(overridden.path, endsWith('/discover/movie'));
      expect(overridden.queryParameters['region'], 'HK');
      expect(overridden.queryParameters['with_original_language'], 'zh');
    });

    test('searchFeed 发送 region，解析分页元数据并只保留影视条目', () async {
      final _RecordingAdapter adapter = _RecordingAdapter(<String, Object?>{
        'page': 3,
        'total_pages': 4,
        'total_results': 50,
        'results': <Object?>[
          <String, Object?>{'media_type': 'person', 'id': 1, 'name': 'Actor'},
          <String, Object?>{
            'media_type': 'movie',
            'id': 2,
            'title': 'Film',
            'release_date': '2024-03-01',
            'vote_count': 88,
            'popularity': 12.5,
            'original_language': 'fr',
          },
          <String, Object?>{
            'media_type': 'tv',
            'id': 3,
            'name': 'Show',
            'first_air_date': '2023-02-01',
          },
          <String, Object?>{'id': 4, 'title': 'No type'},
        ],
      });
      final TmdbClient client = _client(
        adapter,
        language: 'zh-CN',
        region: 'CN',
        imageLanguage: 'zh',
      );

      final TmdbFeed<TmdbCard> feed = await client.searchFeed(
        query: '  dune  ',
        kind: 'all',
        page: 3,
      );
      final Uri uri = adapter.calls.single;
      expect(uri.path, endsWith('/search/multi'));
      expect(uri.queryParameters['query'], 'dune');
      expect(uri.queryParameters['language'], 'zh-CN');
      expect(uri.queryParameters['region'], 'CN');
      expect(uri.queryParameters['include_adult'], 'false');
      expect(uri.queryParameters['page'], '3');
      expect(
        uri.queryParameters.containsKey('with_original_language'),
        isFalse,
      );

      expect(feed.failure, TmdbFailureKind.ok);
      expect(feed.page, 3);
      expect(feed.totalPages, 4);
      expect(feed.totalResults, 50);
      expect(feed.hasMore, isTrue);
      expect(feed.items.map((TmdbCard card) => card.kind).toList(), <String>[
        'movie',
        'tv',
      ]);
      final TmdbCard movie = feed.items.first;
      expect(movie.id, 2);
      expect(movie.voteCount, 88);
      expect(movie.popularity, 12.5);
      expect(movie.originalLanguage, 'fr');
      expect(feed.items.last.releaseDate, '2023-02-01');
    });
  });
}
