import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/database/app_database.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/library_collection.dart';
import '../../../core/widgets/media_image.dart';
import '../../../core/widgets/status_message.dart';
import '../../sync/presentation/sync_status_action.dart';
import '../../sync/providers/metadata_recovery_provider.dart';
import '../providers/games_providers.dart';
import 'platform_names.dart';

List<String> _decodePlatforms(String? json) {
  if (json == null) return [];
  try {
    return (jsonDecode(json) as List<dynamic>).cast<String>();
  } catch (_) {
    return [];
  }
}

class GamesListScreen extends ConsumerStatefulWidget {
  const GamesListScreen({super.key});

  @override
  ConsumerState<GamesListScreen> createState() => _GamesListScreenState();
}

class _GamesListScreenState extends ConsumerState<GamesListScreen> {
  static const _statuses = <LibraryStatusSpec>[
    (status: MediaStatus.planToWatch, label: 'Backlog'),
    (status: MediaStatus.completed, label: 'Giocati'),
    (status: MediaStatus.dropped, label: 'Abbandonati'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ref.read(metadataRecoveryProvider).recoverGames());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return LibraryCollectionScreen<TrackedGame>(
      icon: Icons.videogame_asset_outlined,
      title: 'I miei giochi',
      searchHint: 'Filtra i tuoi giochi…',
      allLabel: 'Tutti',
      allNoun: 'tutti i giochi',
      statuses: _statuses,
      labelOf: (s) => s.gameLabel,
      items: ref.watch(trackedGamesProvider),
      statusOf: (g) => g.status,
      titleOf: (g) => g.title,
      keyOf: (g) => g.id,
      fallbackRoute: '/games',
      headerAction: const SyncStatusAction(),
      posterBuilder: (context, game, size) => LibraryPosterCard(
        size: size,
        title: game.title,
        subtitle: _details(game),
        subtitleSemantics: _details(game, full: true),
        onTap: () => context.push('/games/detail/${game.rawgId}'),
        thumbnail: _thumbnail(game),
      ),
      rowBuilder: (context, game) => LibraryListRow(
        title: game.title,
        // Nella lista il voto ha una riga sua, sotto le console.
        subtitle: _platforms(game),
        subtitleSemantics: _platforms(game, full: true),
        footer: game.status == MediaStatus.completed
            ? _UserRating(rating: game.userRating)
            : null,
        onTap: () => context.push('/games/detail/${game.rawgId}'),
        thumbnail: _thumbnail(game),
      ),
      empty: StatusMessage(
        icon: Icons.videogame_asset_outlined,
        title: 'Nessun gioco aggiunto',
        message: 'Cerca un gioco e aggiungilo al backlog.',
        action: FilledButton.icon(
          onPressed: () => context.go('/search?filter=game'),
          icon: const Icon(Icons.search_rounded),
          label: const Text('Cerca un gioco'),
        ),
      ),
    );
  }
}

/// Voto personale e al massimo due piattaforme.
String? _details(TrackedGame game, {bool full = false}) {
  final platforms = _platforms(game, full: full);
  final parts = [
    if (game.userRating != null) '★ ${formatLibraryRating(game.userRating!)}',
    if (platforms != null) platforms,
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// Sigle delle piattaforme, o nomi completi con [full] per la lettura vocale.
String? _platforms(TrackedGame game, {bool full = false}) {
  final platforms = _decodePlatforms(game.platforms).take(2);
  return platforms.isEmpty
      ? null
      : platforms.map((p) => full ? p : shortPlatformName(p)).join(', ');
}

/// Voto assegnato ai giochi giocati, oppure «Senza voto».
class _UserRating extends StatelessWidget {
  const _UserRating({required this.rating});

  final double? rating;

  @override
  Widget build(BuildContext context) {
    final rating = this.rating;
    final label =
        rating == null ? 'Senza voto' : '${formatLibraryRating(rating)}/10';
    final color = rating == null ? AppColors.textSecondary : AppColors.accent;
    return Semantics(
      label: rating == null ? 'Senza voto' : 'Il tuo voto: $label',
      excludeSemantics: true,
      child: Row(
        children: [
          Icon(rating == null ? Icons.star_border_rounded : Icons.star_rounded,
              size: 18, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(label,
                style: TextStyle(
                    color: color,
                    fontSize: 14,
                    fontWeight:
                        rating == null ? FontWeight.w500 : FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

Widget _thumbnail(TrackedGame game) {
  final release = game.releaseDate;
  return LibraryThumbnail(
    url: game.coverUrl,
    source: MediaImageSource.generic,
    fallbackIcon: Icons.videogame_asset_outlined,
    badge: release != null && release.isAfter(DateTime.now())
        ? formatLibraryReleaseDate(release)
        : null,
  );
}
