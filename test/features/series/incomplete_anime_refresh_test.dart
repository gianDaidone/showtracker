import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:showtracker/core/database/app_database.dart';
import 'package:showtracker/core/database/database_provider.dart';
import 'package:showtracker/core/riverpod_utils.dart';
import 'package:showtracker/features/series/data/anilist_service.dart';
import 'package:showtracker/features/series/data/models/anilist_media.dart';
import 'package:showtracker/features/series/data/models/normalized_anime_season.dart';
import 'package:showtracker/features/series/data/tmdb_service.dart';
import 'package:showtracker/features/series/data/yuna_service.dart';
import 'package:showtracker/features/series/providers/series_providers.dart';

/// Il vero servizio restituisce [] sia senza mapping sia quando è giù.
class _Yuna extends YunaService {
  List<int> ids = [];

  @override
  Future<List<int>> getAniListIds(int tmdbId) async => ids;
}

/// Un refresh a metà non deve sostituire la numerazione cour già salvata:
/// i progressi dell'utente sono registrati su quei numeri.
void main() {
  const episodes = {1: 25, 2: 12, 3: 12};
  late AppDatabase db;
  late ProviderContainer container;
  late AniListService anilist;
  late http.Client tmdbClient;
  late _Yuna yuna;
  late List<Map<String, Object?>> tmdbSeasons;
  late List<Object?> requestedIds;
  late List<Object?> searches;
  late http.Response Function(int id) onMedia;
  late http.Response Function(String title) onSearch;
  late http.Response Function(int season) onSeason;

  Map<String, Object?> media(int id) => {
        'id': id,
        'status': 'FINISHED',
        'format': 'TV',
        'episodes': episodes[id],
        'season': 'SPRING',
        'seasonYear': 2010 + id,
        'startDate': {'year': 2010 + id, 'month': 4, 'day': 1},
      };
  http.Response json(Object body, [int status = 200]) =>
      http.Response(jsonEncode(body), status);
  http.Response found(int id) => json({
        'data': {'Media': media(id)}
      });
  http.Response page(List<int> ids) => json({
        'data': {
          'Page': {
            'media': [for (final id in ids) media(id)]
          }
        }
      });
  // Forma reale della risposta AniList per un ID che non esiste.
  http.Response missing() => json({
        'errors': [
          {'message': 'Not Found.', 'status': 404}
        ],
        'data': {'Media': null}
      }, 404);

  NormalizedAnimeSeason cour(int number, {int tmdbSeason = 1}) =>
      NormalizedAnimeSeason(
        seasonNumber: number,
        tmdbSeasonNumber: tmdbSeason,
        anilistId: number,
        episodeCount: episodes[number]!,
        status: 'FINISHED',
        streamingEpisodes: const [],
      );

  Future<void> saveExpired(
      List<NormalizedAnimeSeason> cours, List<int> yunaIds) async {
    await db.animeCacheDao.saveAnimeSeasons(100, cours);
    await db.animeCacheDao.saveYunaIds(100, yunaIds);
    await db.animeCacheDao.expireAnimeCacheForShow(100);
  }

  List<(int, int, int)>? shape(List<NormalizedAnimeSeason>? cours) =>
      cours?.map((c) => (c.seasonNumber, c.anilistId, c.episodeCount)).toList();
  Future<List<(int, int, int)>?> load() async =>
      shape(await container.readFuture(animeDataProvider(100).future));
  Future<List<(int, int, int)>?> stored() async =>
      shape(await db.animeCacheDao.getStaleAnimeSeasons(100));

  const complete = [(1, 1, 25), (2, 2, 12), (3, 3, 12)];

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    yuna = _Yuna()..ids = [1, 2, 3];
    requestedIds = [];
    searches = [];
    onMedia = found;
    onSearch = (_) => page([]);
    tmdbSeasons = [
      {'season_number': 1, 'episode_count': 49, 'air_date': '2011-04-01'},
    ];
    anilist = AniListService(client: MockClient((request) async {
      final variables = (jsonDecode(request.body) as Map)['variables'] as Map;
      if (variables.containsKey('search')) {
        searches.add(variables['search']);
        return onSearch(variables['search'] as String);
      }
      requestedIds.add(variables['id']);
      return onMedia(variables['id'] as int);
    }));
    onSeason = (_) => http.Response('', 404);
    tmdbClient = MockClient((request) async {
      final segments = request.url.pathSegments;
      if (segments.contains('season')) {
        return onSeason(int.parse(segments[segments.indexOf('season') + 1]));
      }
      return json({
        'id': 100,
        'name': 'Anime',
        'first_air_date': '2011-04-01',
        'genres': [
          {'name': 'Animation'}
        ],
        'origin_country': ['JP'],
        'seasons': tmdbSeasons,
      });
    });
    container = ProviderContainer(retry: noProviderRetry, overrides: [
      databaseProvider.overrideWithValue(db),
      tmdbServiceProvider.overrideWithValue(TmdbService(tmdbClient)),
      anilistServiceProvider.overrideWithValue(anilist),
      yunaServiceProvider.overrideWithValue(yuna),
    ]);
  });

  tearDown(() async {
    container.dispose();
    anilist.dispose();
    tmdbClient.close();
    await db.close();
  });

  final failures = <String, http.Response Function()>{
    'HTTP 500': () => http.Response('', 500),
    'rete assente': () => throw http.ClientException('offline'),
    'errore GraphQL con HTTP 200': () => json({
          'errors': [
            {'message': 'Internal Server Error', 'status': 500}
          ],
          'data': {'Media': null}
        }),
    'JSON illeggibile': () => http.Response('<html>', 200),
  };
  for (final MapEntry(key: name, value: fail) in failures.entries) {
    test('$name su un solo cour conserva la copia completa', () async {
      await saveExpired([cour(1), cour(2), cour(3)], [1, 2, 3]);
      onMedia = (id) => id == 1 ? fail() : found(id);

      expect(await load(), complete);
      expect(await stored(), complete);
      // Resta scaduta: il prossimo accesso ritenta.
      expect(await db.animeCacheDao.getFreshAnimeSeasons(100), isNull);
    });
  }

  test('primo caricamento a metà non salva una numerazione provvisoria',
      () async {
    onMedia = (id) => id == 1 ? http.Response('', 500) : found(id);

    expect(await load(), isNull);
    expect(await stored(), isNull);
  });

  test('un ID AniList inesistente non blocca gli altri cour', () async {
    await saveExpired([cour(1), cour(2), cour(3)], [1, 2, 3]);
    yuna.ids = [1, 2, 3, 4];
    onMedia = (id) => id == 4 ? missing() : found(id);

    expect(await load(), complete);
    expect(await db.animeCacheDao.getFreshAnimeSeasons(100), hasLength(3));
  });

  test('Yuna giù usa il mapping scaduto invece della ricerca per titolo',
      () async {
    await saveExpired([cour(1), cour(2), cour(3)], [1, 2, 3]);
    yuna.ids = [];
    onSearch = (_) => page([1]);

    expect(await load(), complete);
    expect(await stored(), complete);
    expect(requestedIds, [1, 2, 3]);
    expect(searches, isEmpty);
    // Il mapping resta scaduto: Yuna verrà interpellata di nuovo.
    expect(await db.animeCacheDao.getYunaIds(100), isNull);
  });

  test('senza mapping salvato Yuna giù ripiega ancora sul titolo', () async {
    tmdbSeasons = [
      {'season_number': 1, 'episode_count': 25, 'air_date': '2011-04-01'},
    ];
    yuna.ids = [];
    onSearch = (_) => page([1]);

    expect(await load(), [(1, 1, 25)]);
    expect(searches, ['Anime']);
  });

  group('episodi da più stagioni TMDB', () {
    http.Response season(int number) => json({
          'season_number': number,
          'episodes': [
            for (var e = 1; e <= 2; e++)
              {'episode_number': e, 'name': 'Episodio $e'}
          ],
        });

    setUp(() => db.animeCacheDao.saveAnimeSeasons(100, [
          for (var n = 1; n <= 3; n++)
            NormalizedAnimeSeason(
              seasonNumber: n,
              tmdbSeasonNumber: n,
              anilistId: n,
              episodeCount: 2,
              status: 'FINISHED',
              // I titoli AniList sono numerati in modo assoluto.
              streamingEpisodes: [
                for (var e = 2 * n - 1; e <= 2 * n; e++)
                  AniListStreamingEpisode(title: 'Episode $e - Titolo $e'),
              ],
            ),
        ]));

    Future<List<(String, int?)>> show(int number) async => [
          for (final e in (await container.readFuture(
                  seasonDetailProvider(showId: 100, seasonNumber: number)
                      .future))
              .episodes!)
            (e.name, e.absoluteEpisodeNumber)
        ];
    Future<List<(String, int?)>> saved(int number) async => [
          for (final e
              in await db.cacheDao.getSeasonEpisodesIgnoringTtl(100, number))
            (e.name, e.absoluteEpisodeNumber)
        ];

    test('se una fallisce le successive si vedono ma non si salvano', () async {
      onSeason = (n) => n == 2 ? http.Response('', 500) : season(n);

      expect(await show(1), [('Titolo 1', 1), ('Titolo 2', 2)]);
      expect(await show(3), [('Episodio 1', null), ('Episodio 2', null)]);
      expect(await saved(1), [('Titolo 1', 1), ('Titolo 2', 2)]);
      expect(await saved(2), isEmpty);
      expect(await saved(3), isEmpty);

      // Tornata la rete si completa da sola.
      onSeason = season;
      await container.pump(); // Schermata chiusa e riaperta.
      expect(await show(3), [('Titolo 5', 5), ('Titolo 6', 6)]);
      expect(await saved(3), [('Titolo 5', 5), ('Titolo 6', 6)]);
    });

    test('una stagione inesistente su TMDB non blocca il salvataggio',
        () async {
      onSeason = (n) => n == 3 ? http.Response('', 404) : season(n);

      expect(await show(2), [('Titolo 3', 3), ('Titolo 4', 4)]);
      expect(await saved(2), [('Titolo 3', 3), ('Titolo 4', 4)]);
      expect(await saved(3), isEmpty);
    });
  });

  group('stagione trovata solo per titolo', () {
    setUp(() {
      yuna.ids = [1];
      tmdbSeasons = [
        {'season_number': 1, 'episode_count': 25, 'air_date': '2011-04-01'},
        {'season_number': 2, 'episode_count': 24, 'air_date': '2012-04-01'},
      ];
      onSearch = (_) => http.Response('', 500);
    });

    test('ricerca fallita non la riporta a segnaposto', () async {
      await saveExpired([cour(1), cour(2, tmdbSeason: 2)], [1]);

      expect(await load(), [(1, 1, 25), (2, 2, 12)]);
      expect(await stored(), [(1, 1, 25), (2, 2, 12)]);
      expect(await db.animeCacheDao.getFreshAnimeSeasons(100), isNull);
    });

    test('ricerca fallita senza una copia migliore tiene il segnaposto',
        () async {
      expect(await load(), [(1, 1, 25), (2, -1, 24)]);
    });
  });
}
