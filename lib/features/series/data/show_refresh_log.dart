import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:path_provider/path_provider.dart';

import '../../../core/database/app_database.dart';

/// Ultimo aggiornamento completo di una serie, con ciò che serve a ripianificare
/// la stessa notifica senza rete e che il DB non conserva.
class ShowRefresh {
  final DateTime at;
  final int? season;
  final int? episode;
  final DateTime? airDate;
  final bool exactTime;
  final String? seasonName;
  final String? posterPath;

  const ShowRefresh({
    required this.at,
    this.season,
    this.episode,
    this.airDate,
    this.exactTime = false,
    this.seasonName,
    this.posterPath,
  });

  /// Vale solo se è recente, se il prossimo episodio salvato è ancora lo stesso
  /// e se nel frattempo non è uscito: allora il puntatore deve avanzare.
  bool covers(TrackedShow show, DateTime now, Duration maxAge) {
    final age = now.difference(at);
    final next = show.nextEpisodeAirDate;
    return !age.isNegative &&
        age < maxAge &&
        show.nextEpisodeSeason == season &&
        show.nextEpisodeNumber == episode &&
        next == airDate &&
        (next == null || next.isAfter(now));
  }

  Map<String, dynamic> toJson() => {
        'at': at.millisecondsSinceEpoch,
        'season': season,
        'episode': episode,
        'airDate': airDate?.millisecondsSinceEpoch,
        'exactTime': exactTime,
        'seasonName': seasonName,
        'posterPath': posterPath,
      };

  factory ShowRefresh.fromJson(Map<String, dynamic> json) {
    final airDate = json['airDate'] as int?;
    return ShowRefresh(
      at: DateTime.fromMillisecondsSinceEpoch(json['at'] as int),
      season: json['season'] as int?,
      episode: json['episode'] as int?,
      airDate:
          airDate == null ? null : DateTime.fromMillisecondsSinceEpoch(airDate),
      exactTime: json['exactTime'] as bool,
      seasonName: json['seasonName'] as String?,
      posterPath: json['posterPath'] as String?,
    );
  }
}

/// Registro per ID TMDB in un file dell'app. È solo un'ottimizzazione: se manca
/// o è illeggibile le serie vengono aggiornate come se fosse vuoto.
class ShowRefreshLog {
  const ShowRefreshLog._();

  static Future<File> _file() async => File(
      '${(await getApplicationSupportDirectory()).path}/show_refresh.json');

  static Future<Map<int, ShowRefresh>> load() async {
    try {
      final file = await _file();
      if (!await file.exists()) return {};
      final json = jsonDecode(await file.readAsString()) as Map;
      return {
        for (final e in json.entries)
          int.parse(e.key as String):
              ShowRefresh.fromJson(e.value as Map<String, dynamic>),
      };
    } catch (e) {
      debugPrint('Registro aggiornamenti non leggibile: ${e.runtimeType}');
      return {};
    }
  }

  static Future<void> save(Map<int, ShowRefresh> entries) async {
    try {
      final file = await _file();
      // Android può chiudere il processo a metà scrittura.
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(
          jsonEncode({for (final e in entries.entries) '${e.key}': e.value}),
          flush: true);
      await temp.rename(file.path);
    } catch (e) {
      debugPrint('Registro aggiornamenti non salvato: ${e.runtimeType}');
    }
  }
}
