import 'dart:async';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show AsyncNotifierProvider, FutureProvider, StreamProvider;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:http/http.dart' as http;
import '../../../core/constants.dart';
import '../../../core/network/tmdb_http_client.dart';
import '../../../core/auth/auth_state.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/paged_search.dart';
import '../../../core/riverpod_utils.dart';
import '../../../core/services/app_toast.dart';
import '../../../core/services/foreground_revision.dart';
import '../../../core/services/notification_service.dart';
import '../data/anilist_service.dart';
import '../data/anime_data_merger.dart';
import '../data/tmdb_service.dart';
import '../data/watch_next_rules.dart';
import '../data/local_show_snapshot.dart';
import '../data/show_refresh_log.dart';
import '../data/yuna_service.dart';
import '../data/models/anilist_media.dart';
import '../data/models/normalized_anime_season.dart';
import '../data/models/tmdb_show.dart';
import '../data/models/tmdb_show_detail.dart';
import '../data/models/tmdb_episode.dart';
import '../data/models/tmdb_season.dart';

part 'series_providers.g.dart';

// ── Model: episodio in uscita ─────────────────────────────────────────────────

class UpcomingEpisodeInfo {
  final TrackedShow show;
  final TmdbNextEpisode episode;

  /// Midnight of the air date (used for sorting and day-diff labels).
  final DateTime airDate;

  /// Exact airing time from AniList (non-null for anime with precise schedule).
  final DateTime? preciseAirTime;

  /// The formatted season name, useful for anime where season numbers are synthetic cours.
  final String? seasonName;

  const UpcomingEpisodeInfo({
    required this.show,
    required this.episode,
    required this.airDate,
    this.preciseAirTime,
    this.seasonName,
  });
}

// ── Singleton services ────────────────────────────────────────────────────────

@riverpod
TmdbService tmdbService(Ref ref) {
  final authStateAsync = ref.watch(authControllerProvider);
  final authState = authStateAsync.value ?? const Unauthenticated();
  final client = AppInterceptor(http.Client(), tmdbAuthState: authState);
  ref.onDispose(client.close);
  return TmdbService(client);
}

@Riverpod(keepAlive: true)
AniListService anilistService(Ref ref) {
  final service = AniListService();
  ref.onDispose(service.dispose);
  return service;
}

@riverpod
YunaService yunaService(Ref ref) => YunaService();

// ── TMDB: ricerca ─────────────────────────────────────────────────────────────

// Paginata, quindi scritta a mano: un notifier generico non si genera.
final showSearchProvider = AsyncNotifierProvider.autoDispose
    .family<PagedSearchNotifier<TmdbShow>, PagedResults<TmdbShow>, String>(
  (query) => PagedSearchNotifier(
    query,
    (ref) {
      final tmdb = ref.watch(tmdbServiceProvider);
      return (q, page) => tmdb.searchShows(q, page: page);
    },
    (show) => show.id,
  ),
);

// ── AniList data provider ─────────────────────────────────────────────────────

@riverpod
Future<List<NormalizedAnimeSeason>?> animeData(
  Ref ref,
  int tmdbId,
) async {
  final animeCacheDao = ref.read(animeCacheDaoProvider);

  // 1. Check cache
  final cached = await animeCacheDao.getFreshAnimeSeasons(tmdbId);
  if (cached != null) return cached;

  // 2. Fetch fresh from Yuna + AniList
  try {
    final seasons = await _fetchAnimeSeasons(ref, tmdbId);
    if (seasons != null) {
      await animeCacheDao.saveAnimeSeasons(tmdbId, seasons);
      return seasons;
    }
  } catch (e) {
    // Gestito dal fallback qui sotto, ma va loggato: il fallback rende
    // l'errore invisibile all'utente (vede solo dati vecchi).
    debugPrint(
        'animeData($tmdbId): refresh fallito, uso la cache scaduta: ${e.runtimeType}');
  }

  // 3. Fallback: la cache è scaduta ma il refresh non ha prodotto nulla (rete
  // assente, Yuna/AniList non raggiungibili, rate limit). Restituire null
  // farebbe ricadere `showDetail` sulle stagioni TMDB grezze, che per un anime
  // usano una numerazione diversa da quella dei cours con cui sono salvati gli
  // episodi visti: l'utente vedrebbe conteggi senza senso ("11/23") e card
  // rotte. I dati stantii restano coerenti, quindi sono la scelta migliore.
  //
  // NB: la TTL di un cour RELEASING scade esattamente all'ora di messa in onda
  // dell'episodio successivo, quindi questo percorso è tutt'altro che raro —
  // è proprio il momento in cui l'utente apre l'app per segnare il nuovo
  // episodio.
  return animeCacheDao.getStaleAnimeSeasons(tmdbId);
}

/// Scarica e normalizza le stagioni AniList per [tmdbId].
///
/// Restituisce null quando non c'è alcun dato utilizzabile; solleva l'eccezione
/// originale in caso di errore di rete, così il chiamante può distinguere
/// "nessun dato" da "richiesta fallita".
Future<List<NormalizedAnimeSeason>?> _fetchAnimeSeasons(
  Ref ref,
  int tmdbId,
) async {
  final animeCacheDao = ref.read(animeCacheDaoProvider);
  final yunaSvc = ref.read(yunaServiceProvider);
  final anilistSvc = ref.read(anilistServiceProvider);

  // Il detail TMDB serve fino a tre volte qui sotto e ogni chiamata sono due
  // richieste HTTP (it-IT + en-US): memoizziamo la Future così ne parte una sola.
  Future<TmdbShowDetail>? detailFuture;
  Future<TmdbShowDetail> showDetails() =>
      detailFuture ??= ref.readFuture(rawShowDetailProvider(tmdbId).future);

  // 2a. Yuna mapping: TMDB ID → AniList IDs
  var anilistIds = await animeCacheDao.getYunaIds(tmdbId);
  if (anilistIds == null) {
    anilistIds = await yunaSvc.getAniListIds(tmdbId);
    // Non mettiamo in cache una mappatura vuota: `getAniListIds` restituisce []
    // anche quando Yuna è irraggiungibile, e la TTL di 7 giorni congelerebbe
    // quel fallimento in "questo show non esiste su AniList".
    if (anilistIds.isNotEmpty) {
      await animeCacheDao.saveYunaIds(tmdbId, anilistIds);
    } else {
      // Meglio il mapping scaduto della ricerca per titolo, che trova un solo
      // cour e sposterebbe la numerazione. Resta scaduto: si richiederà a Yuna.
      anilistIds = await animeCacheDao.getStaleYunaIds(tmdbId) ?? const [];
    }
  }

  // 2b. If Yuna has no mapping, try searching by title
  if (anilistIds.isEmpty) {
    final found =
        await _searchAniListByTmdbTitles(anilistSvc, await showDetails());
    if (found != null) anilistIds = [found.id];
  }

  if (anilistIds.isEmpty) return null;

  // 2c. Fetch AniList media for each ID
  var anilistMedia = await anilistSvc.fetchBatch(anilistIds);

  // 2c-bis. Resilienza: se gli ID Yuna non hanno restituito media validi
  // (mapping obsoleto, ID errati, anime appena annunciato non ancora
  // indicizzato) riprova con la ricerca per titolo prima di arrenderti.
  if (anilistMedia.isEmpty) {
    final found =
        await _searchAniListByTmdbTitles(anilistSvc, await showDetails());
    if (found != null) {
      anilistMedia = [found];
      // Sostituisci il mapping Yuna stale con l'ID corretto trovato per
      // titolo, così le successive richieste passano subito da AniList.
      await animeCacheDao.saveYunaIds(tmdbId, [found.id]);
    }
  }

  if (anilistMedia.isEmpty) return null;

  // 2d. Merge with TMDB season structure
  final detail = await showDetails();
  var seasons = AnimeDataMerger.merge(
    tmdbSeasons: detail.seasons,
    anilistMedia: anilistMedia,
  );

  // 2e. Stagioni TMDB rimaste senza voce AniList: Yuna aggiorna le mappature
  // a mano e con giorni o settimane di ritardo, quindi una stagione appena
  // iniziata resta un segnaposto TMDB (niente etichetta del cour, niente
  // orario preciso). Le cerchiamo per titolo e data di uscita della stagione.
  try {
    final extra =
        await _searchUnmappedSeasons(anilistSvc, detail, seasons, anilistMedia);
    if (extra.isNotEmpty) {
      seasons = AnimeDataMerger.merge(
        tmdbSeasons: detail.seasons,
        anilistMedia: [...anilistMedia, ...extra],
      );
    }
  } catch (e) {
    // Se la copia salvata conosce già un cour che qui manca, il segnaposto ne
    // cambierebbe la numerazione: il chiamante userà quella copia.
    final ids = seasons.map((s) => s.anilistId).toSet();
    final saved = await animeCacheDao.getStaleAnimeSeasons(tmdbId);
    if (saved != null && saved.any((s) => !ids.contains(s.anilistId))) {
      rethrow;
    }
    // Altrimenti il risultato resta valido: si tiene il segnaposto TMDB.
    debugPrint(
        'animeData($tmdbId): ricerca stagioni non mappate fallita: ${e.runtimeType}');
  }

  return seasons.isEmpty ? null : seasons;
}

/// Cerca su AniList le stagioni TMDB che il merge ha lasciato come segnaposto
/// (`anilistId == -1`) perché la mappatura Yuna non le comprende — es. la
/// seconda stagione di Black Clover (AniList 195604), uscita il 2026-10-03
/// come Stagione 2 della voce TMDB 73223 quando Yuna conosceva solo la serie
/// del 2017.
///
/// Considera solo le stagioni TMDB senza nessun cour AniList (non gli avanzi
/// di una stagione già mappata in parte) e con una data di uscita, che serve a
/// `_pickAniListCandidate` per non agganciare la serie originale con lo
/// stesso titolo. Restituisce solo media non già presenti in [known].
Future<List<AniListMedia>> _searchUnmappedSeasons(
  AniListService anilistSvc,
  TmdbShowDetail detail,
  List<NormalizedAnimeSeason> seasons,
  List<AniListMedia> known,
) async {
  final mappedTmdbSeasons = seasons
      .where((s) => s.anilistId != -1)
      .map((s) => s.tmdbSeasonNumber)
      .toSet();
  final knownIds = known.map((m) => m.id).toSet();
  final found = <AniListMedia>[];

  for (final s in seasons) {
    if (s.anilistId != -1 || mappedTmdbSeasons.contains(s.tmdbSeasonNumber)) {
      continue;
    }
    final airDate = detail.seasons
        .where((t) => t.seasonNumber == s.tmdbSeasonNumber)
        .firstOrNull
        ?.airDate;
    final start = airDate == null ? null : DateTime.tryParse(airDate);
    if (start == null) continue;

    final media = await _searchAniListByTmdbTitles(anilistSvc, detail,
        start: start, exclude: knownIds);
    if (media != null) {
      found.add(media);
      knownIds.add(media.id);
    }
  }
  return found;
}

/// Cerca l'anime su AniList provando prima il nome localizzato (TMDB it-IT
/// con fallback en-US) poi il `original_name` (di solito il titolo nativo:
/// per anime giapponesi è la forma in romaji o in giapponese, che AniList
/// indicizza meglio del titolo localizzato).
///
/// [start] è la data a cui deve corrispondere il candidato: di default la
/// prima messa in onda della serie, oppure quella di una singola stagione.
/// I media con ID in [exclude] vengono ignorati.
Future<AniListMedia?> _searchAniListByTmdbTitles(
  AniListService anilistSvc,
  TmdbShowDetail detail, {
  DateTime? start,
  Set<int> exclude = const {},
}) async {
  final tmdbStart = start ?? _tmdbStartDate(detail);
  Future<AniListMedia?> search(String title) async {
    final candidates = (await anilistSvc.searchByTitle(title))
        .where((m) => !exclude.contains(m.id))
        .toList();
    return _pickAniListCandidate(candidates, tmdbStart);
  }

  if (detail.name.isNotEmpty) {
    final found = await search(detail.name);
    if (found != null) return found;
  }
  final original = detail.originalName;
  if (original != null && original.isNotEmpty && original != detail.name) {
    return search(original);
  }
  return null;
}

/// Scarto massimo tra la prima messa in onda su TMDB e su AniList perché un
/// risultato della ricerca per titolo sia considerato la stessa serie.
const _maxStartDateDrift = Duration(days: 60);

/// Sceglie tra i risultati della ricerca per titolo quello che corrisponde
/// alla voce TMDB.
///
/// Il primo risultato per rilevanza non basta: un seguito pubblicato da TMDB
/// come voce separata ha spesso lo stesso titolo della serie originale (es.
/// "ブラッククローバー" per la seconda stagione di Black Clover), e AniList
/// mette per prima la serie originale. Agganciarla vorrebbe dire mostrare un
/// cour concluso anni fa con episodi "già usciti" al posto di quello in
/// arrivo. Scegliamo quindi il candidato che ha iniziato più vicino alla data
/// TMDB, scartando quelli troppo lontani; senza una data TMDB ci affidiamo
/// alla rilevanza.
AniListMedia? _pickAniListCandidate(
  List<AniListMedia> candidates,
  DateTime? tmdbStart,
) {
  if (candidates.isEmpty) return null;
  if (tmdbStart == null) return candidates.first;

  AniListMedia? best;
  Duration? bestDrift;
  for (final m in candidates) {
    final start = m.startDate;
    if (start == null) continue;
    final drift = start.difference(tmdbStart).abs();
    if (drift > _maxStartDateDrift) continue;
    if (bestDrift == null || drift < bestDrift) {
      best = m;
      bestDrift = drift;
    }
  }
  return best;
}

/// Prima messa in onda secondo TMDB. Per una voce non ancora uscita
/// `first_air_date` è vuoto, ma `next_episode_to_air` riporta già la data del
/// primo episodio.
DateTime? _tmdbStartDate(TmdbShowDetail detail) {
  final first = detail.firstAirDate;
  if (first != null && first.isNotEmpty) {
    final parsed = DateTime.tryParse(first);
    if (parsed != null) return parsed;
  }
  final next = detail.nextEpisodeToAir?.airDate;
  return next == null ? null : DateTime.tryParse(next);
}

/// Calcola il totalEpisodes effettivo per una serie.
///
/// Per gli anime con dati AniList, somma gli episodi di tutte le stagioni
/// sintetiche (cours). Questo evita il bug dove TMDB riporta un numero di
/// episodi inferiore al reale perché raggruppa più cours in una singola stagione.
/// Per le serie non-anime, restituisce il valore TMDB grezzo.
int? _effectiveTotalEpisodes(TmdbShowDetail detail) {
  if (detail.isAnime &&
      detail.animeSeasonsData != null &&
      detail.animeSeasonsData!.isNotEmpty) {
    final sum =
        detail.animeSeasonsData!.fold<int>(0, (acc, s) => acc + s.episodeCount);
    // Usa il totale AniList solo se è maggiore di zero per evitare di
    // sovrascrivere un valore TMDB valido con 0 (anime non ancora uscito).
    return sum > 0 ? sum : detail.numberOfEpisodes;
  }
  return detail.numberOfEpisodes;
}

// ── Prossimo episodio in uscita ───────────────────────────────────────────────

/// Prossimo episodio ancora da uscire di una serie: quello che finisce nelle
/// colonne `nextEpisode*` di `TrackedShows` e nella notifica.
class _NextEpisodeInfo {
  final int? season;
  final int? episode;
  final String? name;

  /// Orario preciso se viene da AniList ([exactTime]), 09:00 del giorno di
  /// uscita se viene da TMDB, che non pubblica l'ora.
  final DateTime? airDate;
  final bool exactTime;

  /// L'episodio manca perché i dati non erano disponibili, non perché non sia
  /// annunciato: non autorizza a cancellare il puntatore salvato né la notifica.
  final bool unavailable;

  const _NextEpisodeInfo({
    this.season,
    this.episode,
    this.name,
    this.airDate,
    this.exactTime = false,
    this.unavailable = false,
  });

  bool get isKnown => season != null && episode != null;
}

// Il dettaglio grezzo è condiviso con il merge anime: niente seconda coppia
// di richieste bilingui per lo stesso show durante l'arricchimento.
final rawShowDetailProvider =
    FutureProvider.autoDispose.family<TmdbShowDetail, int>((ref, tmdbId) async {
  Timer? timer;
  final link = ref.keepAlive();
  ref.onDispose(() => timer?.cancel());
  try {
    final detail = await ref.watch(tmdbServiceProvider).getShowDetails(tmdbId);
    timer = Timer(const Duration(seconds: 30), link.close);
    return detail;
  } catch (error) {
    link.close();
    if (isRecoverableSeriesError(error)) {
      final dao = ref.read(showsDaoProvider);
      final tracked = await dao.getByTmdbId(tmdbId);
      if (tracked != null) {
        final counts = await dao.getSeasonCounts(tracked.id);
        return localShowSnapshot(tracked, counts);
      }
    }
    rethrow;
  }
});

// ── Show detail (enriched with AniList for anime) ─────────────────────────────

@riverpod
Future<TmdbShowDetail> showDetail(Ref ref, int tmdbId) async {
  Timer? timer;
  final link = ref.keepAlive();
  ref.onDispose(() => timer?.cancel());

  final TmdbShowDetail detail;
  try {
    detail = await ref.watch(rawShowDetailProvider(tmdbId).future);
  } catch (_) {
    link.close();
    rethrow;
  }
  if (detail.isLocalSnapshot) {
    link.close();
  } else {
    timer = Timer(const Duration(seconds: 30), link.close);
  }

  if (!detail.isAnime) return detail;

  // Il fallback locale non deve passare da Yuna/AniList: senza rete i cour
  // persistiti sono già l'unica numerazione compatibile con i progressi.
  final animeSeasonsData = detail.isLocalSnapshot
      ? await ref.read(animeCacheDaoProvider).getStaleAnimeSeasons(tmdbId)
      : await ref.watch(animeDataProvider(tmdbId).future);

  if (animeSeasonsData == null || animeSeasonsData.isEmpty) return detail;
  return _withAnimeSeasons(detail, animeSeasonsData);
}

TmdbShowDetail _withAnimeSeasons(
    TmdbShowDetail detail, List<NormalizedAnimeSeason> animeSeasonsData) {
  // Build synthetic TmdbSeason list from AniList season metadata
  // so existing UI (SeasonSection) works without changes.

  final tmdbSeasonCounts = <int, int>{};
  for (final as_ in animeSeasonsData) {
    tmdbSeasonCounts[as_.tmdbSeasonNumber] =
        (tmdbSeasonCounts[as_.tmdbSeasonNumber] ?? 0) + 1;
  }

  final currentPart = <int, int>{};

  final syntheticSeasons = animeSeasonsData.map((as_) {
    final tmdbNum = as_.tmdbSeasonNumber;
    final totalParts = tmdbSeasonCounts[tmdbNum] ?? 1;

    final tmdbName = detail.seasons
        .where((s) => s.seasonNumber == tmdbNum)
        .map((s) => s.name)
        .firstOrNull;

    final isGenericName = tmdbName == null ||
        RegExp(r'^(Stagione|Season)\s*\d+$', caseSensitive: false)
            .hasMatch(tmdbName.trim());

    String baseName = isGenericName ? 'Stagione $tmdbNum' : tmdbName;

    if (totalParts > 1) {
      currentPart[tmdbNum] = (currentPart[tmdbNum] ?? 0) + 1;
      baseName = '$baseName Parte ${currentPart[tmdbNum]}';
    }

    final label = as_.seasonLabel;
    final name = label.isNotEmpty ? '$baseName · $label' : baseName;

    return TmdbSeason(
      seasonNumber: as_.seasonNumber,
      episodeCount: as_.episodeCount,
      name: name,
      isLocalSnapshot: detail.isLocalSnapshot,
    );
  }).toList();

  // Se TMDB non ha né il titolo italiano né quello inglese, `name` è rimasto
  // quello originale (giapponese, coreano...): ripieghiamo sul titolo AniList.
  // Le stagioni con anilistId -1 sono segnaposto costruiti da TMDB e come
  // titolo hanno il nome della stagione, quindi le saltiamo.
  String? anilistName;
  if (detail.name == detail.originalName) {
    final matched =
        animeSeasonsData.where((s) => s.anilistId != -1).firstOrNull;
    final title = matched?.titleEnglish ?? matched?.titleRomaji;
    if (title != null && title.isNotEmpty) anilistName = title;
  }

  return detail.copyWith(
    name: anilistName,
    seasons: syntheticSeasons,
    animeSeasonsData: animeSeasonsData,
  );
}

// ── Season detail (with anime redistribution) ─────────────────────────────────

Duration _seasonCacheTtl(
    String? tmdbStatus, int seasonNumber, int? totalSeasons) {
  if (tmdbStatus == 'Ended' || tmdbStatus == 'Canceled') {
    return const Duration(days: 30);
  }
  final isCurrentSeason = totalSeasons == null || seasonNumber >= totalSeasons;
  return isCurrentSeason ? const Duration(days: 1) : const Duration(days: 7);
}

/// Età massima degli episodi salvati di un cour.
///
/// [NormalizedAnimeSeason.cacheTtl] è il tempo che manca all'uscita, non un'età.
/// Il calendario salvato con il cour vale da allora fino a quell'uscita: in
/// quell'intervallo non esce nulla, quindi restano validi gli episodi salvati
/// dopo di esso. Quelli precedenti possono risalire a prima dell'ultima uscita.
Future<Duration> _courEpisodesTtl(
    AnimeCacheDao dao, int showId, NormalizedAnimeSeason cour) async {
  final now = DateTime.now();
  final next = cour.nextAiringEpisode;
  if (cour.status != 'RELEASING' ||
      next == null ||
      !next.airingDateTime.isAfter(now)) {
    return cour.cacheTtl;
  }
  final since = await dao.getSeasonCachedAt(showId, cour.seasonNumber);
  if (since == null) return cour.cacheTtl;
  // Il DB arrotonda al secondo: cour ed episodi possono avere la stessa data.
  return now.difference(since) + const Duration(seconds: 1);
}

// Un miss su due cour dello stesso anime deve ridistribuire e salvare una
// sola volta tutte le stagioni sorgenti, non una volta per chiave di cour.
final redistributedAnimeEpisodesProvider = FutureProvider.autoDispose
    .family<Map<int, List<TmdbEpisode>>, int>((ref, showId) async {
  final detail = await ref.watch(showDetailProvider(showId).future);
  final seasons = detail.animeSeasonsData;
  if (seasons == null) return {};
  final redistributed = await ref
      .watch(tmdbServiceProvider)
      .getAnimeEpisodesBySeason(showId, seasons);
  final now = DateTime.now();
  final cache = ref.read(cacheDaoProvider);
  for (final entry in redistributed.entries) {
    // Uno zero può essere un fetch sorgente fallito, non una cancellazione.
    if (entry.value.isEmpty) continue;
    // Una stagione precedente è fallita: numerazione e titoli sono provvisori.
    if (entry.value.first.absoluteEpisodeNumber == null) continue;
    await cache.replaceSeasonEpisodes(showId, entry.key, [
      for (final ep in entry.value)
        CachedEpisodesCompanion(
          tmdbShowId: Value(showId),
          seasonNumber: Value(entry.key),
          episodeNumber: Value(ep.episodeNumber),
          name: Value(ep.name),
          overview: Value(ep.overview),
          stillPath: Value(ep.stillPath),
          airDate: Value(ep.airDate),
          voteAverage: Value(ep.voteAverage),
          absoluteEpisodeNumber: Value(ep.absoluteEpisodeNumber),
          airingAt: Value(ep.airingAt),
          cachedAt: Value(now),
        ),
    ]);
  }
  return redistributed;
});

@riverpod
Future<TmdbSeason> seasonDetail(
  Ref ref, {
  required int showId,
  required int seasonNumber,
}) async {
  final cacheDao = ref.read(cacheDaoProvider);
  final show = await ref.read(showsDaoProvider).getByTmdbId(showId);

  // ── Anime path ─────────────────────────────────────────────────────────────
  final detail = await ref.watch(showDetailProvider(showId).future);
  final localName = detail.seasons
      .where((s) => s.seasonNumber == seasonNumber)
      .firstOrNull
      ?.name;
  Future<TmdbSeason> localSeason() async => cachedSeasonSnapshot(
        seasonNumber,
        await cacheDao.getSeasonEpisodesIgnoringTtl(showId, seasonNumber),
        name: localName,
        isLocalSnapshot: true,
        show: show,
      );
  if (detail.isLocalSnapshot) return localSeason();

  if (detail.isAnime && detail.animeSeasonsData != null) {
    final animeSeasonsData = detail.animeSeasonsData!;
    final animeSeason = animeSeasonsData
        .where((s) => s.seasonNumber == seasonNumber)
        .firstOrNull;

    if (animeSeason != null) {
      // Use AniList-aware TTL for cache check
      final animeTtl = await _courEpisodesTtl(
          ref.read(animeCacheDaoProvider), showId, animeSeason);

      final cached = await cacheDao.getFreshSeasonEpisodes(
        showId,
        seasonNumber,
        ttl: animeTtl,
      );
      if (cached.isNotEmpty) {
        return cachedSeasonSnapshot(seasonNumber, cached, name: localName);
      }

      // Cache miss: redistribute all seasons from TMDB at once
      final redistributed = await ref
          .readFuture(redistributedAnimeEpisodesProvider(showId).future);

      if (redistributed.isNotEmpty) {
        final eps = redistributed[seasonNumber] ?? [];
        if (eps.isNotEmpty) {
          return TmdbSeason(
            seasonNumber: seasonNumber,
            episodeCount: eps.length,
            episodes: eps,
          );
        }
      }

      // La redistribuzione tollera errori sorgente: uno zero non autorizza
      // a scartare la sola copia scaduta disponibile offline.
      final stale =
          await cacheDao.getSeasonEpisodesIgnoringTtl(showId, seasonNumber);
      if (stale.isNotEmpty) {
        return cachedSeasonSnapshot(seasonNumber, stale,
            name: localName, isLocalSnapshot: true);
      }
      return TmdbSeason(seasonNumber: seasonNumber, episodeCount: 0);
    }
  }

  // ── Standard TMDB path ─────────────────────────────────────────────────────

  // Anche se il numero del cour coincide con una stagione TMDB, le sue
  // coordinate non sono intercambiabili. Senza mappatura non scaricare/salvare
  // episodi grezzi nella cache normalizzata: conservare solo la copia locale.
  if (detail.isAnime) {
    final stale =
        await cacheDao.getSeasonEpisodesIgnoringTtl(showId, seasonNumber);
    if (stale.isNotEmpty) {
      return cachedSeasonSnapshot(seasonNumber, stale,
          name: localName, isLocalSnapshot: true);
    }
    return TmdbSeason(
        seasonNumber: seasonNumber, episodeCount: 0, isLocalSnapshot: true);
  }

  final ttl =
      _seasonCacheTtl(show?.tmdbStatus, seasonNumber, show?.totalSeasons);

  // Compute 09:00 airingAt for the next airing episode of this season.
  // Evaluated fresh each time (not cached) so it stays accurate as episodes air.
  final nextEp = detail.nextEpisodeToAir;
  DateTime? nextAt;
  int? nextEpNum;
  if (nextEp != null &&
      nextEp.seasonNumber == seasonNumber &&
      nextEp.airDate != null) {
    final d = DateTime.tryParse(nextEp.airDate!);
    if (d != null) {
      final candidate = DateTime(d.year, d.month, d.day, 9, 0);
      if (candidate.isAfter(DateTime.now())) {
        nextAt = candidate;
        nextEpNum = nextEp.episodeNumber;
      }
    }
  }

  TmdbEpisode injectAt(TmdbEpisode ep) {
    if (nextAt == null || ep.episodeNumber != nextEpNum) return ep;
    return TmdbEpisode(
      episodeNumber: ep.episodeNumber,
      name: ep.name,
      overview: ep.overview,
      stillPath: ep.stillPath,
      airDate: ep.airDate,
      voteAverage: ep.voteAverage,
      absoluteEpisodeNumber: ep.absoluteEpisodeNumber,
      airingAt: nextAt,
    );
  }

  final cached =
      await cacheDao.getFreshSeasonEpisodes(showId, seasonNumber, ttl: ttl);
  if (cached.isNotEmpty) {
    return TmdbSeason(
      seasonNumber: seasonNumber,
      episodeCount: cached.length,
      episodes: cachedSeasonSnapshot(seasonNumber, cached)
          .episodes!
          .map(injectAt)
          .toList(),
    );
  }

  final TmdbSeason season;
  try {
    season = await ref
        .read(tmdbServiceProvider)
        .getSeasonDetails(showId, seasonNumber);
  } catch (error) {
    if (!isRecoverableSeriesError(error)) rethrow;
    final stale =
        await cacheDao.getSeasonEpisodesIgnoringTtl(showId, seasonNumber);
    if (stale.isEmpty) rethrow;
    return cachedSeasonSnapshot(seasonNumber, stale,
        name: localName, isLocalSnapshot: true, show: show);
  }

  if (season.episodes?.isNotEmpty ?? false) {
    final now = DateTime.now();
    await cacheDao.replaceSeasonEpisodes(
      showId,
      seasonNumber,
      season.episodes!
          .map((e) => CachedEpisodesCompanion(
                tmdbShowId: Value(showId),
                seasonNumber: Value(seasonNumber),
                episodeNumber: Value(e.episodeNumber),
                name: Value(e.name),
                overview: Value(e.overview),
                stillPath: Value(e.stillPath),
                airDate: Value(e.airDate),
                voteAverage: Value(e.voteAverage),
                absoluteEpisodeNumber: const Value(null),
                airingAt: const Value(null),
                cachedAt: Value(now),
              ))
          .toList(),
    );
  }

  return TmdbSeason(
    seasonNumber: season.seasonNumber,
    episodeCount: season.episodeCount,
    name: season.name,
    episodes: season.episodes?.map(injectAt).toList(),
  );
}

// ── DB: serie tracciate (stream reattivo) ─────────────────────────────────────

// keepAlive: stato globale dell'app. Con Riverpod 3 un notifier autoDispose
// eliminato durante un await fa fallire il resto del metodo (ref/state dopo
// il dispose lanciano UnmountedRefException).
@Riverpod(keepAlive: true)
class TrackedShowsNotifier extends _$TrackedShowsNotifier {
  @override
  Stream<List<TrackedShow>> build() {
    return ref.watch(showsDaoProvider).watchAll();
  }

  Future<void> addShow(TmdbShowDetail detail) async {
    // ── Fase 1: inserimento immediato con i dati disponibili ───────────────
    // L'utente potrebbe premere "Aggiungi" prima che AniList abbia finito
    // di caricare (animeSeasonsData == null). Inseriamo subito la serie con
    // i valori TMDB grezzi per dare feedback istantaneo all'utente.
    TmdbShowDetail effectiveDetail = detail;

    // ── Fase 2: per gli anime senza dati AniList, attendiamo il caricamento ─
    // Se animeSeasonsData è null (AniList non ancora caricato), aspettiamo
    // i dati sintetici prima di salvare totali e stagioni corrette.
    // Questo è il fix critico: senza di esso totalEpisodes viene salvato
    // dal valore TMDB grezzo che può essere inferiore al totale reale
    // (TMDB raggruppa più cours in meno stagioni).
    if (detail.isAnime && detail.animeSeasonsData == null) {
      try {
        final anilistSeasons =
            await ref.readFuture(animeDataProvider(detail.id).future);
        if (anilistSeasons != null && anilistSeasons.isNotEmpty) {
          // Ricarica il detail arricchito con i dati AniList appena ottenuti
          effectiveDetail =
              await ref.readFuture(showDetailProvider(detail.id).future);
        }
      } catch (_) {
        // In caso di errore, usiamo il detail originale (TMDB grezzo).
        // syncMetadata() nella pagina dettaglio correggerà i valori appena
        // i dati AniList diventano disponibili.
      }
    }

    final hasAnimeMapping = !effectiveDetail.isAnime ||
        (effectiveDetail.animeSeasonsData?.isNotEmpty ?? false);
    final effectiveTotal =
        hasAnimeMapping ? _effectiveTotalEpisodes(effectiveDetail) : 0;
    final effectiveSeasons =
        effectiveDetail.isAnime && effectiveDetail.animeSeasonsData != null
            ? effectiveDetail.animeSeasonsData!.length
            : hasAnimeMapping
                ? effectiveDetail.numberOfSeasons
                : 0;

    final next = await _resolveNextEpisode(effectiveDetail);

    final counts = {
      if (hasAnimeMapping)
        for (final s in effectiveDetail.seasons) s.seasonNumber: s.episodeCount
    };
    await ref.read(showsDaoProvider).insertShowWithSeasons(
          TrackedShowsCompanion(
            tmdbId: Value(effectiveDetail.id),
            title: Value(effectiveDetail.name),
            overview: Value(
              (effectiveDetail.overview?.isNotEmpty ?? false)
                  ? effectiveDetail.overview
                  : null,
            ),
            posterPath: Value(effectiveDetail.posterPath),
            status: const Value(MediaStatus.watching),
            totalSeasons: Value(effectiveSeasons),
            totalEpisodes: Value(effectiveTotal),
            tmdbStatus: Value(effectiveDetail.status),
            isAnime: Value(effectiveDetail.isAnime),
            addedAt: Value(DateTime.now()),
            nextEpisodeNumber: Value(next.episode),
            nextEpisodeSeason: Value(next.season),
            nextEpisodeName: Value(next.name),
            nextEpisodeAirDate: Value(next.airDate),
          ),
          counts,
        );

    // Pianifica notifica con orario preciso per anime, 09:00 per serie normali.
    await _scheduleNotification(effectiveDetail);
  }

  Future<void> removeShow(int dbId) async {
    final show = await ref.read(showsDaoProvider).getById(dbId);
    await ref.read(showsDaoProvider).deleteShow(dbId);
    // Dopo la rimozione: una pianificazione in corso rilegge il DB e, se la
    // serie esistesse ancora, lascerebbe la sua notifica.
    if (show != null) await NotificationService.cancel(show.tmdbId);
  }

  Future<void> updateStatus(int dbId, MediaStatus status) async {
    final show = await ref.read(showsDaoProvider).getById(dbId);
    await ref.read(showsDaoProvider).updateStatus(dbId, status);
    if (show == null) return;

    if (!status.wantsEpisodeNotifications) {
      await NotificationService.cancel(show.tmdbId);
    } else {
      try {
        final detail =
            await ref.readFuture(showDetailProvider(show.tmdbId).future);
        await _scheduleNotification(detail);
      } catch (_) {
        AppToast.show('Impossibile aggiornare la notifica per ${show.title}');
      }
    }
  }

  /// Allinea i metadati salvati (totali, stagioni, prossimo episodio) al
  /// [detail] appena caricato.
  ///
  /// Non svuota le cache: è il pulsante di refresh nella pagina dettaglio a
  /// farlo quando l'utente lo chiede esplicitamente. Farlo qui significherebbe
  /// cancellare episodi e mapping AniList a ogni apertura della pagina — e
  /// quindi pagare un fetch completo (Yuna + N query AniList + stagioni TMDB)
  /// al successivo accesso alla lista.
  Future<void> syncMetadata(
    TmdbShowDetail detail,
    int dbId, {
    bool Function()? isCurrent,
  }) async {
    bool current() => ref.mounted && (isCurrent?.call() ?? true);
    if (!current()) return;
    if (detail.isLocalSnapshot) return;
    final show = await ref.read(showsDaoProvider).getById(dbId);
    if (show == null) return;

    // Per un anime la struttura in stagioni viene da AniList (un cour per
    // stagione). Se `animeSeasonsData` è null l'arricchimento non è disponibile
    // e `detail` contiene la suddivisione TMDB grezza, che raggruppa più cours:
    // scriverla sovrascriverebbe i conteggi corretti con numeri di stagione
    // incompatibili con quelli degli episodi visti (da cui "11/23", "12/24").
    // Meglio non toccare nulla e riprovare quando AniList torna disponibile.
    if (detail.isAnime && detail.animeSeasonsData == null) return;

    // Per gli anime, usa la somma degli episodi dalle stagioni sintetiche AniList
    // invece del numberOfEpisodes TMDB grezzo (che può escludere cours futuri).
    final effectiveTotal = _effectiveTotalEpisodes(detail);
    final effectiveSeasons = detail.isAnime && detail.animeSeasonsData != null
        ? detail.animeSeasonsData!.length
        : detail.numberOfSeasons;

    final next = await _resolveNextEpisode(detail);
    // Dati mancanti o scaduti non smentiscono il prossimo episodio salvato.
    final updateNext = next.isKnown || await _confirmsNoNext(detail, next);
    // Una stagione assente è sparita davvero solo se l'elenco è completo e, per
    // gli anime, non viene dalla copia AniList scaduta.
    final pruneSeasons = detail.seasons.isNotEmpty &&
        (!detail.isAnime ||
            await ref
                    .read(animeCacheDaoProvider)
                    .getFreshAnimeSeasons(detail.id) !=
                null);
    if (!current()) return;
    final db = ref.read(databaseProvider);
    await db.transaction(() async {
      if (!current()) return;
      final latest = await ref.read(showsDaoProvider).getById(dbId);
      if (!current() || latest == null || latest.tmdbId != detail.id) return;

      // Il titolo è un metadato TMDB come gli altri: va riallineato quando
      // compare una traduzione (o il fallback inglese/AniList) assente al
      // momento dell'aggiunta. Un titolo vuoto non sovrascrive quello salvato.
      final title = detail.name.isNotEmpty ? detail.name : show.title;

      if (show.title != title ||
          show.totalEpisodes != effectiveTotal ||
          show.totalSeasons != effectiveSeasons ||
          show.tmdbStatus != detail.status ||
          (updateNext &&
              (show.nextEpisodeNumber != next.episode ||
                  show.nextEpisodeSeason != next.season ||
                  show.nextEpisodeName != next.name ||
                  show.nextEpisodeAirDate != next.airDate))) {
        await ref.read(showsDaoProvider).updateShowMetadata(
              dbId,
              effectiveTotal,
              effectiveSeasons,
              detail.status,
              title: Value(title),
              nextEpisodeNumber:
                  updateNext ? Value(next.episode) : const Value.absent(),
              nextEpisodeSeason:
                  updateNext ? Value(next.season) : const Value.absent(),
              nextEpisodeName:
                  updateNext ? Value(next.name) : const Value.absent(),
              nextEpisodeAirDate:
                  updateNext ? Value(next.airDate) : const Value.absent(),
            );
      }

      final counts = {
        for (final s in detail.seasons) s.seasonNumber: s.episodeCount
      };
      final currentCounts =
          await ref.read(showsDaoProvider).getSeasonCounts(dbId);
      bool countsChanged = counts.length != currentCounts.length;
      if (!countsChanged) {
        for (final s in counts.keys) {
          if (counts[s] != currentCounts[s]) {
            countsChanged = true;
            break;
          }
        }
      }
      if (countsChanged) {
        await ref
            .read(showsDaoProvider)
            .insertSeasons(dbId, counts, prune: pruneSeasons);
        ref.invalidate(seasonEpisodeCountsProvider(dbId));
      }
    });
  }

  /// Re-schedules the notification for an already-tracked show.
  /// Safe to call multiple times (overwrites the previous notification).
  Future<void> rescheduleNotification(TmdbShowDetail detail) =>
      _scheduleNotification(detail);

  /// Aggiorna il prossimo episodio locale e riprogramma la notifica dopo il
  /// "visto". Il salvataggio dei progressi non deve dipendere dalla rete.
  Future<void> rescheduleNotificationById(int tmdbId) async {
    try {
      final show = await ref.read(showsDaoProvider).getByTmdbId(tmdbId);
      if (show == null) return;

      final animeCacheDao = ref.read(animeCacheDaoProvider);
      if (show.isAnime &&
          await animeCacheDao.getFreshAnimeSeasons(tmdbId) == null) {
        // Un provider già completato può essere ancora fermo all'episodio
        // appena uscito: rivaluta la TTL senza cancellare il fallback offline.
        ref.invalidate(rawShowDetailProvider(tmdbId));
        ref.invalidate(animeDataProvider(tmdbId));
        ref.invalidate(showDetailProvider(tmdbId));
      }

      final detail = await ref.readFuture(showDetailProvider(tmdbId).future);
      if (detail.isLocalSnapshot) return;
      if (detail.isAnime &&
          (detail.animeSeasonsData == null ||
              await animeCacheDao.getFreshAnimeSeasons(tmdbId) == null)) {
        // Il fetch può aver restituito la copia scaduta senza sollevare errori.
        // Non azzerare un prossimo episodio noto con un calendario vecchio.
        return;
      }

      // "In Uscita" legge nextEpisode* dal DB, non dal dettaglio in memoria.
      await syncMetadata(detail, show.id);
      await _scheduleNotification(detail);
    } catch (e) {
      debugPrint(
          'rescheduleNotificationById($tmdbId): aggiornamento fallito: ${e.runtimeType}');
    }
  }

  /// Fa richiedere di nuovo il dettaglio, senza svuotare le cache persistite.
  Future<void> _renewDetail(TrackedShow show) async {
    final animeExpired = show.isAnime &&
        await ref
                .read(animeCacheDaoProvider)
                .getFreshAnimeSeasons(show.tmdbId) ==
            null;
    ref.invalidate(rawShowDetailProvider(show.tmdbId));
    if (animeExpired) ref.invalidate(animeDataProvider(show.tmdbId));
    ref.invalidate(showDetailProvider(show.tmdbId));
  }

  /// Reschedules notifications for every actively-tracked show. Acts as a
  /// safety net on app startup: if a previous schedule attempt silently
  /// skipped because TMDB's `next_episode_to_air` was still pointing at the
  /// just-aired episode, this re-runs the logic with now-current data.
  Future<void>? _rescheduleInFlight;
  bool _rescheduledOnce = false;

  /// Entro questo tempo un nuovo avvio dell'app non richiede di nuovo la serie:
  /// lo stesso intervallo che separa due scansioni nello stesso processo.
  static const _recentRefresh = Duration(hours: 6);

  Future<void> rescheduleAllNotifications() =>
      _rescheduleInFlight ??= _rescheduleOnce().whenComplete(() {
        _rescheduleInFlight = null;
      });

  Future<void> _rescheduleOnce() async {
    // All'avvio le card hanno appena caricato i dettagli e la scansione li
    // riusa. Ore dopo le stesse card li tengono ancora vivi: vanno richiesti.
    final renew = _rescheduledOnce;
    _rescheduledOnce = true;
    // Questa funzione ora funge anche da background worker per aggiornare
    // il database locale (architettura offline-first).
    final shows = await ref.read(showsDaoProvider).getAll();
    final eligibleShows =
        shows.where((s) => s.status.wantsEpisodeNotifications).toList();

    final saved = await ShowRefreshLog.load();
    final log = {
      for (final show in eligibleShows)
        if (saved[show.tmdbId] case final entry?) show.tmdbId: entry,
    };

    for (int i = 0; i < eligibleShows.length; i++) {
      final show = eligibleShows[i];
      try {
        if (!renew && await _reuseRefresh(show.id, log[show.tmdbId])) continue;
        if (renew) await _renewDetail(show);
        final detail =
            await ref.readFuture(showDetailProvider(show.tmdbId).future);
        // Aggiorna anche il database con il prossimo episodio, ma non cancellare la cache!
        await syncMetadata(detail, show.id);
        final refresh = await _scheduleNotification(detail);
        if (refresh != null) {
          log[show.tmdbId] = refresh;
          await ShowRefreshLog.save(log);
        }
      } catch (_) {}

      // Attendi 2 secondi tra una serie e l'altra per non saturare la connessione
      // e non bloccare l'app se l'utente naviga nel frattempo.
      if (i < eligibleShows.length - 1) {
        await Future.delayed(const Duration(seconds: 2));
      }
    }
  }

  /// Se la serie è stata aggiornata da poco ripianifica soltanto la notifica, che
  /// Android elimina con l'arresto forzato. False se va richiesta di nuovo.
  Future<bool> _reuseRefresh(int dbId, ShowRefresh? refresh) async {
    if (refresh == null) return false;
    // La scansione può durare minuti: valgono i dati attuali.
    final show = await ref.read(showsDaoProvider).getById(dbId);
    if (show == null || !show.status.wantsEpisodeNotifications) return true;
    if (!refresh.covers(show, DateTime.now(), _recentRefresh)) return false;
    if (show.isAnime &&
        await ref
                .read(animeCacheDaoProvider)
                .getFreshAnimeSeasons(show.tmdbId) ==
            null) {
      return false;
    }
    if (refresh.season == null ||
        refresh.episode == null ||
        refresh.airDate == null) {
      return true;
    }
    await _notify(show.tmdbId, show.title, show.nextEpisodeName, refresh);
    return true;
  }

  /// Primo episodio della serie ancora da uscire, con la data più affidabile a
  /// disposizione.
  ///
  /// Anime: da AniList, con orario preciso. I cour che AniList non conosce
  /// ancora (segnaposto) usano il giorno TMDB, senza presentarlo come orario.
  ///
  /// Altre serie: da TMDB, che però resta indietro — per diverse ore dopo la
  /// messa in onda `next_episode_to_air` punta ancora all'episodio appena
  /// uscito. Un puntatore così sporca tre cose: la notifica non viene
  /// pianificata (09:00 di un giorno passato viene scartato), "In Uscita"
  /// annuncia come futuro un episodio già uscito e "Da Vedere" non riesce più a
  /// capire che l'episodio successivo non è ancora disponibile (finendo per
  /// contare una serie di cui poi non mostra nessuna card). Quindi, quando la
  /// data è già passata, cerchiamo nella stagione il primo episodio davvero
  /// futuro.
  Future<_NextEpisodeInfo> _resolveNextEpisode(TmdbShowDetail detail) async {
    final now = DateTime.now();

    if (detail.isAnime) {
      // Senza dati AniList non inventiamo un orario: le 09:00 di TMDB sono
      // sbagliate per quasi tutti gli anime (di solito escono la sera JST).
      if (detail.animeSeasonsData == null) {
        return const _NextEpisodeInfo(unavailable: true);
      }
      for (final animeSeason in detail.animeSeasonsData!) {
        final nextAiring = animeSeason.nextAiringEpisode;
        if (nextAiring != null && nextAiring.airingDateTime.isAfter(now)) {
          return _NextEpisodeInfo(
            season: animeSeason.seasonNumber,
            episode: nextAiring.episode,
            airDate: nextAiring.airingDateTime,
            exactTime: true,
          );
        }
      }
      final unmapped = firstUnairedPlaceholderEpisode(detail, now);
      if (unmapped == null) return const _NextEpisodeInfo();
      return await _firstFutureEpisode(detail.id, unmapped.$1, now) ??
          const _NextEpisodeInfo(unavailable: true);
    }

    final tmdbNext = detail.nextEpisodeToAir;
    if (tmdbNext == null) return const _NextEpisodeInfo();

    final parsed =
        tmdbNext.airDate != null ? DateTime.tryParse(tmdbNext.airDate!) : null;
    final candidate = _NextEpisodeInfo(
      season: tmdbNext.seasonNumber,
      episode: tmdbNext.episodeNumber,
      name: tmdbNext.name,
      airDate: parsed == null
          ? null
          : DateTime(parsed.year, parsed.month, parsed.day, 9, 0),
    );
    if (candidate.airDate != null && candidate.airDate!.isAfter(now)) {
      return candidate;
    }

    // Senza un episodio futuro noto teniamo il dato TMDB grezzo.
    return await _firstFutureEpisode(detail.id, tmdbNext.seasonNumber, now) ??
        candidate;
  }

  /// Primo episodio di [seasonNumber] con data futura, alle 09:00 del giorno
  /// di uscita. Null se non c'è o se la stagione non è disponibile.
  Future<_NextEpisodeInfo?> _firstFutureEpisode(
      int tmdbId, int seasonNumber, DateTime now) async {
    try {
      final season = await ref.readFuture(seasonDetailProvider(
        showId: tmdbId,
        seasonNumber: seasonNumber,
      ).future);

      TmdbEpisode? futureEp;
      DateTime? futureAt;
      for (final ep in season.episodes ?? const <TmdbEpisode>[]) {
        if (ep.airDate == null) continue;
        final ad = DateTime.tryParse(ep.airDate!);
        if (ad == null) continue;
        final scheduledAt = DateTime(ad.year, ad.month, ad.day, 9, 0);
        if (!scheduledAt.isAfter(now)) continue;
        if (futureEp == null || ep.episodeNumber < futureEp.episodeNumber) {
          futureEp = ep;
          futureAt = scheduledAt;
        }
      }

      if (futureEp != null) {
        return _NextEpisodeInfo(
          season: seasonNumber,
          episode: futureEp.episodeNumber,
          name: futureEp.name,
          airDate: futureAt,
        );
      }
    } catch (_) {
      // Rete assente o stagione non disponibile.
    }
    return null;
  }

  /// L'assenza di un episodio in [next] è una conferma, non un dato mancante?
  /// Un calendario AniList scaduto non dimostra che l'episodio sia sparito.
  Future<bool> _confirmsNoNext(
          TmdbShowDetail detail, _NextEpisodeInfo next) async =>
      !next.unavailable &&
      (!detail.isAnime ||
          await ref
                  .read(animeCacheDaoProvider)
                  .getFreshAnimeSeasons(detail.id) !=
              null);

  /// Restituisce l'aggiornamento da registrare, null se i dati erano incompleti
  /// o la serie non ammette notifiche.
  Future<ShowRefresh?> _scheduleNotification(TmdbShowDetail detail) async {
    if (detail.isLocalSnapshot) return null;
    final next = await _resolveNextEpisode(detail);
    if (!ref.mounted) return null;
    // Il dettaglio può essere arrivato molto dopo: fa fede lo stato attuale.
    if (!await _wantsNotifications(detail.id)) {
      await NotificationService.cancel(detail.id, automatic: true);
      return null;
    }
    final complete = await _confirmsNoNext(detail, next);
    if (!next.isKnown || next.airDate == null) {
      if (!complete) return null;
      await NotificationService.cancel(detail.id, automatic: true);
      return ShowRefresh(
          at: DateTime.now(), season: next.season, episode: next.episode);
    }

    String? seasonName;
    final season =
        detail.seasons.where((s) => s.seasonNumber == next.season).firstOrNull;
    if (season != null && season.name != null) {
      seasonName = season.name!.split(' · ').first.trim();
    }

    final refresh = ShowRefresh(
      at: DateTime.now(),
      season: next.season,
      episode: next.episode,
      airDate: next.airDate,
      exactTime: next.exactTime,
      seasonName: seasonName,
      posterPath: detail.posterPath,
    );
    await _notify(detail.id, detail.name, next.name, refresh);
    return complete ? refresh : null;
  }

  /// Pianifica l'episodio di [next], che deve essere completo di data.
  Future<void> _notify(int tmdbId, String showTitle, String? episodeName,
      ShowRefresh next) async {
    await NotificationService.schedule(
      tmdbId: tmdbId,
      showTitle: showTitle,
      seasonNumber: next.season!,
      episodeNumber: next.episode!,
      episodeName: episodeName ?? '',
      airDate: next.airDate!,
      // Solo AniList conosce l'ora esatta; per TMDB resta la convenzione 09:00.
      useExactTime: next.exactTime,
      seasonName: next.seasonName,
      posterUrl: next.posterPath == null
          ? null
          : '$kTmdbImageBase/w342${next.posterPath}',
    );
    // La locandina può richiedere secondi: lo stato può essere cambiato intanto.
    if (ref.mounted && !await _wantsNotifications(tmdbId)) {
      await NotificationService.cancel(tmdbId, automatic: true);
    }
  }

  Future<bool> _wantsNotifications(int tmdbId) async {
    final show = await ref.read(showsDaoProvider).getByTmdbId(tmdbId);
    return show?.status.wantsEpisodeNotifications ?? false;
  }
}

// ── DB: episodi visti ─────────────────────────────────────────────────────────

@riverpod
Stream<Map<int, Set<int>>> watchedEpisodesBySeason(
  Ref ref,
  int dbShowId,
) {
  return ref
      .watch(showsDaoProvider)
      .watchEpisodesByShow(dbShowId)
      .map((episodes) {
    final result = <int, Set<int>>{};
    for (final ep in episodes.where((e) => e.watched)) {
      result.putIfAbsent(ep.seasonNumber, () => {}).add(ep.episodeNumber);
    }
    return result;
  });
}

@riverpod
Stream<int> watchedCount(Ref ref, int dbShowId) {
  return ref
      .watch(showsDaoProvider)
      .watchEpisodesByShow(dbShowId)
      .map((eps) => eps.where((e) => e.watched).length);
}

final allSeasonEpisodeCountsProvider =
    StreamProvider.autoDispose<Map<int, Map<int, int>>>((ref) {
  return ref.watch(showsDaoProvider).watchSeasonCounts();
});

@riverpod
Future<Map<int, int>> seasonEpisodeCounts(
  Ref ref,
  int dbShowId,
) async {
  final counts = await ref.watch(allSeasonEpisodeCountsProvider.future);
  return counts[dbShowId] ?? {};
}

@riverpod
Stream<List<ShowWithWatchedEpisodes>> watchingShowsWithEpisodes(Ref ref) {
  return ref.watch(showsDaoProvider).watchWatchingShowsWithEpisodes();
}

// ── Lista "Da Vedere" ─────────────────────────────────────────────────────────

/// Serie in visione che hanno davvero qualcosa da guardare (o un riepilogo da
/// mostrare, per le serie terminate e viste tutte).
///
/// È l'unica autorità sulla visibilità: la lista che ne deriva e il numero
/// nell'intestazione ("Da Vedere (n)") sono lo stesso dato, e `NextEpisodeCard`
/// applica le stesse regole (`watch_next_rules.dart`) sugli stessi input, quindi
/// non può contarsi una card che poi si nasconde.
///
/// Lavora solo su dati locali — DB, cache episodi TMDB, cache AniList — così la
/// lista compare anche offline e non paghiamo richieste di rete per contarla.
// Le letture bulk sono one-shot, ma il refresh della cache deve far rivalutare
// la lista anche quando i campi denormalizzati della serie non cambiano.
final watchNextCacheRevisionProvider =
    StreamProvider.autoDispose<int>((ref) async* {
  final db = ref.watch(databaseProvider);
  var revision = 0;
  yield revision;
  await for (final _ in db.tableUpdates(TableUpdateQuery.onAllTables([
    db.cachedEpisodes,
    db.animeSeasonCache,
  ]))) {
    yield ++revision;
  }
});

final visibleWatchingShowsProvider =
    FutureProvider.autoDispose<List<ShowWithWatchedEpisodes>>((ref) async {
  ref.watch(foregroundRevisionProvider);
  await ref.watch(watchNextCacheRevisionProvider.future);
  final watching = await ref.watch(watchingShowsWithEpisodesProvider.future);
  if (watching.isEmpty) return [];

  final cacheDao = ref.read(cacheDaoProvider);
  final countsByShow = await ref.watch(allSeasonEpisodeCountsProvider.future);
  final animeByShow = await ref
      .read(animeCacheDaoProvider)
      .getStaleAnimeSeasonsForShows(
          watching.where((s) => s.show.isAnime).map((s) => s.show.tmdbId));
  final targets = <int, (int, int)>{};
  for (final data in watching) {
    final anime = animeByShow[data.show.tmdbId];
    targets[data.show.id] = computeNextToWatch(
      data.watchedBySeason,
      countsByShow[data.show.id] ?? {},
      animeSeasonsData: anime == null || anime.isEmpty ? null : anime,
    );
  }
  final summaries = await cacheDao.getEpisodeSummaries([
    for (final data in watching)
      (data.show.tmdbId, targets[data.show.id]!.$1, targets[data.show.id]!.$2),
  ]);
  final visible = <ShowWithWatchedEpisodes>[];

  for (final showData in watching) {
    final show = showData.show;
    final watched = showData.watchedBySeason;
    final watchedCount = showData.watchedCount;
    final seasonCounts = countsByShow[show.id] ?? <int, int>{};

    // Tutte le cour, anche scadute: nessuna degradazione alla numerazione TMDB.
    final anime = animeByShow[show.tmdbId];
    final animeSeasonsData = anime == null || anime.isEmpty ? null : anime;
    final (nextSeason, nextEp) = targets[show.id]!;

    // L'episodio successivo è già andato in onda? Stessa precedenza di fonti
    // della card (AniList → TMDB → soli dati locali). Il verdetto TMDB arriva
    // dagli episodi in cache, che è ciò che la card stessa vedrà.
    final summary = summaries[(show.tmdbId, nextSeason, nextEp)]!;
    final cachedEpisodes = summary.targetEpisodes;
    final hasAired = resolveHasAired(
      show: show,
      dbSeasonCounts: seasonCounts,
      season: nextSeason,
      episode: nextEp,
      animeSeasonsData: animeSeasonsData,
      airedPerTmdb: airedPerCachedEpisodes(cachedEpisodes, nextEp),
    );

    // Ha visto tutto quello che esiste? Per gli anime con dati AniList non ci
    // fidiamo di `watchedCount >= totalEpisodes` (il totale può includere cours
    // con episodeCount ignoto): decide la struttura in cours.
    final lastWatchedSeason =
        watched.keys.isEmpty ? 0 : watched.keys.reduce((a, b) => a > b ? a : b);
    final isCompleted = animeSeasonsData != null
        ? (!summary.hasSeason &&
            !hasLaterUpcomingAnimeSeason(animeSeasonsData, lastWatchedSeason))
        : (show.totalEpisodes != null && watchedCount >= show.totalEpisodes!);

    if (isCompleted && !hasAired) {
      // Serie terminata e vista tutta: la card mostra il riepilogo con
      // "Segna come Completata". Altrimenti aspetta nuovi episodi, niente card.
      final isTerminata =
          show.tmdbStatus == 'Ended' || show.tmdbStatus == 'Canceled';
      if (isTerminata) visible.add(showData);
      continue;
    }

    // Episodio non ancora uscito: l'utente è in pari, comparirà in "In Uscita".
    if (!hasAired) continue;

    visible.add(showData.withNextAiredAt(episodeAiredAt(
      show: show,
      season: nextSeason,
      episode: nextEp,
      cached: cachedEpisodes,
      animeSeasonsData: animeSeasonsData,
    )));
  }

  return visible;
});

// ── Prossimi episodi in uscita ────────────────────────────────────────────────

@riverpod
Future<List<UpcomingEpisodeInfo>> upcomingEpisodes(Ref ref) async {
  ref.watch(foregroundRevisionProvider);
  final shows = await ref.watch(trackedShowsProvider.future);

  final today = DateTime.now();
  final todayMidnight = DateTime(today.year, today.month, today.day);

  final watchingShows =
      shows.where((s) => s.status == MediaStatus.watching).toList();

  final results = <UpcomingEpisodeInfo>[];
  final animeByShow = await ref
      .read(animeCacheDaoProvider)
      .getStaleAnimeSeasonsForShows(
          watchingShows.where((s) => s.isAnime).map((s) => s.tmdbId));

  for (final show in watchingShows) {
    if (show.nextEpisodeAirDate == null ||
        show.nextEpisodeSeason == null ||
        show.nextEpisodeNumber == null) {
      continue;
    }

    final airMidnight = DateTime(show.nextEpisodeAirDate!.year,
        show.nextEpisodeAirDate!.month, show.nextEpisodeAirDate!.day);

    if (airMidnight.isBefore(todayMidnight)) {
      continue;
    }

    results.add(UpcomingEpisodeInfo(
      show: show,
      episode: TmdbNextEpisode(
        seasonNumber: show.nextEpisodeSeason!,
        episodeNumber: show.nextEpisodeNumber!,
        name: show.nextEpisodeName ?? '',
        airDate: show.nextEpisodeAirDate!.toIso8601String(),
      ),
      airDate: airMidnight,
      // Un cour segnaposto ha solo il giorno TMDB: nessun orario da mostrare.
      preciseAirTime: show.isAnime &&
              !isPlaceholderCour(
                  animeByShow[show.tmdbId], show.nextEpisodeSeason!)
          ? show.nextEpisodeAirDate
          : null,
      seasonName: null,
    ));
  }

  results.sort((a, b) => a.airDate.compareTo(b.airDate));
  return results;
}
