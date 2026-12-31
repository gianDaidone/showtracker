import 'dart:convert';

import 'package:http/http.dart' as http;

import 'anilist_queue.dart';
import 'models/anilist_media.dart';
import '../../../core/network/api_request.dart';

/// Richiesta AniList non riuscita: non dice nulla sull'esistenza del titolo.
class AniListRequestException implements Exception {
  const AniListRequestException();

  @override
  String toString() => 'Richiesta AniList non riuscita.';
}

class AniListService {
  static const _endpoint = 'https://graphql.anilist.co';
  static const int _maxRetries = 2;
  static const int _maxRetryAfterSeconds = 60;

  final AniListQueue _queue = AniListQueue();
  final http.Client _client;

  AniListService({http.Client? client}) : _client = client ?? http.Client();

  // ── Queries ───────────────────────────────────────────────────────────────

  static const _detailsQuery = r'''
query($id: Int) {
  Media(id: $id, type: ANIME) {
    id
    title { romaji english }
    status
    format
    episodes
    season
    seasonYear
    averageScore
    nextAiringEpisode { episode airingAt timeUntilAiring }
    streamingEpisodes { title thumbnail }
  }
}
''';

  static const _searchQuery = r'''
query($search: String) {
  Page(perPage: 10) {
    media(search: $search, type: ANIME, format_in: [TV, TV_SHORT]) {
      id
      title { romaji english }
      status
      format
      episodes
      season
      seasonYear
      startDate { year month day }
      averageScore
      nextAiringEpisode { episode airingAt timeUntilAiring }
      streamingEpisodes { title thumbnail }
    }
  }
}
''';

  // ── Public API ────────────────────────────────────────────────────────────

  /// Restituisce null solo se AniList conferma che [id] non esiste; una
  /// richiesta fallita solleva [AniListRequestException].
  Future<AniListMedia?> fetchById(int id) {
    return _queue.enqueue(() async {
      final body = await _graphql(_detailsQuery, {'id': id});
      return body == null ? null : AniListMedia.fromGraphqlResponse(body);
    });
  }

  /// Serie TV che corrispondono a [title], in ordine di rilevanza AniList.
  ///
  /// Restituisce tutti i candidati e non solo il primo: titoli come
  /// "ブラッククローバー" corrispondono sia alla serie originale sia ai suoi
  /// seguiti, ed è il chiamante a sapere quale cerca. Una lista vuota significa
  /// nessun risultato: se la ricerca fallisce solleva [AniListRequestException].
  Future<List<AniListMedia>> searchByTitle(String title) {
    return _queue.enqueue(() async {
      final body = await _graphql(_searchQuery, {'search': title});
      if (body == null) return const <AniListMedia>[];
      return AniListMedia.listFromGraphqlPageResponse(body) ??
          const <AniListMedia>[];
    });
  }

  /// Fetches up to [ids.length] entries, with the queue's built-in concurrency limit.
  ///
  /// Omette gli ID inesistenti, ma fallisce se fallisce anche una sola
  /// richiesta: un elenco incompleto sposterebbe la numerazione dei cour.
  Future<List<AniListMedia>> fetchBatch(List<int> ids) async {
    final futures = ids.map(fetchById).toList();
    final results = await Future.wait(futures, eagerError: false);
    return results.whereType<AniListMedia>().toList();
  }

  void dispose() {
    _queue.dispose();
    _client.close();
  }

  // ── Internal ──────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>?> _graphql(
    String query,
    Map<String, dynamic> variables, {
    int attempt = 0,
  }) async {
    final body = jsonEncode({'query': query, 'variables': variables});
    http.Response response;
    try {
      response = await apiRequest(
        _client,
        'POST',
        Uri.parse(_endpoint),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json'
        },
        body: body,
      );
    } catch (_) {
      throw const AniListRequestException();
    }

    // Honor the server delay in full, or stop and let the caller use its fallback.
    if (response.statusCode == 429 && attempt < _maxRetries) {
      final header = response.headers['retry-after'];
      final retryAfter = header == null ? 10 : int.tryParse(header.trim());
      if (retryAfter == null ||
          retryAfter < 0 ||
          retryAfter > _maxRetryAfterSeconds) {
        throw const AniListRequestException();
      }
      await Future.delayed(Duration(seconds: retryAfter));
      return _graphql(query, variables, attempt: attempt + 1);
    }

    // AniList risponde 404 quando il media richiesto non esiste.
    if (response.statusCode == 404) return null;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw const AniListRequestException();
    }

    final Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw const AniListRequestException();
    }
    if (decoded['errors'] != null) throw const AniListRequestException();
    return decoded;
  }
}
