import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:showtracker/core/database/app_database.dart';
import 'package:showtracker/core/database/database_provider.dart';
import 'package:showtracker/core/riverpod_utils.dart';
import 'package:showtracker/features/series/data/anilist_service.dart';
import 'package:showtracker/features/series/data/models/anilist_media.dart';
import 'package:showtracker/features/series/data/anime_data_merger.dart';
import 'package:showtracker/features/series/data/models/normalized_anime_season.dart';
import 'package:showtracker/features/series/data/models/tmdb_season.dart';
import 'package:showtracker/features/series/data/models/tmdb_show_detail.dart';
import 'package:showtracker/core/services/notification_service.dart';
import 'package:showtracker/features/series/data/tmdb_service.dart';
import 'package:showtracker/features/series/data/yuna_service.dart';
import 'package:showtracker/features/series/providers/series_providers.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class _AniList implements AniListService {
  late AniListMedia media;
  int requests = 0;
  final List<List<int>> requestedIds = [];
  bool offline = false;
  List<AniListMedia> searchResults = [];
  final List<String> searches = [];

  @override
  Future<List<AniListMedia>> fetchBatch(List<int> ids) async {
    requests++;
    requestedIds.add(List.of(ids));
    if (offline) throw StateError('AniList offline');
    return [media];
  }

  @override
  Future<AniListMedia?> fetchById(int id) async =>
      (await fetchBatch([id])).firstOrNull;

  @override
  Future<List<AniListMedia>> searchByTitle(String title) async {
    searches.add(title);
    if (offline) throw StateError('AniList offline');
    return searchResults;
  }

  @override
  void dispose() {}
}

class _Yuna implements YunaService {
  List<int> ids = [200];
  int requests = 0;

  @override
  Future<List<int>> getAniListIds(int tmdbId) async {
    requests++;
    return ids;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  late AppDatabase db;
  late ProviderContainer container;
  late _AniList anilist;
  late _Yuna yuna;
  late http.Client client;
  late List<Uri> tmdbRequests;
  late int showId;
  late DateTime yesterday;
  late DateTime nextWeek;
  late List<MethodCall> notificationCalls;
  bool tmdbOffline = false;
  bool notificationFails = false;
  bool isAnime = true;
  bool staleTmdbPointer = false;
  bool noTmdbPointer = false;
  bool seasonFails = false;
  Completer<void>? tmdbGate;
  Future<void> Function()? onSchedule;

  AniListNextAiring airing(int episode, DateTime date) => AniListNextAiring(
        episode: episode,
        airingAt: date.millisecondsSinceEpoch ~/ 1000,
        timeUntilAiring: 0,
      );

  NormalizedAnimeSeason season({int episode = 8, DateTime? date}) =>
      NormalizedAnimeSeason(
        seasonNumber: 1,
        tmdbSeasonNumber: 1,
        anilistId: 200,
        episodeCount: 12,
        status: 'RELEASING',
        nextAiringEpisode: airing(episode, date ?? yesterday),
        streamingEpisodes: const [],
      );

  Future<void> saveCache({bool fresh = false}) async {
    await db.animeCacheDao.saveAnimeSeasons(100,
        [season(episode: fresh ? 9 : 8, date: fresh ? nextWeek : yesterday)]);
    if (!fresh) await db.animeCacheDao.expireAnimeCacheForShow(100);
    await db.animeCacheDao.saveYunaIds(100, [200]);
  }

  Future<void> markWatchedAndRefresh() async {
    // Stesso percorso della card, senza montare la pagina di dettaglio.
    await db.showsDao.markEpisodeWatched(showId, 1, 8);
    await container
        .read(trackedShowsProvider.notifier)
        .rescheduleNotificationById(100);
  }

  ProviderContainer newContainer() => ProviderContainer(
        retry: noProviderRetry,
        overrides: [
          databaseProvider.overrideWithValue(db),
          tmdbServiceProvider.overrideWithValue(TmdbService(client)),
          anilistServiceProvider.overrideWithValue(anilist),
          yunaServiceProvider.overrideWithValue(yuna),
        ],
      );

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.UTC);
    yesterday = DateTime.now().subtract(const Duration(days: 1));
    nextWeek = DateTime.fromMillisecondsSinceEpoch(
        DateTime.now().add(const Duration(days: 7)).millisecondsSinceEpoch ~/
            1000 *
            1000);
    tmdbOffline = false;
    notificationFails = false;
    isAnime = true;
    staleTmdbPointer = false;
    noTmdbPointer = false;
    seasonFails = false;
    tmdbGate = null;
    onSchedule = null;
    notificationCalls = [];
    tmdbRequests = [];
    yuna = _Yuna();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      notificationCalls.add(call);
      if (notificationFails) throw PlatformException(code: 'permission_denied');
      if (call.method == 'zonedSchedule') await onSchedule?.call();
      return null;
    });

    db = AppDatabase.forTesting(NativeDatabase.memory());
    showId = await db.showsDao.insertShow(TrackedShowsCompanion(
      tmdbId: const Value(100),
      title: const Value('Anime'),
      status: const Value(MediaStatus.watching),
      isAnime: const Value(true),
      addedAt: Value(yesterday),
      totalEpisodes: const Value(12),
      totalSeasons: const Value(1),
      tmdbStatus: const Value('Returning Series'),
      nextEpisodeSeason: const Value(1),
      nextEpisodeNumber: const Value(8),
      nextEpisodeAirDate: Value(yesterday),
    ));
    await db.showsDao.insertSeasons(showId, {1: 12});
    await db.animeCacheDao.saveYunaIds(100, [200]);
    anilist = _AniList()
      ..media = AniListMedia(
        id: 200,
        status: 'RELEASING',
        format: 'TV',
        episodes: 12,
        nextAiringEpisode: airing(9, nextWeek),
        streamingEpisodes: const [],
      );
    client = MockClient((request) async {
      tmdbRequests.add(request.url);
      await tmdbGate?.future;
      if (tmdbOffline) throw StateError('TMDB offline');
      if (seasonFails && request.url.path.contains('/season/')) {
        return http.Response('{}', 500);
      }
      if (request.url.path == '/3/tv/100/season/1') {
        return http.Response(
            jsonEncode({
              'season_number': 1,
              'episodes': [
                {
                  'episode_number': 8,
                  'name': 'Già uscito',
                  'air_date': yesterday.toIso8601String().split('T').first
                },
                {
                  'episode_number': 9,
                  'name': 'Davvero futuro',
                  'air_date': nextWeek.toIso8601String().split('T').first
                },
              ],
            }),
            200);
      }
      expect(request.url.path, '/3/tv/100');
      return http.Response(
          jsonEncode({
            'id': 100,
            'name': 'Anime',
            'status': 'Returning Series',
            'in_production': true,
            'number_of_seasons': 1,
            'number_of_episodes': 12,
            'genres': [
              {'name': isAnime ? 'Animation' : 'Drama'},
            ],
            'origin_country': [isAnime ? 'JP' : 'US'],
            'seasons': [
              {'season_number': 1, 'episode_count': 12},
            ],
            'next_episode_to_air': noTmdbPointer
                ? null
                : {
                    'season_number': 1,
                    'episode_number': staleTmdbPointer ? 8 : 9,
                    'name': 'Il prossimo episodio',
                    'air_date': (staleTmdbPointer ? yesterday : nextWeek)
                        .toIso8601String()
                        .split('T')
                        .first,
                  },
          }),
          200);
    });
    container = newContainer();
  });

  tearDown(() async {
    notificationFails = false;
    await NotificationService.cancelAll();
    container.dispose();
    await db.close();
    client.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('dopo X visto salva Y e aggiorna In Uscita senza aprire il dettaglio',
      () async {
    await saveCache(fresh: true);
    final appeared = Completer<List<UpcomingEpisodeInfo>>();
    container.listen(upcomingEpisodesProvider, (_, next) {
      final items = next.value;
      if (items != null &&
          items.any((i) => i.episode.episodeNumber == 9) &&
          !appeared.isCompleted) {
        appeared.complete(items);
      }
    });
    expect(await container.read(upcomingEpisodesProvider.future), isEmpty);

    await markWatchedAndRefresh();

    final show = (await db.showsDao.getById(showId))!;
    expect(show.nextEpisodeNumber, 9);
    expect(show.nextEpisodeSeason, 1);
    expect(show.nextEpisodeAirDate, nextWeek);
    final items = await appeared.future.timeout(const Duration(seconds: 5));
    expect(items.single.episode.episodeNumber, 9);
    expect(items.single.preciseAirTime, nextWeek);
    expect(anilist.requests, 0);
    expect(notificationCalls.any((c) => c.method == 'zonedSchedule'), isTrue);
  });

  test('ricarica i provider già completati se la cache anime è scaduta',
      () async {
    await db.animeCacheDao.saveAnimeSeasons(100, [season()]);
    container.listen(showDetailProvider(100), (_, __) {});
    container.listen(animeDataProvider(100), (_, __) {});
    final old = await container.read(showDetailProvider(100).future);
    expect(old.animeSeasonsData!.single.nextAiringEpisode!.episode, 8);
    await db.animeCacheDao.expireAnimeCacheForShow(100);
    await db.animeCacheDao.saveYunaIds(100, [200]);

    await markWatchedAndRefresh();

    expect((await db.showsDao.getById(showId))!.nextEpisodeNumber, 9);
    expect(anilist.requests, 1);
    expect(
        (await db.animeCacheDao.getFreshAnimeSeasons(100))!
            .single
            .nextAiringEpisode!
            .episode,
        9);
  });

  test('carica e salva Y anche senza listener della UI', () async {
    await saveCache();

    await markWatchedAndRefresh();

    expect((await db.showsDao.getById(showId))!.nextEpisodeNumber, 9);
    expect(anilist.requests, 1);
    expect(
        (await container.readFuture(upcomingEpisodesProvider.future))
            .single
            .episode
            .episodeNumber,
        9);
  });

  test('fallback anime scaduto non cancella il prossimo episodio già noto',
      () async {
    await saveCache();
    await (db.update(db.trackedShows)..where((t) => t.id.equals(showId))).write(
        TrackedShowsCompanion(
            nextEpisodeNumber: const Value(9),
            nextEpisodeAirDate: Value(nextWeek)));
    anilist.offline = true;

    await markWatchedAndRefresh();

    final show = (await db.showsDao.getById(showId))!;
    expect(show.nextEpisodeNumber, 9);
    expect(show.nextEpisodeAirDate, nextWeek);
    expect(await db.showsDao.getSeasonCounts(showId), {1: 12});
    expect(await db.animeCacheDao.getFreshAnimeSeasons(100), isNull);
    expect(
        (await db.animeCacheDao.getStaleAnimeSeasons(100))!
            .single
            .nextAiringEpisode!
            .episode,
        8);
    expect(await db.showsDao.countWatchedEpisodes(showId), 1);
    expect(notificationCalls, isEmpty);
  });

  test('errore TMDB non annulla il visto né i dati locali', () async {
    await saveCache();
    tmdbOffline = true;

    await markWatchedAndRefresh();

    expect((await db.showsDao.getById(showId))!.nextEpisodeNumber, 8);
    expect(await db.showsDao.countWatchedEpisodes(showId), 1);
    expect(await db.animeCacheDao.getStaleAnimeSeasons(100), isNotEmpty);
  });

  test('anime concluso con cache fresca rimuove il vecchio puntatore',
      () async {
    await db.animeCacheDao.saveAnimeSeasons(100, [
      const NormalizedAnimeSeason(
        seasonNumber: 1,
        tmdbSeasonNumber: 1,
        anilistId: 200,
        episodeCount: 12,
        status: 'FINISHED',
        streamingEpisodes: [],
      ),
    ]);

    await markWatchedAndRefresh();

    final show = (await db.showsDao.getById(showId))!;
    expect(show.nextEpisodeNumber, isNull);
    expect(show.nextEpisodeAirDate, isNull);
    expect(
        await container.readFuture(upcomingEpisodesProvider.future), isEmpty);
    expect(anilist.requests, 0);
  });

  test('cour segnaposto entra In Uscita con il giorno TMDB, senza orario',
      () async {
    // Stagione TMDB: 8 episodi già su AniList, il resto non ancora mappato.
    NormalizedAnimeSeason cour(int number, int id, int count) =>
        NormalizedAnimeSeason(
          seasonNumber: number,
          tmdbSeasonNumber: 1,
          anilistId: id,
          episodeCount: count,
          status: 'FINISHED',
          streamingEpisodes: const [],
        );
    await db.animeCacheDao
        .saveAnimeSeasons(100, [cour(1, 200, 8), cour(2, -1, 4)]);
    await db.cacheDao.saveSeasonEpisodes([
      for (var i = 0; i < 4; i++)
        CachedEpisodesCompanion(
          tmdbShowId: const Value(100),
          seasonNumber: const Value(2),
          episodeNumber: Value(i + 1),
          name: Value('Cour 2, episodio ${i + 1}'),
          airDate: Value(nextWeek
              .add(Duration(days: 7 * i))
              .toIso8601String()
              .split('T')
              .first),
          cachedAt: Value(DateTime.now()),
        ),
    ]);
    final day = DateTime(nextWeek.year, nextWeek.month, nextWeek.day, 9);

    // TMDB punta al 9 (primo del cour 2) o è ancora fermo all'8 appena uscito.
    for (final stale in [false, true]) {
      staleTmdbPointer = stale;
      container.invalidate(rawShowDetailProvider(100));
      container.invalidate(showDetailProvider(100));
      await (db.update(db.trackedShows)..where((t) => t.id.equals(showId)))
          .write(const TrackedShowsCompanion(
              nextEpisodeSeason: Value(null),
              nextEpisodeNumber: Value(null),
              nextEpisodeAirDate: Value(null)));
      notificationCalls.clear();

      await markWatchedAndRefresh();

      final show = (await db.showsDao.getById(showId))!;
      expect((show.nextEpisodeSeason, show.nextEpisodeNumber), (2, 1));
      expect(show.nextEpisodeName, 'Cour 2, episodio 1');
      expect(show.nextEpisodeAirDate, day);
      final args = notificationCalls
          .singleWhere((c) => c.method == 'zonedSchedule')
          .arguments as Map;
      expect(
          DateTime.parse(args['scheduledDateTimeISO8601'] as String)
              .isAtSameMomentAs(day),
          isTrue);
    }

    final item =
        (await container.readFuture(upcomingEpisodesProvider.future)).single;
    expect(item.airDate, DateTime(day.year, day.month, day.day));
    expect(item.preciseAirTime, isNull);
  });

  test('sincronizza anche il prossimo episodio delle serie non anime',
      () async {
    isAnime = false;
    await (db.update(db.trackedShows)..where((t) => t.id.equals(showId)))
        .write(const TrackedShowsCompanion(isAnime: Value(false)));

    await markWatchedAndRefresh();

    final show = (await db.showsDao.getById(showId))!;
    expect(show.nextEpisodeNumber, 9);
    expect(show.nextEpisodeName, 'Il prossimo episodio');
    expect(show.nextEpisodeAirDate,
        DateTime(nextWeek.year, nextWeek.month, nextWeek.day, 9));
    expect(anilist.requests, 0);
  });

  test('puntatore TMDB già uscito avanza al primo episodio realmente futuro',
      () async {
    isAnime = false;
    staleTmdbPointer = true;
    await (db.update(db.trackedShows)..where((t) => t.id.equals(showId)))
        .write(const TrackedShowsCompanion(isAnime: Value(false)));

    await markWatchedAndRefresh();

    final show = (await db.showsDao.getById(showId))!;
    expect(show.nextEpisodeNumber, 9);
    expect(show.nextEpisodeName, 'Davvero futuro');
    expect(show.nextEpisodeAirDate,
        DateTime(nextWeek.year, nextWeek.month, nextWeek.day, 9));
    expect(tmdbRequests.any((uri) => uri.path.endsWith('/season/1')), isTrue);
    expect(notificationCalls.any((call) => call.method == 'zonedSchedule'),
        isTrue);
  });

  test('errore notifica non impedisce di salvare Y', () async {
    await saveCache(fresh: true);
    notificationFails = true;

    await markWatchedAndRefresh();

    expect(await db.showsDao.countWatchedEpisodes(showId), 1);
    expect((await db.showsDao.getById(showId))!.nextEpisodeNumber, 9);
    expect(
        (await container.readFuture(upcomingEpisodesProvider.future))
            .single
            .episode
            .episodeNumber,
        9);
  });

  test('serie e conteggi delle stagioni si aggiungono insieme o per niente',
      () async {
    await db.showsDao.deleteShow(showId);
    await db.animeCacheDao.saveAnimeSeasons(100, [
      const NormalizedAnimeSeason(
        seasonNumber: 1,
        tmdbSeasonNumber: 1,
        anilistId: 200,
        episodeCount: 12,
        status: 'FINISHED',
        streamingEpisodes: [],
      ),
    ]);
    await db.customStatement('CREATE TRIGGER blocco BEFORE INSERT ON '
        "tracked_seasons BEGIN SELECT RAISE(ABORT, 'x'); END");
    final raw = await TmdbService(client).getShowDetails(100);
    final notifier = container.read(trackedShowsProvider.notifier);

    await expectLater(notifier.addShow(raw), throwsA(anything));
    expect(await db.showsDao.getByTmdbId(100), isNull);

    // Senza una riga a metà si può riprovare.
    await db.customStatement('DROP TRIGGER blocco');
    await notifier.addShow(raw);
    final saved = (await db.showsDao.getByTmdbId(100))!;
    expect(await db.showsDao.getSeasonCounts(saved.id), {1: 12});
  });

  test(
      'aggiunta anime senza mapping conserva conteggi ignoti, senza stagioni TMDB grezze',
      () async {
    await db.showsDao.deleteShow(showId);
    anilist.offline = true;
    final raw = await TmdbService(client).getShowDetails(100);
    await container.read(trackedShowsProvider.notifier).addShow(raw);
    final saved = (await db.showsDao.getByTmdbId(100))!;
    expect(saved.isAnime, isTrue);
    expect(saved.totalEpisodes, 0);
    expect(saved.totalSeasons, 0);
    expect(await db.showsDao.getSeasonCounts(saved.id), isEmpty);
    expect(saved.nextEpisodeSeason, isNull);
    expect(notificationCalls.where((call) => call.method == 'zonedSchedule'),
        isEmpty);
  });

  test('addShow attende i cour normalizzati e salva totali e stagioni',
      () async {
    await db.showsDao.deleteShow(showId);
    await db.animeCacheDao.saveAnimeSeasons(100, [
      const NormalizedAnimeSeason(
        seasonNumber: 1,
        tmdbSeasonNumber: 1,
        anilistId: 200,
        episodeCount: 12,
        status: 'FINISHED',
        streamingEpisodes: [],
      ),
      const NormalizedAnimeSeason(
        seasonNumber: 2,
        tmdbSeasonNumber: 1,
        anilistId: 201,
        episodeCount: 12,
        status: 'FINISHED',
        streamingEpisodes: [],
      ),
    ]);
    final raw = await TmdbService(client).getShowDetails(100);
    expect(raw.animeSeasonsData, isNull);
    expect(raw.numberOfEpisodes, 12);

    await container.read(trackedShowsProvider.notifier).addShow(raw);

    final saved = (await db.showsDao.getByTmdbId(100))!;
    expect(saved.isAnime, isTrue);
    expect(saved.totalEpisodes, 24);
    expect(saved.totalSeasons, 2);
    expect(await db.showsDao.getSeasonCounts(saved.id), {1: 12, 2: 12});
    expect(anilist.requests, 0);
  });

  group('stagioni sparite', () {
    TmdbShowDetail detail(Map<int, int> counts,
            {List<NormalizedAnimeSeason>? anime, bool local = false}) =>
        TmdbShowDetail(
          id: 100,
          name: 'Serie',
          status: 'Returning Series',
          inProduction: true,
          numberOfSeasons: counts.length,
          numberOfEpisodes: counts.values.fold<int>(0, (a, b) => a + b),
          genres: const [],
          originCountries: const [],
          seasons: [
            for (final e in counts.entries)
              TmdbSeason(seasonNumber: e.key, episodeCount: e.value),
          ],
          animeSeasonsData: anime,
          isAnimeOverride: anime != null,
          isLocalSnapshot: local,
        );

    Future<void> sync(TmdbShowDetail d) => container
        .read(trackedShowsProvider.notifier)
        .syncMetadata(d, showId);

    setUp(() => db.showsDao.insertSeasons(showId, {2: 12}));

    test('una stagione tolta da TMDB non tiene la serie in Da Vedere',
        () async {
      await (db.update(db.trackedShows)..where((t) => t.id.equals(showId)))
          .write(const TrackedShowsCompanion(
        isAnime: Value(false),
        nextEpisodeSeason: Value(null),
        nextEpisodeNumber: Value(null),
        nextEpisodeAirDate: Value(null),
      ));
      for (var ep = 1; ep <= 12; ep++) {
        await db.showsDao.markEpisodeWatched(showId, 1, ep);
      }
      await db.showsDao.markEpisodeWatched(showId, 2, 1);
      await db.showsDao.markEpisodeWatched(showId, 2, 1, watched: false);

      await sync(detail({1: 12}));

      expect(await db.showsDao.getSeasonCounts(showId), {1: 12});
      expect(await container.readFuture(visibleWatchingShowsProvider.future),
          isEmpty);
      // I progressi sono dell'utente: si toglie solo il conteggio.
      expect(await db.showsDao.getEpisodesByShow(showId), hasLength(13));
    });

    test('un cour in meno con dati AniList freschi toglie il conteggio',
        () async {
      await saveCache(fresh: true);
      await sync(detail({1: 12}, anime: [season(episode: 9, date: nextWeek)]));
      expect(await db.showsDao.getSeasonCounts(showId), {1: 12});
    });

    test('dati anime scaduti, parziali o vuoti non tolgono conteggi',
        () async {
      await saveCache();
      await sync(detail({1: 12}, anime: [season()]));
      expect(await db.showsDao.getSeasonCounts(showId), {1: 12, 2: 12});
      await sync(detail({1: 12}, local: true));
      expect(await db.showsDao.getSeasonCounts(showId), {1: 12, 2: 12});
      await sync(detail({}));
      expect(await db.showsDao.getSeasonCounts(showId), {1: 12, 2: 12});
    });
  });

  test('anime diviso: In Uscita indica la seconda parte con numero relativo',
      () async {
    final seasons = AnimeDataMerger.merge(
      tmdbSeasons: const [
        TmdbSeason(seasonNumber: 1, episodeCount: 12),
        TmdbSeason(seasonNumber: 2, episodeCount: 12),
      ],
      anilistMedia: [
        AniListMedia(
          id: 200,
          status: 'RELEASING',
          format: 'TV',
          episodes: 24,
          nextAiringEpisode: airing(18, nextWeek),
          streamingEpisodes: const [],
        ),
      ],
    );
    await db.animeCacheDao.saveAnimeSeasons(100, seasons);
    await container.read(trackedShowsProvider.notifier).syncMetadata(
        await container.readFuture(showDetailProvider(100).future), showId);

    final show = (await db.showsDao.getById(showId))!;
    expect((show.nextEpisodeSeason, show.nextEpisodeNumber), (2, 6));
    expect(show.nextEpisodeAirDate, nextWeek);
  });

  test('syncMetadata senza normalizzazione anime non cambia dati né progressi',
      () async {
    await db.showsDao.insertSeasons(showId, {2: 12});
    await db.showsDao.markEpisodeWatched(showId, 2, 3);
    final before = (await db.showsDao.getById(showId))!;
    final counts = await db.showsDao.getSeasonCounts(showId);
    final raw = await TmdbService(client).getShowDetails(100);

    await container
        .read(trackedShowsProvider.notifier)
        .syncMetadata(raw, showId);

    expect(await db.showsDao.getById(showId), before);
    expect(await db.showsDao.getSeasonCounts(showId), counts);
    expect(await db.showsDao.countWatchedEpisodes(showId), 1);
    expect(notificationCalls, isEmpty);
  });

  test('animeData fresca evita completamente rete e mapping', () async {
    await saveCache(fresh: true);
    tmdbOffline = true;
    anilist.offline = true;

    final data = await container.readFuture(animeDataProvider(100).future);

    expect(data!.single.nextAiringEpisode!.episode, 9);
    expect(tmdbRequests, isEmpty);
    expect(anilist.requests, 0);
    expect(yuna.requests, 0);
  });

  test('animeData scaduta durante outage conserva numerazione cour', () async {
    await saveCache();
    anilist.offline = true;

    final data = await container.readFuture(animeDataProvider(100).future);

    expect(data!.single.seasonNumber, 1);
    expect(data.single.anilistId, 200);
    expect(data.single.nextAiringEpisode!.episode, 8);
    expect(await db.animeCacheDao.getFreshAnimeSeasons(100), isNull);
    expect(anilist.requests, 1);
  });

  test('animeData senza cache durante outage restituisce null, non TMDB',
      () async {
    anilist.offline = true;

    expect(await container.readFuture(animeDataProvider(100).future), isNull);
    expect(await db.animeCacheDao.getStaleAnimeSeasons(100), isNull);
  });

  test('anime senza mapping non scarica stagione grezza con numero coincidente',
      () async {
    anilist.offline = true;
    final result = await container.readFuture(
      seasonDetailProvider(showId: 100, seasonNumber: 1).future,
    );
    expect(result.isLocalSnapshot, isTrue);
    expect(tmdbRequests.every((u) => u.path == '/3/tv/100'), isTrue);
    expect(await db.cacheDao.getSeasonEpisodesIgnoringTtl(100, 1), isEmpty);
  });

  test('seasonDetail senza anime cache non chiede cour sintetici a TMDB',
      () async {
    anilist.offline = true;

    final result = await container.readFuture(
      seasonDetailProvider(showId: 100, seasonNumber: 5).future,
    );

    expect(result.seasonNumber, 5);
    expect(result.episodeCount, 0);
    expect(result.episodes, isNull);
    expect(tmdbRequests, isNotEmpty);
    expect(tmdbRequests.every((u) => u.path == '/3/tv/100'), isTrue);
  });

  test('ricerca sequel scarta il primo risultato con data troppo lontana',
      () async {
    await (db.delete(db.yunaCache)).go();
    yuna.ids = [];
    anilist.searchResults = [
      AniListMedia(
          id: 199,
          status: 'FINISHED',
          format: 'TV',
          episodes: 170,
          startDate: DateTime(2017, 10, 3),
          streamingEpisodes: const []),
      AniListMedia(
          id: 200,
          status: 'RELEASING',
          format: 'TV',
          episodes: 12,
          startDate: DateTime(nextWeek.year, nextWeek.month, nextWeek.day),
          streamingEpisodes: const []),
    ];

    final data = await container.readFuture(animeDataProvider(100).future);

    expect(data!.single.anilistId, 200);
    expect(anilist.requestedIds, [
      [200]
    ]);
    expect((await db.animeCacheDao.getFreshAnimeSeasons(100))!.single.anilistId,
        200);
    expect(anilist.searches, ['Anime']);
  });

  test('Da Vedere conta solo elementi visibili usando DB locale offline',
      () async {
    await db.showsDao.deleteShow(showId);
    tmdbOffline = true;
    anilist.offline = true;
    Future<int> insert(int id,
        {String status = 'Returning Series',
        bool future = false,
        bool watched = false}) async {
      final dbId = await db.showsDao.insertShow(TrackedShowsCompanion(
        tmdbId: Value(id),
        title: Value('Serie $id'),
        status: const Value(MediaStatus.watching),
        addedAt: Value(yesterday),
        totalEpisodes: const Value(1),
        totalSeasons: const Value(1),
        tmdbStatus: Value(status),
        nextEpisodeSeason: Value(future ? 1 : null),
        nextEpisodeNumber: Value(future ? 1 : null),
        nextEpisodeAirDate: Value(future ? nextWeek : null),
      ));
      await db.showsDao.insertSeasons(dbId, {1: 1});
      if (watched) await db.showsDao.markEpisodeWatched(dbId, 1, 1);
      return dbId;
    }

    await insert(101); // Nessuna cache: il DB sa che esiste 1x1.
    await insert(102, future: true);
    await insert(103, watched: true); // In pari, ancora in produzione.
    await insert(104, watched: true, status: 'Ended'); // Riepilogo finale.
    await insert(105);
    await db.cacheDao.saveSeasonEpisodes([
      CachedEpisodesCompanion(
        tmdbShowId: const Value(105),
        seasonNumber: const Value(1),
        episodeNumber: const Value(1),
        name: const Value('Futuro'),
        airDate: Value(nextWeek.toIso8601String()),
        cachedAt: Value(yesterday),
      )
    ]);

    final visible =
        await container.readFuture(visibleWatchingShowsProvider.future);

    expect(visible.map((s) => s.show.tmdbId).toSet(), {101, 104});
    expect(visible.length, 2); // Header e lista consumano questo stesso valore.
    expect(tmdbRequests, isEmpty);
    expect(anilist.requests, 0);
    expect(yuna.requests, 0);
  });

  test('Da Vedere usa cour scaduti per distinguere visto e futuro offline',
      () async {
    await saveCache(fresh: true);
    await db.animeCacheDao.expireAnimeCacheForShow(100);
    tmdbOffline = true;
    anilist.offline = true;
    for (var ep = 1; ep <= 8; ep++) {
      await db.showsDao.markEpisodeWatched(showId, 1, ep);
    }

    expect(await container.readFuture(visibleWatchingShowsProvider.future),
        isEmpty);
    await db.showsDao.markEpisodeWatched(showId, 1, 8, watched: false);
    container.invalidate(watchingShowsWithEpisodesProvider);
    container.invalidate(visibleWatchingShowsProvider);
    final visible =
        await container.readFuture(visibleWatchingShowsProvider.future);
    expect(visible.single.watchedCount, 7);
    expect(tmdbRequests, isEmpty);
    expect(anilist.requests, 0);
  });

  test('notifiche anime rispettano orario preciso e cancellazione', () async {
    await saveCache(fresh: true);
    await markWatchedAndRefresh();
    final scheduled =
        notificationCalls.singleWhere((c) => c.method == 'zonedSchedule');
    final args = scheduled.arguments as Map;
    expect(
        DateTime.parse(args['scheduledDateTimeISO8601'] as String)
            .isAtSameMomentAs(nextWeek),
        isTrue);
    expect(args['id'], 100);

    await container
        .read(trackedShowsProvider.notifier)
        .updateStatus(showId, MediaStatus.completed);

    expect(notificationCalls.last.method, 'cancel');
    expect((await db.showsDao.getById(showId))!.status, MediaStatus.completed);
  });

  test('notifica passata ignorata, rischedulazione usa stesso ID e 09:00',
      () async {
    Future<void> schedule(DateTime date) => NotificationService.schedule(
          tmdbId: 100,
          showTitle: 'Serie',
          seasonNumber: 1,
          episodeNumber: 9,
          episodeName: '',
          airDate: date,
        );
    await schedule(yesterday);
    expect(notificationCalls, isEmpty);
    await schedule(nextWeek);
    await schedule(nextWeek.add(const Duration(days: 1)));
    final scheduled =
        notificationCalls.where((c) => c.method == 'zonedSchedule').toList();
    expect(scheduled, hasLength(2));
    for (final call in scheduled) {
      final args = call.arguments as Map;
      expect(args['id'], 100);
      expect(
          DateTime.parse(args['scheduledDateTimeISO8601'] as String)
              .toLocal()
              .hour,
          9);
    }
    await NotificationService.cancel(100);
    expect(notificationCalls.last.method, 'cancel');
  });

  test('syncMetadata aggiorna un cambiamento del solo titolo episodio',
      () async {
    isAnime = false;
    final detail = await container.readFuture(showDetailProvider(100).future);
    final notifier = container.read(trackedShowsProvider.notifier);
    await notifier.syncMetadata(detail, showId);
    await (db.update(db.trackedShows)..where((t) => t.id.equals(showId))).write(
        const TrackedShowsCompanion(nextEpisodeName: Value('Episode 9')));
    final before = (await db.showsDao.getById(showId))!;

    await notifier.syncMetadata(detail, showId);

    final after = (await db.showsDao.getById(showId))!;
    expect(after.nextEpisodeNumber, before.nextEpisodeNumber);
    expect(after.nextEpisodeAirDate, before.nextEpisodeAirDate);
    expect(after.nextEpisodeName, 'Il prossimo episodio');
  });

  test('non aggiorna né riprogramma notifiche per una serie rimossa', () async {
    await db.showsDao.deleteShow(showId);

    await container
        .read(trackedShowsProvider.notifier)
        .rescheduleNotificationById(100);

    expect(await db.showsDao.getAll(), isEmpty);
    expect(notificationCalls, isEmpty);
    expect(anilist.requests, 0);
  });

  group('notifiche solo per serie attive', () {
    TrackedShowsNotifier notifier() =>
        container.read(trackedShowsProvider.notifier);
    Iterable<String> methods() => notificationCalls.map((c) => c.method);

    Future<void> regularSeries() async {
      isAnime = false;
      await (db.update(db.trackedShows)..where((t) => t.id.equals(showId)))
          .write(const TrackedShowsCompanion(isAnime: Value(false)));
    }

    test('serie abbandonata durante la manutenzione', () async {
      await regularSeries();
      tmdbGate = Completer<void>();
      final scan = notifier().rescheduleAllNotifications();
      while (tmdbRequests.isEmpty) {
        await Future<void>.delayed(Duration.zero);
      }
      await notifier().updateStatus(showId, MediaStatus.dropped);
      tmdbGate!.complete();
      await scan;

      expect(methods(), isNot(contains('zonedSchedule')));
      expect(methods().last, 'cancel');
    });

    test('dettaglio aperto di una serie abbandonata, completata o rimossa',
        () async {
      await saveCache(fresh: true);
      final detail = await container.readFuture(showDetailProvider(100).future);
      for (final status in [MediaStatus.dropped, MediaStatus.completed]) {
        await db.showsDao.updateStatus(showId, status);
        await notifier().rescheduleNotification(detail);
      }
      await db.showsDao.deleteShow(showId);
      await notifier().rescheduleNotification(detail);

      expect(methods(), ['cancel', 'cancel', 'cancel']);
    });

    test('serie abbandonata mentre la notifica viene pianificata', () async {
      await saveCache(fresh: true);
      final detail = await container.readFuture(showDetailProvider(100).future);
      onSchedule = () => db.showsDao.updateStatus(showId, MediaStatus.dropped);
      await notifier().rescheduleNotification(detail);

      expect(methods(), ['zonedSchedule', 'cancel']);
    });

    test('serie in pausa mantiene la notifica', () async {
      await saveCache(fresh: true);
      await db.showsDao.updateStatus(showId, MediaStatus.paused);
      final detail = await container.readFuture(showDetailProvider(100).future);
      await notifier().rescheduleNotification(detail);

      expect(methods(), ['zonedSchedule']);
    });

    test('prossimo episodio non più annunciato: notifica cancellata', () async {
      await regularSeries();
      noTmdbPointer = true;
      await notifier().rescheduleAllNotifications();

      expect(methods(), ['cancel']);
    });

    test('dati anime scaduti o incompleti non cancellano la notifica',
        () async {
      // AniList irraggiungibile: resta la copia ferma all'episodio 8.
      await saveCache();
      anilist.offline = true;
      final stale = await container.readFuture(showDetailProvider(100).future);
      await notifier().rescheduleNotification(stale);
      expect(methods(), isEmpty);

      // Cour segnaposto: la data viene da TMDB, che qui risponde con un errore.
      await db.animeCacheDao.saveAnimeSeasons(100, [
        const NormalizedAnimeSeason(
          seasonNumber: 1,
          tmdbSeasonNumber: 1,
          anilistId: 200,
          episodeCount: 8,
          status: 'FINISHED',
          streamingEpisodes: [],
        ),
        const NormalizedAnimeSeason(
          seasonNumber: 2,
          tmdbSeasonNumber: 1,
          anilistId: -1,
          episodeCount: 4,
          status: 'FINISHED',
          streamingEpisodes: [],
        ),
      ]);
      seasonFails = true;
      container.invalidate(animeDataProvider(100));
      container.invalidate(showDetailProvider(100));
      final partial =
          await container.readFuture(showDetailProvider(100).future);
      expect(partial.animeSeasonsData, hasLength(2));
      await notifier().rescheduleNotification(partial);
      expect(methods(), isEmpty);
    });
  });

  group('dati anime non disponibili: il prossimo episodio salvato resta', () {
    late DateTime today;

    setUp(() async {
      // Uscito oggi: la copia AniList scade proprio a quell'ora.
      final now = DateTime.now();
      today = DateTime(now.year, now.month, now.day);
      await db.animeCacheDao.saveAnimeSeasons(100, [season(date: today)]);
      await db.animeCacheDao.expireAnimeCacheForShow(100);
      await db.animeCacheDao.saveYunaIds(100, [200]);
      await (db.update(db.trackedShows)..where((t) => t.id.equals(showId)))
          .write(TrackedShowsCompanion(nextEpisodeAirDate: Value(today)));
      anilist.offline = true;
    });

    Future<void> expectStillUpcoming() async {
      final show = (await db.showsDao.getById(showId))!;
      expect(show.nextEpisodeSeason, 1);
      expect(show.nextEpisodeNumber, 8);
      expect(show.nextEpisodeAirDate, today);
      final items = await container.readFuture(upcomingEpisodesProvider.future);
      expect(items.single.episode.episodeNumber, 8);
    }

    test('durante la manutenzione, poi avanza quando AniList risponde',
        () async {
      final notifier = container.read(trackedShowsProvider.notifier);
      await notifier.rescheduleAllNotifications();
      await expectStillUpcoming();

      anilist.offline = false;
      await notifier.rescheduleAllNotifications();
      final show = (await db.showsDao.getById(showId))!;
      expect(show.nextEpisodeNumber, 9);
      expect(show.nextEpisodeAirDate, nextWeek);
    });

    test('aprendo il dettaglio, che aggiorna comunque gli altri metadati',
        () async {
      await (db.update(db.trackedShows)..where((t) => t.id.equals(showId)))
          .write(const TrackedShowsCompanion(title: Value('Titolo vecchio')));
      final detail = await container.readFuture(showDetailProvider(100).future);
      await container
          .read(trackedShowsProvider.notifier)
          .syncMetadata(detail, showId);

      await expectStillUpcoming();
      expect((await db.showsDao.getById(showId))!.title, 'Anime');
    });
  });

  test('una scansione successiva non riusa i dettagli tenuti vivi dalle card',
      () async {
    isAnime = false;
    await (db.update(db.trackedShows)..where((t) => t.id.equals(showId)))
        .write(const TrackedShowsCompanion(isAnime: Value(false)));
    container.listen(showDetailProvider(100), (_, __) {});
    final notifier = container.read(trackedShowsProvider.notifier);
    staleTmdbPointer = true;
    await container.read(showDetailProvider(100).future);
    await notifier.rescheduleAllNotifications();
    final requests = tmdbRequests.where((u) => u.path == '/3/tv/100').length;

    noTmdbPointer = true;
    await notifier.rescheduleAllNotifications();

    expect(tmdbRequests.where((u) => u.path == '/3/tv/100').length,
        greaterThan(requests));
    expect((await db.showsDao.getById(showId))!.nextEpisodeNumber, isNull);
  });

  group('cache episodi di un cour in onda', () {
    late DateTime threeHoursAgo;

    Future<void> saveEpisodes(DateTime cachedAt) =>
        db.cacheDao.saveSeasonEpisodes([
          CachedEpisodesCompanion(
            tmdbShowId: const Value(100),
            seasonNumber: const Value(1),
            episodeNumber: const Value(8),
            name: const Value('In cache'),
            cachedAt: Value(cachedAt),
          ),
        ]);

    Future<String?> firstEpisodeName() async =>
        (await container.readFuture(
                seasonDetailProvider(showId: 100, seasonNumber: 1).future))
            .episodes!
            .first
            .name;

    setUp(() =>
        threeHoursAgo = DateTime.now().subtract(const Duration(hours: 3)));

    test('vicino all’uscita gli episodi salvati restano validi', () async {
      await db.animeCacheDao.saveAnimeSeasons(100, [
        season(date: DateTime.now().add(const Duration(hours: 2))),
      ]);
      await db
          .update(db.animeSeasonCache)
          .write(AnimeSeasonCacheCompanion(cachedAt: Value(threeHoursAgo)));
      await saveEpisodes(threeHoursAgo);

      expect(await firstEpisodeName(), 'In cache');
      expect(tmdbRequests.where((u) => u.path.contains('/season/')), isEmpty);
    });

    test('dopo l’uscita gli episodi salvati prima vengono riscaricati',
        () async {
      // Il calendario è già passato alla settimana prossima.
      await saveCache(fresh: true);
      await saveEpisodes(threeHoursAgo);

      expect(await firstEpisodeName(), 'Già uscito');
    });
  });

  group('avvii a freddo ravvicinati', () {
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late Directory dir;
    File log() => File('${dir.path}/show_refresh.json');

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('showtracker_refresh');
      messenger.setMockMethodCallHandler(paths, (_) async => dir.path);
      isAnime = false;
      await (db.update(db.trackedShows)..where((t) => t.id.equals(showId)))
          .write(const TrackedShowsCompanion(isAnime: Value(false)));
    });
    tearDown(() async {
      messenger.setMockMethodCallHandler(paths, null);
      await dir.delete(recursive: true);
    });

    /// Un processo nuovo: restano solo il DB e i file dell'app.
    Future<void> coldStart() async {
      container.dispose();
      container = newContainer();
      tmdbRequests.clear();
      notificationCalls.clear();
      await container
          .read(trackedShowsProvider.notifier)
          .rescheduleAllNotifications();
    }

    Map<Object?, Object?> scheduled() =>
        notificationCalls.singleWhere((c) => c.method == 'zonedSchedule')
            .arguments as Map;

    test('serie appena aggiornata: niente rete, stessa notifica', () async {
      await coldStart();
      expect(tmdbRequests, isNotEmpty);
      final first = scheduled();

      await coldStart();
      expect(tmdbRequests, isEmpty);
      expect(scheduled(), first);
    });

    test('anime appena aggiornato: resta l’orario preciso', () async {
      isAnime = true;
      await (db.update(db.trackedShows)..where((t) => t.id.equals(showId)))
          .write(const TrackedShowsCompanion(isAnime: Value(true)));
      await saveCache(fresh: true);
      await coldStart();
      final first = scheduled();

      await coldStart();
      expect(tmdbRequests, isEmpty);
      expect(scheduled(), first);
      expect(
          DateTime.parse(first['scheduledDateTimeISO8601'] as String)
              .isAtSameMomentAs(nextWeek),
          isTrue);
    });

    test('aggiornata da ore, registro nel futuro o illeggibile: si richiede',
        () async {
      await coldStart();
      final saved = jsonDecode(await log().readAsString()) as Map;
      for (final shift in [const Duration(hours: -7), const Duration(days: 1)]) {
        (saved['100'] as Map)['at'] =
            DateTime.now().add(shift).millisecondsSinceEpoch;
        await log().writeAsString(jsonEncode(saved));
        await coldStart();
        expect(tmdbRequests, isNotEmpty, reason: '$shift');
      }
      await log().writeAsString('{');
      await coldStart();
      expect(tmdbRequests, isNotEmpty);
    });

    test('prossimo episodio uscito o cambiato: si richiede', () async {
      for (final change in [
        TrackedShowsCompanion(nextEpisodeAirDate: Value(yesterday)),
        const TrackedShowsCompanion(nextEpisodeNumber: Value(3)),
      ]) {
        await coldStart();
        await (db.update(db.trackedShows)..where((t) => t.id.equals(showId)))
            .write(change);
        await coldStart();
        expect(tmdbRequests, isNotEmpty);
        expect((await db.showsDao.getById(showId))!.nextEpisodeNumber, 9);
      }
    });

    test('aggiornamento fallito o parziale: si richiede', () async {
      tmdbOffline = true;
      await coldStart();
      tmdbOffline = false;
      await coldStart();
      expect(tmdbRequests, isNotEmpty);

      // Anime con AniList irraggiungibile: resta la copia scaduta.
      isAnime = true;
      await (db.update(db.trackedShows)..where((t) => t.id.equals(showId)))
          .write(const TrackedShowsCompanion(isAnime: Value(true)));
      await saveCache();
      anilist.offline = true;
      await log().delete();
      await coldStart();
      await coldStart();
      expect(tmdbRequests, isNotEmpty);
    });

    test('nello stesso processo la scansione successiva richiede sempre',
        () async {
      await coldStart();
      tmdbRequests.clear();
      await container
          .read(trackedShowsProvider.notifier)
          .rescheduleAllNotifications();
      expect(tmdbRequests, isNotEmpty);
    });
  });
}
