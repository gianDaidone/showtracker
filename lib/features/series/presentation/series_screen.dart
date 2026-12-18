import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/database/app_database.dart';
import '../../../core/widgets/library_collection.dart';
import '../../../core/widgets/media_image.dart';
import '../../../core/widgets/status_message.dart';
import '../../sync/presentation/sync_status_action.dart';
import '../providers/series_providers.dart';

class SeriesListScreen extends ConsumerWidget {
  const SeriesListScreen({super.key});

  static const _statuses = <LibraryStatusSpec>[
    (status: MediaStatus.watching, label: 'In visione'),
    (status: MediaStatus.planToWatch, label: 'Da vedere'),
    (status: MediaStatus.completed, label: 'Completate'),
    (status: MediaStatus.paused, label: 'In pausa'),
    (status: MediaStatus.dropped, label: 'Abbandonate'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LibraryCollectionScreen<TrackedShow>(
      icon: Icons.live_tv_outlined,
      title: 'Le mie serie',
      searchHint: 'Filtra le tue serie…',
      allLabel: 'Tutte',
      allNoun: 'tutte le serie',
      statuses: _statuses,
      items: ref.watch(trackedShowsProvider),
      statusOf: (s) => s.status,
      titleOf: (s) => s.title,
      keyOf: (s) => s.id,
      fallbackRoute: '/series',
      headerAction: const SyncStatusAction(),
      posterBuilder: (_, show, size) => _ShowPoster(show: show, size: size),
      rowBuilder: (_, show) => _ShowRow(show: show),
      empty: StatusMessage(
        icon: Icons.tv_off_rounded,
        title: 'Nessuna serie aggiunta',
        message: 'Cerca una serie e aggiungila alla libreria.',
        action: FilledButton.icon(
          onPressed: () => context.go('/search?filter=series'),
          icon: const Icon(Icons.search_rounded),
          label: const Text('Cerca una serie'),
        ),
      ),
    );
  }
}

String? _posterUrl(TrackedShow show) => show.posterPath == null
    ? null
    : 'https://image.tmdb.org/t/p/w185${show.posterPath}';

/// Episodi visti e avanzamento, solo con un totale noto.
({String text, double? progress})? _progress(TrackedShow show, int? watched) {
  if (watched == null) return null;
  final total = show.totalEpisodes;
  final rating = show.userRating == null
      ? ''
      : ' · ★ ${formatLibraryRating(show.userRating!)}';
  if (total == null || total == 0) {
    return (text: '$watched visti$rating', progress: null);
  }
  return (text: '$watched di $total ep.$rating', progress: watched / total);
}

class _ShowPoster extends ConsumerWidget {
  const _ShowPoster({required this.show, required this.size});
  final TrackedShow show;
  final LibraryPosterSize size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info =
        _progress(show, ref.watch(watchedCountProvider(show.id)).value);
    return LibraryPosterCard(
      size: size,
      title: show.title,
      subtitle: info?.text,
      onTap: () => context.push('/series/detail/${show.tmdbId}'),
      thumbnail: LibraryThumbnail(
        url: _posterUrl(show),
        source: MediaImageSource.tmdbPoster,
        fallbackIcon: Icons.live_tv_outlined,
        progress: info?.progress,
      ),
    );
  }
}

class _ShowRow extends ConsumerWidget {
  const _ShowRow({required this.show});
  final TrackedShow show;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final info =
        _progress(show, ref.watch(watchedCountProvider(show.id)).value);
    return LibraryListRow(
      title: show.title,
      subtitle: info?.text,
      progress: info?.progress,
      onTap: () => context.push('/series/detail/${show.tmdbId}'),
      thumbnail: LibraryThumbnail(
        url: _posterUrl(show),
        source: MediaImageSource.tmdbPoster,
        fallbackIcon: Icons.live_tv_outlined,
      ),
    );
  }
}
