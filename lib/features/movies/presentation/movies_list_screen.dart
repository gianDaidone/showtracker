import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/database/app_database.dart';
import '../../../core/widgets/library_collection.dart';
import '../../../core/widgets/media_image.dart';
import '../../../core/widgets/status_message.dart';
import '../../sync/presentation/sync_status_action.dart';
import '../../sync/providers/metadata_recovery_provider.dart';
import '../providers/movies_providers.dart';

class MoviesListScreen extends ConsumerStatefulWidget {
  const MoviesListScreen({super.key});

  @override
  ConsumerState<MoviesListScreen> createState() => _MoviesListScreenState();
}

class _MoviesListScreenState extends ConsumerState<MoviesListScreen> {
  static const _statuses = <LibraryStatusSpec>[
    (status: MediaStatus.planToWatch, label: 'Da vedere'),
    (status: MediaStatus.completed, label: 'Visti'),
    (status: MediaStatus.dropped, label: 'Abbandonati'),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ref.read(metadataRecoveryProvider).recoverMovies());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return LibraryCollectionScreen<TrackedMovy>(
      icon: Icons.movie_outlined,
      title: 'I miei film',
      searchHint: 'Filtra i tuoi film…',
      allLabel: 'Tutti',
      allNoun: 'tutti i film',
      statuses: _statuses,
      items: ref.watch(trackedMoviesProvider),
      statusOf: (m) => m.status,
      titleOf: (m) => m.title,
      keyOf: (m) => m.id,
      fallbackRoute: '/movies',
      headerAction: const SyncStatusAction(),
      posterBuilder: (context, movie, size) => LibraryPosterCard(
        size: size,
        title: movie.title,
        subtitle: _details(movie),
        onTap: () => context.push('/movies/detail/${movie.tmdbId}'),
        thumbnail: _thumbnail(movie),
      ),
      rowBuilder: (context, movie) => LibraryListRow(
        title: movie.title,
        subtitle: _details(movie),
        onTap: () => context.push('/movies/detail/${movie.tmdbId}'),
        thumbnail: _thumbnail(movie),
      ),
      empty: StatusMessage(
        icon: Icons.movie_outlined,
        title: 'Nessun film aggiunto',
        message: 'Cerca un film e aggiungilo alla libreria.',
        action: FilledButton.icon(
          onPressed: () => context.go('/search?filter=movie'),
          icon: const Icon(Icons.search_rounded),
          label: const Text('Cerca un film'),
        ),
      ),
    );
  }
}

String? _details(TrackedMovy movie) {
  final parts = [
    if (movie.releaseYear != null) '${movie.releaseYear}',
    if (movie.userRating != null) '★ ${formatLibraryRating(movie.userRating!)}',
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

Widget _thumbnail(TrackedMovy movie) {
  final release = movie.releaseDate;
  return LibraryThumbnail(
    url: movie.posterPath == null
        ? null
        : 'https://image.tmdb.org/t/p/w185${movie.posterPath}',
    source: MediaImageSource.tmdbPoster,
    fallbackIcon: Icons.movie_outlined,
    badge: release != null && release.isAfter(DateTime.now())
        ? formatLibraryReleaseDate(release)
        : null,
  );
}
