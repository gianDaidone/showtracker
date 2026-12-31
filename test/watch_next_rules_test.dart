import 'package:flutter_test/flutter_test.dart';
import 'package:showtracker/core/database/app_database.dart';
import 'package:showtracker/features/series/data/models/anilist_media.dart';
import 'package:showtracker/features/series/data/models/normalized_anime_season.dart';
import 'package:showtracker/features/series/data/models/tmdb_episode.dart';
import 'package:showtracker/features/series/data/models/tmdb_show_detail.dart';
import 'package:showtracker/features/series/data/watch_next_rules.dart';

TrackedShow _show({
  int? nextEpisodeSeason,
  int? nextEpisodeNumber,
  DateTime? nextEpisodeAirDate,
  bool isAnime = false,
}) =>
    TrackedShow(
      id: 1,
      tmdbId: 100,
      title: 'Serie',
      status: MediaStatus.watching,
      isAnime: isAnime,
      addedAt: DateTime(2026, 1, 1),
      totalEpisodes: 10,
      tmdbStatus: 'Returning Series',
      nextEpisodeSeason: nextEpisodeSeason,
      nextEpisodeNumber: nextEpisodeNumber,
      nextEpisodeAirDate: nextEpisodeAirDate,
    );

CachedEpisode _cached(int season, int episode, String? airDate) =>
    CachedEpisode(
      id: season * 1000 + episode,
      tmdbShowId: 100,
      seasonNumber: season,
      episodeNumber: episode,
      name: 'Ep $episode',
      airDate: airDate,
      cachedAt: DateTime.now(),
    );

void main() {
  group('simultaneousUpcomingEpisodes', () {
    const date = '2030-08-10';
    const next = TmdbNextEpisode(
      seasonNumber: 1,
      episodeNumber: 2,
      name: 'Episodio 2',
      airDate: '${date}T09:00:00',
    );

    test('raggruppa per giorno TMDB e mantiene l’orario del puntatore', () {
      final matches = simultaneousUpcomingEpisodes(
        next: next,
        preciseAirTime: null,
        episodes: const [
          TmdbEpisode(episodeNumber: 4, name: 'Quarto', airDate: date),
          TmdbEpisode(episodeNumber: 1, name: 'Precedente', airDate: date),
          TmdbEpisode(episodeNumber: 3, name: 'Terzo', airDate: date),
          TmdbEpisode(episodeNumber: 2, name: 'Puntatore', airDate: date),
          TmdbEpisode(
              episodeNumber: 5, name: 'Altro giorno', airDate: '2030-08-11'),
          TmdbEpisode(episodeNumber: 6, name: 'Senza data'),
        ],
      );
      expect(matches.map((episode) => episode.episodeNumber), [3, 4]);
      expect(matches.map((episode) => episode.airingAt),
          everyElement(DateTime(2030, 8, 10, 9)));
    });

    test('con un orario preciso accetta solo lo stesso istante', () {
      final at = DateTime(2030, 8, 10, 17, 53);
      final matches = simultaneousUpcomingEpisodes(
        next: next,
        preciseAirTime: at,
        episodes: [
          TmdbEpisode(
              episodeNumber: 3, name: 'Contemporaneo', airingAt: at.toUtc()),
          const TmdbEpisode(episodeNumber: 4, name: 'Solo data', airDate: date),
          TmdbEpisode(
            episodeNumber: 5,
            name: 'Stesso giorno, ora diversa',
            airingAt: at.add(const Duration(hours: 1)),
          ),
        ],
      );
      expect(matches.map((episode) => episode.episodeNumber), [3]);
    });
  });

  final now = DateTime.now();
  final yesterday = now.subtract(const Duration(days: 1));
  final nextWeek = now.add(const Duration(days: 7));
  String d(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

  group('computeNextToWatch', () {
    test('parte dal primo episodio se non ha visto nulla', () {
      expect(computeNextToWatch({}, {1: 10}), (1, 1));
    });

    test('avanza nella stessa stagione', () {
      expect(
          computeNextToWatch({
            1: {1, 2, 3}
          }, {
            1: 10
          }),
          (1, 4));
    });

    test('passa alla stagione successiva a fine stagione', () {
      expect(
        computeNextToWatch({
          1: {1, 2}
        }, {
          1: 2,
          2: 12
        }),
        (2, 1),
      );
    });

    test('non salta la stagione quando il totale è ignoto (anime in onda)', () {
      // episodeCount 0 = "non lo sappiamo", non "stagione vuota".
      expect(
          computeNextToWatch({
            1: {1, 2}
          }, {
            1: 0
          }),
          (1, 3));
    });
  });

  group('resolveHasAired', () {
    test('cached midnight verdict cannot override future stored airing time',
        () {
      expect(
          resolveHasAired(
            show: _show(
                nextEpisodeSeason: 1,
                nextEpisodeNumber: 1,
                nextEpisodeAirDate: DateTime(2050, 1, 2, 9)),
            dbSeasonCounts: {1: 12},
            season: 1,
            episode: 1,
            airedPerTmdb: true,
            now: DateTime(2050, 1, 2, 8),
          ),
          isFalse);
    });

    test('TMDB dice che il prossimo episodio non è ancora uscito', () {
      // Il caso del bug: il puntatore in DB è rimasto sull'episodio appena
      // visto (5), quindi da solo il DB direbbe "esiste, mostralo". La data di
      // messa in onda dell'episodio 6 chiude la questione.
      final show = _show(
        nextEpisodeSeason: 1,
        nextEpisodeNumber: 5,
        nextEpisodeAirDate: yesterday,
      );
      final cached = [_cached(1, 6, d(nextWeek))];

      expect(
        resolveHasAired(
          show: show,
          dbSeasonCounts: {1: 10},
          season: 1,
          episode: 6,
          airedPerTmdb: airedPerCachedEpisodes(cached, 6),
        ),
        isFalse,
      );
    });

    test('episodio già uscito secondo TMDB', () {
      expect(
        resolveHasAired(
          show: _show(),
          dbSeasonCounts: {1: 10},
          season: 1,
          episode: 6,
          airedPerTmdb:
              airedPerCachedEpisodes([_cached(1, 6, d(yesterday))], 6),
        ),
        isTrue,
      );
    });

    test('AniList vince su TMDB quando TMDB è in ritardo', () {
      final anime = [
        NormalizedAnimeSeason(
          seasonNumber: 1,
          tmdbSeasonNumber: 1,
          anilistId: 1,
          episodeCount: 12,
          status: 'RELEASING',
          nextAiringEpisode: AniListNextAiring(
            episode: 7,
            airingAt: nextWeek.millisecondsSinceEpoch ~/ 1000,
            timeUntilAiring: 0,
          ),
          streamingEpisodes: const [],
        ),
      ];

      // AniList sa che il 6 è uscito, anche se TMDB non lo ha ancora pubblicato.
      expect(
        resolveHasAired(
          show: _show(isAnime: true),
          dbSeasonCounts: {1: 12},
          season: 1,
          episode: 6,
          animeSeasonsData: anime,
          airedPerTmdb: null,
        ),
        isTrue,
      );

      // E che il 7 no.
      expect(
        resolveHasAired(
          show: _show(isAnime: true),
          dbSeasonCounts: {1: 12},
          season: 1,
          episode: 7,
          animeSeasonsData: anime,
          airedPerTmdb: null,
        ),
        isFalse,
      );
    });

    test('senza dati remoti si affida al puntatore salvato in locale', () {
      // Nessuna cache episodi: l'episodio successivo coincide col puntatore in
      // DB, la cui data è nel futuro → non ancora uscito.
      expect(
        resolveHasAired(
          show: _show(
            nextEpisodeSeason: 1,
            nextEpisodeNumber: 6,
            nextEpisodeAirDate: nextWeek,
          ),
          dbSeasonCounts: {1: 10},
          season: 1,
          episode: 6,
        ),
        isFalse,
      );

      // Oltre il numero di episodi noti la stagione non ha altro da offrire.
      expect(
        resolveHasAired(
          show: _show(),
          dbSeasonCounts: {1: 10},
          season: 1,
          episode: 11,
        ),
        isFalse,
      );
    });
  });

  test('cour successivo con totale ignoto resta raggiungibile', () {
    const upcoming = NormalizedAnimeSeason(
      seasonNumber: 2,
      tmdbSeasonNumber: 1,
      anilistId: 2,
      episodeCount: 0,
      status: 'RELEASING',
      streamingEpisodes: [],
    );
    expect(
        computeNextToWatch({
          1: {1, 2}
        }, {
          1: 2,
          2: 0
        }, animeSeasonsData: [
          upcoming
        ]),
        (2, 1));
  });

  test(
      'cours conclusi limitano gli episodi disponibili, dati ignoti si astengono',
      () {
    const finished = NormalizedAnimeSeason(
      seasonNumber: 1,
      tmdbSeasonNumber: 1,
      anilistId: 1,
      episodeCount: 2,
      status: 'FINISHED',
      streamingEpisodes: [],
    );
    expect(anilistHasAired([finished], 1, 2), isTrue);
    expect(anilistHasAired([finished], 1, 3), isFalse);
    expect(anilistHasAired([finished], 2, 1), isNull);
  });

  test('puntatore già andato in onda non nasconde episodio offline', () {
    expect(
        resolveHasAired(
            show: _show(
                nextEpisodeSeason: 1,
                nextEpisodeNumber: 6,
                nextEpisodeAirDate: yesterday),
            dbSeasonCounts: {1: 10},
            season: 1,
            episode: 6),
        isTrue);
    expect(
        resolveHasAired(
            show: _show(nextEpisodeSeason: 1, nextEpisodeNumber: 6),
            dbSeasonCounts: {1: 10},
            season: 1,
            episode: 6),
        isFalse); // Un puntatore senza data non prova la messa in onda.
  });

  test('episodio cache senza data non diventa disponibile dai soli totali', () {
    for (final date in [null, '', 'invalid']) {
      final verdict = airedPerCachedEpisodes([_cached(1, 1, date)], 1);
      expect(verdict, isFalse);
      expect(
          resolveHasAired(
              show: _show(),
              dbSeasonCounts: {1: 10},
              season: 1,
              episode: 1,
              airedPerTmdb: verdict),
          isFalse);
    }
    // Missing cache is still unknown and allows the existing offline fallback.
    expect(airedPerCachedEpisodes([], 1), isNull);
    expect(
        resolveHasAired(
            show: _show(),
            dbSeasonCounts: {1: 10},
            season: 1,
            episode: 1,
            airedPerTmdb: airedPerCachedEpisodes([], 1)),
        isTrue);
  });

  test('cache assente si astiene, data mancante nasconde, airingAt prevale',
      () {
    expect(airedPerCachedEpisodes([], 1), isNull);
    expect(airedPerCachedEpisodes([_cached(1, 1, 'invalid')], 1), isFalse);
    expect(airedPerCachedEpisodes([_cached(1, 1, null)], 1), isFalse);
    final episode = CachedEpisode(
        id: 1,
        tmdbShowId: 100,
        seasonNumber: 1,
        episodeNumber: 1,
        name: 'Ep',
        cachedAt: now,
        airDate: d(yesterday),
        airingAt: nextWeek);
    expect(airedPerCachedEpisodes([episode], 1), isFalse);
  });

  test('hasLaterUpcomingAnimeSeason', () {
    final seasons = [
      const NormalizedAnimeSeason(
        seasonNumber: 1,
        tmdbSeasonNumber: 1,
        anilistId: 1,
        episodeCount: 12,
        status: 'FINISHED',
        streamingEpisodes: [],
      ),
      const NormalizedAnimeSeason(
        seasonNumber: 2,
        tmdbSeasonNumber: 1,
        anilistId: 2,
        episodeCount: 0,
        status: 'NOT_YET_RELEASED',
        streamingEpisodes: [],
      ),
    ];
    expect(hasLaterUpcomingAnimeSeason(seasons, 1), isTrue);
    expect(hasLaterUpcomingAnimeSeason(seasons, 2), isFalse);
  });

  group('resto di stagione TMDB non ancora mappato (Black Clover S2)', () {
    // TMDB: 26 episodi in una stagione. AniList: solo i primi 13, conclusi.
    // Il segnaposto è FINISHED come nelle cache salvate prima della correzione.
    NormalizedAnimeSeason cour(int number, int tmdb, int id, int count) =>
        NormalizedAnimeSeason(
          seasonNumber: number,
          tmdbSeasonNumber: tmdb,
          anilistId: id,
          episodeCount: count,
          status: 'FINISHED',
          streamingEpisodes: const [],
        );
    final anime = [
      cour(1, 1, 97940, 170),
      cour(2, 2, 195604, 13),
      cour(3, 2, -1, 13)
    ];
    const counts = {1: 170, 2: 13, 3: 13};

    test('il segnaposto non è un verdetto AniList: decide la data TMDB', () {
      expect(anilistHasAired(anime, 2, 13), isTrue);
      expect(anilistHasAired(anime, 3, 1), isNull);
      for (final (date, aired) in [(nextWeek, false), (yesterday, true)]) {
        expect(
          resolveHasAired(
            show: _show(isAnime: true),
            dbSeasonCounts: counts,
            season: 3,
            episode: 1,
            animeSeasonsData: anime,
            airedPerTmdb: airedPerCachedEpisodes([_cached(3, 1, d(date))], 1),
          ),
          aired,
        );
      }
    });

    test('il giorno di uscita resta futuro fino alle 09:00', () {
      for (final (hour, aired) in [(8, false), (10, true)]) {
        expect(
          resolveHasAired(
            show: _show(
                isAnime: true,
                nextEpisodeSeason: 3,
                nextEpisodeNumber: 1,
                nextEpisodeAirDate: DateTime(2050, 1, 2, 9)),
            dbSeasonCounts: counts,
            season: 3,
            episode: 1,
            animeSeasonsData: anime,
            airedPerTmdb: true,
            now: DateTime(2050, 1, 2, hour),
          ),
          aired,
        );
      }
    });

    int? aired(int episode, String? date, {int season = 2}) =>
        countAiredEpisodesForBacklog(
          show: _show(isAnime: true),
          seasonCounts: counts,
          now: DateTime(2027, 1, 3, 12),
          detail: TmdbShowDetail(
            id: 100,
            name: 'Serie',
            inProduction: true,
            genres: const ['Animation'],
            originCountries: const ['JP'],
            seasons: const [],
            animeSeasonsData: anime,
            nextEpisodeToAir: TmdbNextEpisode(
              seasonNumber: season,
              episodeNumber: episode,
              name: '',
              airDate: date,
            ),
          ),
        );

    test('gli arretrati si fermano al prossimo episodio TMDB', () {
      expect(aired(14, '2027-01-09'), 183);
      expect(aired(15, '2027-01-09'), 184);
      // Puntatore TMDB in ritardo, fermo su un episodio già uscito.
      expect(aired(13, '2026-12-26'), 183);
      expect(aired(14, '2027-01-02'), 184);
      expect(aired(26, '2027-01-02'), 196);
    });
  });

  group('episodeAiredAt', () {
    final airing = DateTime(2026, 12, 27, 15);
    List<NormalizedAnimeSeason> cour(int nextEpisode) => [
          NormalizedAnimeSeason(
            seasonNumber: 1,
            tmdbSeasonNumber: 1,
            anilistId: 7,
            episodeCount: 12,
            status: 'RELEASING',
            nextAiringEpisode: AniListNextAiring(
              episode: nextEpisode,
              airingAt: airing.millisecondsSinceEpoch ~/ 1000,
              timeUntilAiring: 0,
            ),
            streamingEpisodes: const [],
          ),
        ];
    DateTime? at(
      int episode, {
      List<CachedEpisode> cached = const [],
      TrackedShow? show,
      List<NormalizedAnimeSeason>? anime,
    }) =>
        episodeAiredAt(
          show: show ?? _show(),
          season: 1,
          episode: episode,
          cached: cached,
          animeSeasonsData: anime,
        );

    test('preferisce la data in cache, poi il puntatore della serie', () {
      final pointer = _show(
          nextEpisodeSeason: 1,
          nextEpisodeNumber: 3,
          nextEpisodeAirDate: DateTime(2026, 12, 20, 9));
      expect(at(3, cached: [_cached(1, 3, '2026-12-19')], show: pointer),
          DateTime(2026, 12, 19));
      expect(at(3, cached: [_cached(1, 3, null)], show: pointer),
          DateTime(2026, 12, 20, 9));
      expect(at(2, show: pointer), isNull);
    });

    test('anime non ancora su TMDB: data dal calendario AniList', () {
      expect(at(4, anime: cour(4)), airing);
      expect(at(3, anime: cour(4)), airing.subtract(const Duration(days: 7)));
      expect(at(5, anime: cour(4)), isNull);
      expect(at(3), isNull);
    });
  });
}
