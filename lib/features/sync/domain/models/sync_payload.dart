import '../../utils/sync_validation.dart';

class SyncPayload {
  final int version;
  final Map<String, ShowSyncData> shows; // key: tmdbId
  final Map<String, GameSyncData> games; // key: rawgId
  final Map<String, MovieSyncData> movies; // key: tmdbId

  SyncPayload({
    this.version = 1,
    required this.shows,
    required this.games,
    required this.movies,
  });

  Map<String, dynamic> toJson() => {
        if (version > 1) 'v': version,
        if (shows.isNotEmpty) 's': shows.map((k, v) => MapEntry(k, v.toJson())),
        if (games.isNotEmpty) 'g': games.map((k, v) => MapEntry(k, v.toJson())),
        if (movies.isNotEmpty)
          'm': movies.map((k, v) => MapEntry(k, v.toJson())),
      };

  factory SyncPayload.fromJson(Map<String, dynamic> json) {
    validateSyncJson(json);
    return SyncPayload(
      version: json['v'] as int? ?? 1,
      shows: (json['s'] as Map<String, dynamic>?)?.map(
            (k, v) => MapEntry(k, ShowSyncData.fromJson(v)),
          ) ??
          {},
      games: (json['g'] as Map<String, dynamic>?)?.map(
            (k, v) => MapEntry(k, GameSyncData.fromJson(v)),
          ) ??
          {},
      movies: (json['m'] as Map<String, dynamic>?)?.map(
            (k, v) => MapEntry(k, MovieSyncData.fromJson(v)),
          ) ??
          {},
    );
  }
}

class ShowSyncData {
  final String? coordinates;
  final Map<String, int> courIds;
  final String status;
  final int updatedAt;
  final Map<String, String>
      eps; // season -> episodes range (e.g. "1": "1-10,12")

  /// Voto personale 0–10; solo nei payload v3.
  final double? rating;

  ShowSyncData({
    this.coordinates,
    this.courIds = const {},
    required this.status,
    required this.updatedAt,
    required this.eps,
    this.rating,
  });

  ShowSyncData withEpisodes(Map<String, String> eps) => ShowSyncData(
        coordinates: coordinates,
        courIds: courIds,
        status: status,
        updatedAt: updatedAt,
        eps: eps,
        rating: rating,
      );

  Map<String, dynamic> toJson() => {
        if (coordinates != null) 'c': coordinates,
        if (courIds.isNotEmpty) 'a': courIds,
        'st': status,
        'u': updatedAt,
        if (eps.isNotEmpty) 'e': eps,
        if (rating != null) 'r': rating,
      };

  factory ShowSyncData.fromJson(Map<String, dynamic> json) => ShowSyncData(
        coordinates: json['c'] as String?,
        courIds: (json['a'] as Map<String, dynamic>?)?.map(
              (k, v) => MapEntry(k, v as int),
            ) ??
            const {},
        status: json['st'] as String,
        updatedAt: json['u'] as int,
        eps: (json['e'] as Map<String, dynamic>?)?.map(
              (k, v) => MapEntry(k, v as String),
            ) ??
            {},
        rating: (json['r'] as num?)?.toDouble(),
      );
}

class GameSyncData {
  final String status;
  final int updatedAt;

  /// Voto personale 0–10; solo nei payload v3.
  final double? rating;

  GameSyncData({
    required this.status,
    required this.updatedAt,
    this.rating,
  });

  Map<String, dynamic> toJson() => {
        'st': status,
        'u': updatedAt,
        if (rating != null) 'r': rating,
      };

  factory GameSyncData.fromJson(Map<String, dynamic> json) => GameSyncData(
        status: json['st'] as String,
        updatedAt: json['u'] as int,
        rating: (json['r'] as num?)?.toDouble(),
      );
}

class MovieSyncData {
  final String status;
  final int updatedAt;

  /// Voto personale 0–10; solo nei payload v3.
  final double? rating;

  MovieSyncData({
    required this.status,
    required this.updatedAt,
    this.rating,
  });

  Map<String, dynamic> toJson() => {
        'st': status,
        'u': updatedAt,
        if (rating != null) 'r': rating,
      };

  factory MovieSyncData.fromJson(Map<String, dynamic> json) => MovieSyncData(
        status: json['st'] as String,
        updatedAt: json['u'] as int,
        rating: (json['r'] as num?)?.toDouble(),
      );
}
