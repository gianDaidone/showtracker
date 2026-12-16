import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../core/services/app_toast.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/animated_refresh_button.dart';
import '../../../core/widgets/library_filter.dart';
import '../../../core/widgets/media_detail.dart';
import '../../sync/presentation/sync_status_action.dart';
import '../data/models/tmdb_movie_detail.dart';
import '../providers/movies_providers.dart';

const _fallbackRoute = '/movies';

class MovieDetailScreen extends ConsumerWidget {
  final int tmdbId;
  const MovieDetailScreen({super.key, required this.tmdbId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(movieDetailProvider(tmdbId));

    return Scaffold(
      appBar: detailAsync.value == null && !detailAsync.hasError
          ? AppBar(actions: const [SyncStatusAction()])
          : null,
      backgroundColor: AppColors.background,
      body: detailAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppColors.accent),
        ),
        error: (e, _) => _ErrorBody(tmdbId: tmdbId),
        data: (detail) => _DetailBody(detail: detail),
      ),
    );
  }
}

// ── Body ──────────────────────────────────────────────────────────────────────

class _DetailBody extends ConsumerWidget {
  final TmdbMovieDetail detail;
  const _DetailBody({required this.detail});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trackedList = ref.watch(trackedMoviesProvider).value ?? [];
    final TrackedMovy? trackedMovie =
        trackedList.where((m) => m.tmdbId == detail.id).firstOrNull;

    return CustomScrollView(
      slivers: [
        DetailBackdropAppBar(
          imageUrl: detail.backdropUrl,
          fallbackRoute: _fallbackRoute,
          actions: [
            const SyncStatusAction(),
            _RefreshButton(tmdbId: detail.id),
          ],
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DetailHeader(
                  title: detail.title,
                  posterUrl:
                      detail.backdropUrl == null ? detail.posterUrl : null,
                  rating: detail.voteAverage,
                  metadata: [
                    if (detail.year != null) '${detail.year}',
                    if (detail.runtimeFormatted != null)
                      detail.runtimeFormatted!,
                  ],
                  genres: detail.genres,
                ),
                const SizedBox(height: 16),
                if (trackedMovie == null)
                  _TrackButton(detail: detail)
                else
                  _StatusSelector(trackedMovie: trackedMovie),
                const SizedBox(height: 16),
                if (detail.overview?.isNotEmpty == true) ...[
                  const DetailSectionTitle('Trama'),
                  const SizedBox(height: 8),
                  DetailOverview(detail.overview!),
                  const SizedBox(height: 16),
                ],
                _InfoBox(detail: detail),
              ],
            ),
          ),
        ),
        if (trackedMovie != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: _RemoveMovieButton(
                  title: detail.title, trackedMovie: trackedMovie),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
  }
}

// ── Refresh button ────────────────────────────────────────────────────────────

class _RefreshButton extends ConsumerStatefulWidget {
  final int tmdbId;
  const _RefreshButton({required this.tmdbId});

  @override
  ConsumerState<_RefreshButton> createState() => _RefreshButtonState();
}

class _RefreshButtonState extends ConsumerState<_RefreshButton> {
  RefreshState _state = RefreshState.idle;

  Future<void> _refresh() async {
    if (_state != RefreshState.idle) return;
    setState(() => _state = RefreshState.refreshing);

    try {
      await Future.wait([
        Future(() async {
          ref.invalidate(movieDetailProvider(widget.tmdbId));
        }),
        Future.delayed(const Duration(milliseconds: 1500)),
      ]);

      if (mounted) {
        setState(() => _state = RefreshState.success);
        await Future.delayed(const Duration(milliseconds: 1500));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _state = RefreshState.error);
        await Future.delayed(const Duration(milliseconds: 1500));
      }
    } finally {
      if (mounted) setState(() => _state = RefreshState.idle);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedRefreshButton(
      state: _state,
      onPressed: _refresh,
    );
  }
}

// ── Track button ──────────────────────────────────────────────────────────────

class _TrackButton extends ConsumerStatefulWidget {
  final TmdbMovieDetail detail;
  const _TrackButton({required this.detail});

  @override
  ConsumerState<_TrackButton> createState() => _TrackButtonState();
}

class _TrackButtonState extends ConsumerState<_TrackButton> {
  bool _loading = false;

  @override
  Widget build(BuildContext context) => DetailPrimaryButton(
        label: 'Aggiungi alla libreria',
        loading: _loading,
        onPressed: _add,
      );

  Future<void> _add() async {
    setState(() => _loading = true);
    try {
      await ref.read(trackedMoviesProvider.notifier).addMovie(widget.detail);
    } catch (_) {
      AppToast.show('Impossibile aggiungere "${widget.detail.title}"');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
}

// ── Remove button (Secondary Action) ──────────────────────────────────────────

class _RemoveMovieButton extends ConsumerStatefulWidget {
  final String title;
  final TrackedMovy trackedMovie;

  /// Chiamato dopo una rimozione riuscita.
  final VoidCallback? onRemoved;

  const _RemoveMovieButton(
      {required this.title, required this.trackedMovie, this.onRemoved});

  @override
  ConsumerState<_RemoveMovieButton> createState() => _RemoveMovieButtonState();
}

class _RemoveMovieButtonState extends ConsumerState<_RemoveMovieButton> {
  bool _loading = false;

  @override
  Widget build(BuildContext context) =>
      DetailRemoveButton(loading: _loading, onPressed: _remove);

  Future<void> _remove() async {
    final confirmed = await confirmDetailRemoval(
      context,
      title: 'Rimuovi film?',
      message: 'Rimuoverai "${widget.title}" dalla tua libreria.',
    );
    if (!confirmed || !mounted) return;

    setState(() => _loading = true);
    try {
      await ref
          .read(trackedMoviesProvider.notifier)
          .removeMovie(widget.trackedMovie.id);
      widget.onRemoved?.call();
    } catch (_) {
      AppToast.show('Impossibile rimuovere "${widget.title}"');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
}

// ── Status selector ───────────────────────────────────────────────────────────

class _StatusSelector extends ConsumerWidget {
  final TrackedMovy trackedMovie;
  const _StatusSelector({required this.trackedMovie});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Per i film usiamo solo gli status rilevanti
    const movieStatuses = [
      MediaStatus.planToWatch,
      MediaStatus.completed,
      MediaStatus.dropped,
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: movieStatuses.map((s) {
          final selected = trackedMovie.status == s;
          return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: LibraryFilter(
                label: s.label,
                isSelected: selected,
                onTap: () => ref
                    .read(trackedMoviesProvider.notifier)
                    .updateStatus(trackedMovie.id, s),
              ));
        }).toList(),
      ),
    );
  }
}

// ── Error body ────────────────────────────────────────────────────────────────

/// Deve restare sempre possibile uscire, riprovare e, se il film è in
/// libreria, rimuoverlo.
class _ErrorBody extends ConsumerWidget {
  final int tmdbId;
  const _ErrorBody({required this.tmdbId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trackedMovie = (ref.watch(trackedMoviesProvider).value ?? [])
        .where((m) => m.tmdbId == tmdbId)
        .firstOrNull;
    return DetailErrorView(
      fallbackRoute: _fallbackRoute,
      title: trackedMovie?.title,
      message: 'Impossibile caricare i dettagli del film. Controlla la '
          'connessione e riprova.',
      onRetry: () => ref.invalidate(movieDetailProvider(tmdbId)),
      extra: [
        if (trackedMovie != null) ...[
          const SizedBox(height: 8),
          _RemoveMovieButton(
            title: trackedMovie.title,
            trackedMovie: trackedMovie,
            onRemoved: () {
              if (context.mounted) leaveDetail(context, _fallbackRoute);
            },
          ),
        ],
      ],
    );
  }
}

// ── Info Box ──────────────────────────────────────────────────────────────────

class _InfoBox extends StatelessWidget {
  final TmdbMovieDetail detail;
  const _InfoBox({required this.detail});

  @override
  Widget build(BuildContext context) {
    final release = detail.releaseDateParsed;
    final released = release != null && !release.isAfter(DateTime.now());
    return DetailInfoPanel(stats: [
      DetailInfo('Durata', detail.runtimeFormatted ?? '-'),
      DetailInfo('Uscita',
          release == null ? '-' : DateFormat('dd/MM/yyyy').format(release)),
      DetailInfo(
        'Stato',
        release == null
            ? 'Da annunciare'
            : released
                ? 'Uscito'
                : 'In arrivo',
        color: release == null
            ? AppColors.highlight
            : released
                ? AppColors.success
                : AppColors.highlight,
      ),
    ]);
  }
}
