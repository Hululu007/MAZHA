/// 发现候选的年份筛选（P15-FINAL-R1）。
enum TmdbDiscoverYear {
  any(null, false),
  y2026(2026, false),
  y2025(2025, false),
  y2024(2024, false),
  y2023(2023, false),
  y2022(2022, false),
  y2021(2021, false),
  older(null, true);

  const TmdbDiscoverYear(this.year, this.isOlder);

  final int? year;
  final bool isOlder;

  String get labelKey => switch (this) {
    TmdbDiscoverYear.any => 'discover.filterAny',
    TmdbDiscoverYear.older => 'discover.filterOlder',
    _ => '',
  };
}

/// 发现候选的类型筛选，电影与剧集使用各自的 TMDB genre id。
enum TmdbDiscoverGenre {
  any(null, null),
  action('28', '10759'),
  comedy('35', '35'),
  drama('18', '18'),
  scifi('878', '10765'),
  animation('16', '16');

  const TmdbDiscoverGenre(this.movieId, this.tvId);

  final String? movieId;
  final String? tvId;

  String? idFor(String kind) => kind == 'tv' ? tvId : movieId;

  String get labelKey => switch (this) {
    TmdbDiscoverGenre.any => 'discover.filterAny',
    TmdbDiscoverGenre.action => 'discover.genreAction',
    TmdbDiscoverGenre.comedy => 'discover.genreComedy',
    TmdbDiscoverGenre.drama => 'discover.genreDrama',
    TmdbDiscoverGenre.scifi => 'discover.genreScifi',
    TmdbDiscoverGenre.animation => 'discover.genreAnimation',
  };
}
