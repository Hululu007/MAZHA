import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:m3_catvod/metadata/tmdb_card.dart';
import 'package:m3_catvod/metadata/tmdb_client.dart';
import 'package:m3_catvod/metadata/tmdb_diag.dart';
import 'package:m3_catvod/metadata/tmdb_discover_filter.dart';
import 'package:m3_catvod/providers/tmdb_image_providers.dart';
import 'package:m3_catvod/providers/tmdb_providers.dart';

class _EmptyDiscoverClient extends TmdbClient {
  _EmptyDiscoverClient(this.feed) : super(apiKey: 'test');

  final TmdbFeed<TmdbCard> feed;

  @override
  Future<TmdbFeed<TmdbCard>> discover({
    required String kind,
    required Map<String, Object?> query,
    int page = 1,
    String sortBy = 'popularity.desc',
  }) async {
    return feed;
  }
}

void main() {
  const TmdbFeed<TmdbCard> failed = TmdbFeed<TmdbCard>(
    items: <TmdbCard>[],
    failure: TmdbFailureKind.network,
    message: 'discover network down',
  );
  const TmdbFeed<TmdbCard> trending = TmdbFeed<TmdbCard>(
    items: <TmdbCard>[
      TmdbCard(id: 7, kind: 'movie', title: 'Fallback Trending'),
    ],
    failure: TmdbFailureKind.ok,
  );

  ProviderContainer containerFor({
    required TmdbFeed<TmdbCard> discoverFeed,
    required Future<TmdbFeed<TmdbCard>> Function(Ref, String) feed,
  }) {
    final ProviderContainer container = ProviderContainer(
      overrides: [
        tmdbImageBaseProvider.overrideWith((Ref ref) async => ''),
        tmdbClientProvider.overrideWithValue(
          _EmptyDiscoverClient(discoverFeed),
        ),
        tmdbFeedProvider.overrideWith(feed),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test(
    'candidate page falls back to the trending feed on an empty discover',
    () async {
      final ProviderContainer container = containerFor(
        discoverFeed: failed,
        feed: (Ref ref, String kind) async => trending,
      );

      final TmdbFeed<TmdbCard> result = await container.read(
        tmdbCandidatePageProvider(
          const TmdbCandidatePageRequest(kind: 'movie', page: 1),
        ).future,
      );

      expect(result.items.single.title, 'Fallback Trending');
      expect(result.failure, TmdbFailureKind.ok);
    },
  );

  test(
    'candidate page keeps the real discover failure when the fallback throws',
    () async {
      final ProviderContainer container = containerFor(
        discoverFeed: failed,
        feed: (Ref ref, String kind) async =>
            throw StateError('worker offline'),
      );

      final TmdbFeed<TmdbCard> result = await container.read(
        tmdbCandidatePageProvider(
          const TmdbCandidatePageRequest(kind: 'movie', page: 1),
        ).future,
      );

      expect(result.items, isEmpty);
      expect(result.failure, TmdbFailureKind.network);
      expect(result.message, 'discover network down');
    },
  );

  test('candidate request maps year and genre to TMDB discover query', () {
    const request = TmdbCandidatePageRequest(
      kind: 'movie',
      page: 1,
      year: TmdbDiscoverYear.y2024,
      genre: TmdbDiscoverGenre.action,
    );
    expect(request.hasFilters, isTrue);
    expect(request.query, <String, Object?>{
      'with_genres': '28',
      'primary_release_year': 2024,
    });

    const series = TmdbCandidatePageRequest(
      kind: 'tv',
      page: 1,
      year: TmdbDiscoverYear.older,
      genre: TmdbDiscoverGenre.scifi,
    );
    expect(series.query, <String, Object?>{
      'with_genres': '10765',
      'first_air_date.lte': '2019-12-31',
    });
    expect(
      const TmdbCandidatePageRequest(kind: 'all', page: 1).hasFilters,
      isFalse,
    );
    expect(const TmdbCandidatePageRequest(kind: 'all', page: 1).query, isEmpty);
    expect(
      const TmdbCandidatePageRequest(
        kind: 'movie',
        page: 1,
        year: TmdbDiscoverYear.y2024,
      ),
      const TmdbCandidatePageRequest(
        kind: 'movie',
        page: 1,
        year: TmdbDiscoverYear.y2024,
      ),
    );
  });

  test(
    'filtered candidate feed skips the unfiltered trending fallback',
    () async {
      bool fallbackCalled = false;
      final ProviderContainer container = containerFor(
        discoverFeed: const TmdbFeed<TmdbCard>(
          items: <TmdbCard>[],
          failure: TmdbFailureKind.ok,
        ),
        feed: (Ref ref, String kind) async {
          fallbackCalled = true;
          return trending;
        },
      );

      final TmdbFeed<TmdbCard> result = await container.read(
        tmdbCandidatePageProvider(
          const TmdbCandidatePageRequest(
            kind: 'movie',
            page: 1,
            year: TmdbDiscoverYear.y2024,
            genre: TmdbDiscoverGenre.comedy,
          ),
        ).future,
      );

      expect(fallbackCalled, isFalse);
      expect(result.items, isEmpty);
    },
  );
}
