import 'package:flutter/material.dart';

import '../../../../core/widgets/library_media_card.dart';

class EpisodeCodeBadge extends StatelessWidget {
  final int season;
  final int episode;
  final String? seasonName;
  const EpisodeCodeBadge(
      {super.key,
      required this.season,
      required this.episode,
      this.seasonName});

  /// Stagione (o cour) ed episodio: `['S01 P2', 'E01']`.
  static List<String> lines(int season, int episode, [String? seasonName]) {
    final number = 'E${episode.toString().padLeft(2, '0')}';
    if (seasonName != null) {
      final baseName = seasonName.split(' · ').first.trim();
      var abbr = baseName.replaceAll(
          RegExp(r'^(Stagione|Season)\s*', caseSensitive: false), 'S');
      abbr =
          abbr.replaceAll(RegExp(r'\s*Parte\s*', caseSensitive: false), ' P');
      // Aggiungi padding alla stagione se a una sola cifra (S1 -> S01)
      abbr = abbr.replaceAllMapped(RegExp(r'(S)(\d)(?!\d)'), (match) {
        return '${match.group(1)}0${match.group(2)}';
      });
      return [abbr, number];
    }
    return ['S${season.toString().padLeft(2, '0')}', number];
  }

  @override
  Widget build(BuildContext context) =>
      MediaBadge(lines(season, episode, seasonName).join(' '));
}
