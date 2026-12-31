import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:http/http.dart' as http;

import '../../../core/paged_search.dart';
import '../../../core/network/api_request.dart';
import 'models/tmdb_show.dart';
import 'models/tmdb_show_detail.dart';
import 'models/tmdb_season.dart';
import 'models/tmdb_episode.dart';
import 'models/normalized_anime_season.dart';
import '../../movies/data/models/tmdb_movie.dart';
import '../../movies/data/models/tmdb_movie_detail.dart';

class TmdbService {
  static const _base = 'https://api.themoviedb.org/3';
  final http.Client _client;

  TmdbService(this._client);

  Uri _uri(String path, [Map<String, String>? params]) {
    // La gestione dell'api_key e del session_id ora è delegata al TmdbInterceptor.
    return Uri.parse('$_base$path').replace(
      queryParameters: params,
    );
  }

  Future<Map<String, dynamic>> _get(Uri uri) async {
    final response = await apiRequest(_client, 'GET', uri);

    if (response.statusCode >= 500) {
      throw TmdbException(
        'Il servizio TMDB è temporaneamente non disponibile (Errore ${response.statusCode}). Riprova più tardi.',
        statusCode: response.statusCode,
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      // Il corpo spiega il motivo (`status_message`, es. chiave non valida o
      // sessione scaduta) e non contiene credenziali: l'URL sì, quindi solo il path.
      debugPrint('TMDB HTTP ${response.statusCode}');
      throw TmdbException(
        'Errore TMDB ${response.statusCode}: ${response.reasonPhrase ?? ""}',
        statusCode: response.statusCode,
      );
    }

    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<SearchPage<TmdbShow>> searchShows(String query, {int page = 1}) async {
    final data = await _get(
      _uri(
          '/search/tv', {'query': query, 'language': 'it-IT', 'page': '$page'}),
    );
    return _searchPage(data, TmdbShow.fromJson);
  }

  // ── Da scoprire (schermata Cerca vuota) ─────────────────────────────────

  Future<SearchPage<TmdbShow>> trendingShows({int page = 1}) async {
    final data = await _get(
      _uri('/trending/tv/week', {'language': 'it-IT', 'page': '$page'}),
    );
    return _searchPage(data, TmdbShow.fromJson);
  }

  Future<SearchPage<TmdbShow>> topRatedShows({int page = 1}) async {
    final data = await _get(
      _uri('/tv/top_rated', {'language': 'it-IT', 'page': '$page'}),
    );
    return _searchPage(data, TmdbShow.fromJson);
  }

  /// Solo la prima pagina: basta per unire i consigli di più serie.
  Future<List<TmdbShow>> showRecommendations(int id) async {
    final data = await _get(
      _uri('/tv/$id/recommendations', {'language': 'it-IT'}),
    );
    return _searchPage(data, TmdbShow.fromJson).items;
  }

  /// TMDB pagina le ricerche a 20 risultati; `total_pages` dice se ce ne sono altri.
  static SearchPage<T> _searchPage<T>(
    Map<String, dynamic> data,
    T Function(Map<String, dynamic>) fromJson,
  ) {
    final page = data['page'] as int? ?? 1;
    final totalPages = data['total_pages'] as int? ?? page;
    return SearchPage(
      items: ((data['results'] as List<dynamic>?) ?? [])
          .map((e) => fromJson(e as Map<String, dynamic>))
          .toList(),
      hasMore: page < totalPages,
      totalCount: data['total_results'] as int?,
    );
  }

  Future<TmdbShowDetail> getShowDetails(int id) async {
    final results = await Future.wait([
      _get(_uri('/tv/$id', {'language': 'it-IT'})),
      _get(_uri('/tv/$id', {'language': 'en-US'})),
    ]);
    return TmdbShowDetail.fromJson(results[0], en: results[1]);
  }

  Future<TmdbSeason> getSeasonDetails(int showId, int seasonNumber) async {
    final results = await Future.wait([
      _get(_uri('/tv/$showId/season/$seasonNumber', {'language': 'it-IT'})),
      _get(_uri('/tv/$showId/season/$seasonNumber', {'language': 'en-US'})),
    ]);
    final season = TmdbSeason.fromDetailJson(results[0], en: results[1]);
    if (season.episodes?.isNotEmpty == true) return season;

    // TMDB può servire per giorni una copia vecchia e vuota di
    // /season/{n} mentre i singoli episodi rispondono già: è successo con la
    // Stagione 2 di Black Clover (73223) dopo che gli episodi sono stati
    // spostati dalla voce 336735. Una stagione davvero vuota costa solo il
    // 404 dell'episodio 1.
    final episodes = await _getEpisodesOneByOne(showId, seasonNumber);
    if (episodes.isEmpty) return season;
    return TmdbSeason(
      seasonNumber: season.seasonNumber,
      episodeCount: episodes.length,
      posterPath: season.posterPath,
      name: season.name,
      episodes: episodes,
    );
  }

  static const _episodeProbeBatch = 5;
  static const _episodeProbeMax = 100;

  /// Scarica gli episodi di una stagione uno alla volta (a gruppi di
  /// [_episodeProbeBatch]) finché TMDB risponde 404. Gli errori diversi dal
  /// 404 vengono propagati: una lista parziale finirebbe in cache come se
  /// fosse completa.
  Future<List<TmdbEpisode>> _getEpisodesOneByOne(
      int showId, int seasonNumber) async {
    Future<TmdbEpisode?> fetch(int n) async {
      final path = '/tv/$showId/season/$seasonNumber/episode/$n';
      try {
        final results = await Future.wait([
          _get(_uri(path, {'language': 'it-IT'})),
          _get(_uri(path, {'language': 'en-US'})),
        ]);
        return TmdbEpisode.fromJson(results[0], en: results[1]);
      } on TmdbException catch (e) {
        if (e.isNotFound) return null;
        rethrow;
      }
    }

    final episodes = <TmdbEpisode>[];
    for (var first = 1;
        first <= _episodeProbeMax;
        first += _episodeProbeBatch) {
      final batch = await Future.wait([
        for (var n = first; n < first + _episodeProbeBatch; n++) fetch(n),
      ]);
      for (final ep in batch) {
        if (ep == null) return episodes;
        episodes.add(ep);
      }
    }
    return episodes;
  }

  // ── Anime: redistribuisce gli episodi TMDB per stagione AniList ────────────

  /// Se una stagione TMDB non si scarica, la numerazione assoluta delle
  /// successive non è nota: i loro episodi hanno `absoluteEpisodeNumber` nullo,
  /// nessun titolo di riserva e non vanno salvati.
  Future<Map<int, List<TmdbEpisode>>> getAnimeEpisodesBySeason(
    int tmdbId,
    List<NormalizedAnimeSeason> animeSeasonsData,
  ) async {
    if (animeSeasonsData.isEmpty) return {};

    // 1. Fetch TMDB seasons
    final tmdbSeasonsMap = <int, List<TmdbEpisode>>{};
    final failedSeasons = <int>{};
    final tmdbSeasonsToFetch =
        animeSeasonsData.map((s) => s.tmdbSeasonNumber).toSet();

    await Future.wait(tmdbSeasonsToFetch.map((tmdbSeasonNum) async {
      try {
        final season = await getSeasonDetails(tmdbId, tmdbSeasonNum);
        if (season.episodes != null) {
          tmdbSeasonsMap[tmdbSeasonNum] =
              season.episodes!.where((e) => e.episodeNumber > 0).toList();
        }
      } catch (e) {
        // Una stagione che su TMDB non esiste non è un errore momentaneo.
        if (e is! TmdbException || !e.isNotFound) {
          failedSeasons.add(tmdbSeasonNum);
        }
      }
    }));

    if (tmdbSeasonsMap.isEmpty) return {};

    // 2. Build streaming episode title map
    final titleMap = <int, String>{};
    int absoluteIdx = 1;
    for (final animeSeason in animeSeasonsData) {
      for (final streamEp in animeSeason.streamingEpisodes) {
        if (streamEp.title == null) continue;
        final parsed = _parseStreamingTitle(streamEp.title!);
        if (parsed != null) {
          titleMap[parsed.$1] = parsed.$2;
        }
      }
    }

    // 3. Smart group AniList seasons to TMDB seasons to handle OVA discrepancies
    final adjustedCounts = <int, int>{};

    // Group AniList seasons by tmdbSeasonNumber
    final groupedAniSeasons = <int, List<NormalizedAnimeSeason>>{};
    for (final s in animeSeasonsData) {
      groupedAniSeasons.putIfAbsent(s.tmdbSeasonNumber, () => []).add(s);
    }

    for (final entry in groupedAniSeasons.entries) {
      final tmdbSeasonNum = entry.key;
      final aniGroup = entry.value;
      final tmdbEpsCount = tmdbSeasonsMap[tmdbSeasonNum]?.length ?? 0;

      int groupSum = aniGroup.fold(0, (sum, s) => sum + s.episodeCount);

      if (tmdbEpsCount > 0 && groupSum > 0) {
        if (groupSum == tmdbEpsCount || (groupSum - tmdbEpsCount).abs() <= 2) {
          int diff = tmdbEpsCount - groupSum;
          for (int j = 0; j < aniGroup.length; j++) {
            final s = aniGroup[j];
            if (j == 0) {
              adjustedCounts[s.seasonNumber] = s.episodeCount + diff;
            } else {
              adjustedCounts[s.seasonNumber] = s.episodeCount;
            }
          }
          continue;
        }
      }

      for (final s in aniGroup) {
        adjustedCounts[s.seasonNumber] = s.episodeCount;
      }
    }

    // 4. Distribute TMDB episodes into AniList seasons by matching tmdbSeasonNumber
    final result = <int, List<TmdbEpisode>>{};
    absoluteIdx = 1;
    var numberingKnown = true;

    for (final entry in groupedAniSeasons.entries) {
      final tmdbSeasonNum = entry.key;
      final aniSeasons = entry.value;
      final tmdbEpisodes = tmdbSeasonsMap[tmdbSeasonNum] ?? <TmdbEpisode>[];
      if (failedSeasons.contains(tmdbSeasonNum)) numberingKnown = false;

      var offset = 0;
      for (var i = 0; i < aniSeasons.length; i++) {
        final animeSeason = aniSeasons[i];
        int count = adjustedCounts[animeSeason.seasonNumber] ??
            animeSeason.episodeCount;

        // Se non conosciamo la durata (0) o se è l'ultimo cour del gruppo,
        // assegniamo tutti gli episodi rimanenti.
        if (count == 0 || i == aniSeasons.length - 1) {
          count = tmdbEpisodes.length - offset;
        }

        // Se abbiamo bisogno di più episodi di quelli disponibili, prendiamo solo il rimanente.
        if (count < 0) count = 0;
        final actualTake = (offset + count <= tmdbEpisodes.length)
            ? count
            : tmdbEpisodes.length - offset;

        final slice = tmdbEpisodes.skip(offset).take(actualTake).toList();
        final episodes = <TmdbEpisode>[];

        for (var j = 0; j < slice.length; j++) {
          final original = slice[j];
          final relativeNum = j + 1;

          var name = original.name;
          if (numberingKnown && _isPlaceholderTitle(name)) {
            final realTitle = titleMap[absoluteIdx];
            if (realTitle != null && realTitle.isNotEmpty) {
              name = realTitle;
            }
          }

          DateTime? airingAt;
          final nextAiring = animeSeason.nextAiringEpisode;
          if (nextAiring != null && relativeNum == nextAiring.episode) {
            airingAt = nextAiring.airingDateTime;
          }

          episodes.add(TmdbEpisode(
            episodeNumber: relativeNum,
            name: name,
            overview: original.overview,
            stillPath: original.stillPath,
            airDate: original.airDate,
            voteAverage: original.voteAverage,
            absoluteEpisodeNumber: numberingKnown ? absoluteIdx : null,
            airingAt: airingAt,
          ));

          absoluteIdx++;
        }

        result[animeSeason.seasonNumber] = episodes;
        offset += actualTake;
      }
    }

    return result;
  }

  // ── Title parsing helpers ─────────────────────────────────────────────────

  static final _placeholderRe =
      RegExp(r'^Episod(?:io|e)\s+\d+$', caseSensitive: false);

  static final _streamingTitleRe =
      RegExp(r'^E?pisode?\s*(\d+)\s*[-–]\s*(.+)$', caseSensitive: false);

  static bool _isPlaceholderTitle(String name) =>
      _placeholderRe.hasMatch(name.trim());

  /// Returns (episodeNumber, realTitle) or null if the format is not recognized.
  static (int, String)? _parseStreamingTitle(String title) {
    final match = _streamingTitleRe.firstMatch(title.trim());
    if (match == null) return null;
    final num = int.tryParse(match.group(1)!);
    final realTitle = match.group(2)?.trim();
    if (num == null || realTitle == null || realTitle.isEmpty) return null;
    return (num, realTitle);
  }

  // ── Film ──────────────────────────────────────────────────────────────────

  Future<SearchPage<TmdbMovie>> searchMovies(String query,
      {int page = 1}) async {
    final data = await _get(
      _uri('/search/movie', {
        'query': query,
        'language': 'it-IT',
        'include_adult': 'false',
        'page': '$page',
      }),
    );
    return _searchPage(data, TmdbMovie.fromJson);
  }

  Future<SearchPage<TmdbMovie>> trendingMovies({int page = 1}) async {
    final data = await _get(
      _uri('/trending/movie/week', {'language': 'it-IT', 'page': '$page'}),
    );
    return _searchPage(data, TmdbMovie.fromJson);
  }

  Future<SearchPage<TmdbMovie>> topRatedMovies({int page = 1}) async {
    final data = await _get(
      _uri('/movie/top_rated', {'language': 'it-IT', 'page': '$page'}),
    );
    return _searchPage(data, TmdbMovie.fromJson);
  }

  /// Solo la prima pagina, come [showRecommendations].
  Future<List<TmdbMovie>> movieRecommendations(int id) async {
    final data = await _get(
      _uri('/movie/$id/recommendations', {'language': 'it-IT'}),
    );
    return _searchPage(data, TmdbMovie.fromJson).items;
  }

  final _moviesInFlight = <int, Future<TmdbMovieDetail>>{};

  Future<TmdbMovieDetail> getMovieDetails(int id) =>
      _moviesInFlight.putIfAbsent(
          id,
          () => _fetchMovieDetails(id).whenComplete(() {
                _moviesInFlight.remove(id);
              }));

  Future<TmdbMovieDetail> _fetchMovieDetails(int id) async {
    final results = await Future.wait([
      _get(_uri('/movie/$id', {'language': 'it-IT'})),
      _get(_uri('/movie/$id', {'language': 'en-US'})),
    ]);
    return TmdbMovieDetail.fromJson(results[0], en: results[1]);
  }
}

class TmdbException implements Exception {
  final String message;
  final int? statusCode;
  TmdbException(this.message, {this.statusCode});

  /// La risorsa non esiste (più) su TMDB: capita quando una voce viene
  /// eliminata o unita a un'altra, come la seconda stagione di Black Clover
  /// (336735) confluita in Black Clover (73223).
  bool get isNotFound => statusCode == 404;

  @override
  String toString() => message;
}
