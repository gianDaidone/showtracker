import '../../../core/widgets/library_tabs.dart';
import '../../sync/presentation/sync_status_action.dart';
import '../../../core/widgets/media_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/database/app_database.dart';
import '../../../core/services/app_toast.dart';
import '../../../core/services/foreground_revision.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/library_header_link.dart';
import '../../../core/widgets/library_collection.dart' show libraryStatusLook;
import '../../../core/widgets/library_media_card.dart';
import '../../../core/widgets/release_timeline.dart';
import '../providers/movies_providers.dart';

// ── Stati del pulsante "segna come visto" ─────────────────────────────────────

enum _MarkState { idle, marking, success }

class MoviesScreen extends ConsumerWidget {
  const MoviesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final moviesAsync = ref.watch(trackedMoviesProvider);
    ref.watch(foregroundRevisionProvider);
    final now = DateTime.now();
    final watchlist = moviesAsync.whenData((movies) => movies
        .where((movie) =>
            movie.status == MediaStatus.planToWatch &&
            (movie.releaseDate == null || !movie.releaseDate!.isAfter(now)))
        .toList());
    final count = watchlist.value?.length ?? 0;
    final totalCount = moviesAsync.value?.length ?? 0;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            children: [
              // ── Header ────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: _MoviesHeader(totalCount: totalCount),
              ),

              // ── TabBar ────────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: LibraryTabs(labels: [
                  count == 0 ? 'Da Vedere' : 'Da Vedere ($count)',
                  'In Uscita'
                ]),
              ),

              // ── TabBarView ────────────────────────────────────────────
              Expanded(
                child: TabBarView(
                  children: [
                    _DaVedereTab(watchlist),
                    const _InUscitaTab(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Header ────────────────────────────────────────────────────────────────────

class _MoviesHeader extends StatelessWidget {
  final int totalCount;
  const _MoviesHeader({required this.totalCount});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: LibraryHeaderLink(
            icon: Icons.movie_outlined,
            title: 'Film',
            tooltip: 'Vai ai miei film',
            onTap: () => context.push('/movies/list'),
            subtitle: Text('$totalCount',
                semanticsLabel: '$totalCount titoli in libreria',
                style: const TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w600,
                    fontSize: 18)),
          ),
        ),
        const SyncStatusAction(),
        LibrarySearchButton(
          onPressed: () => context.go('/search?filter=movie'),
          tooltip: 'Cerca film',
        ),
      ],
    );
  }
}

// ── Tab "Da Vedere" ───────────────────────────────────────────────────────────

class _DaVedereTab extends ConsumerStatefulWidget {
  const _DaVedereTab(this.watchlist);
  final AsyncValue<List<TrackedMovy>> watchlist;

  @override
  ConsumerState<_DaVedereTab> createState() => _DaVedereTabState();
}

class _DaVedereTabState extends ConsumerState<_DaVedereTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.watchlist.when(
      loading: () => const Center(
        child: CircularProgressIndicator(color: AppColors.accent),
      ),
      error: (e, _) => const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Caricamento non riuscito. Controlla la connessione e riprova.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.failure),
          ),
        ),
      ),
      data: (toWatch) {
        if (toWatch.isEmpty) return const _EmptyDaVedere();
        final indices = {
          for (final (index, item) in toWatch.indexed) ValueKey(item.id): index,
        };
        return CustomScrollView(
          slivers: [
            const SliverPadding(padding: EdgeInsets.only(top: 12)),
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) => _WatchlistMovieCard(
                  key: ValueKey(toWatch[index].id),
                  movie: toWatch[index],
                  featured: index == 0,
                  sectionStart: index == 1,
                ),
                childCount: toWatch.length,
                findChildIndexCallback: (key) => indices[key],
              ),
            ),
            const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
          ],
        );
      },
    );
  }
}

// ── Tab "In Uscita" ───────────────────────────────────────────────────────────

class _InUscitaTab extends ConsumerStatefulWidget {
  const _InUscitaTab();

  @override
  ConsumerState<_InUscitaTab> createState() => _InUscitaTabState();
}

class _InUscitaTabState extends ConsumerState<_InUscitaTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final upcomingAsync = ref.watch(upcomingMoviesProvider);

    return upcomingAsync.when(
      skipLoadingOnReload: true,
      loading: () => const Center(
        child: CircularProgressIndicator(color: AppColors.accent),
      ),
      error: (e, _) => const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Caricamento non riuscito. Controlla la connessione e riprova.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.failure),
          ),
        ),
      ),
      data: (movies) {
        if (movies.isEmpty) return const _EmptyInUscita();

        return ReleaseTimeline(
          items: movies,
          now: DateTime.now(),
          dateFor: (movie) => movie.releaseDate,
          keyFor: (movie) => ValueKey(movie.id),
          cardBuilder: (context, movie) {
            return LibraryMediaCard(
              title: movie.title,
              thumbnail: _Poster(path: movie.posterPath),
              upcoming: true,
              margin: EdgeInsets.zero,
              onTap: () => context.push('/movies/detail/${movie.tmdbId}'),
            );
          },
        );
      },
    );
  }
}

// ── Watchlist Movie Card (con bottone "segna come visto") ─────────────────────

class _WatchlistMovieCard extends ConsumerStatefulWidget {
  final TrackedMovy movie;
  const _WatchlistMovieCard(
      {super.key,
      required this.movie,
      this.featured = false,
      this.sectionStart = false});
  final bool featured, sectionStart;

  @override
  ConsumerState<_WatchlistMovieCard> createState() =>
      _WatchlistMovieCardState();
}

class _WatchlistMovieCardState extends ConsumerState<_WatchlistMovieCard> {
  _MarkState _markState = _MarkState.idle;

  /// Stessa sequenza del pulsante episodio delle serie: prima l'animazione,
  /// poi la scrittura. Il film diventa "Completato" ed esce dalla lista appena
  /// il DB emette, quindi scrivere subito farebbe sparire la card prima della
  /// spunta verde.
  Future<void> _markWatched() async {
    if (_markState != _MarkState.idle) return;
    final notifier = ref.read(trackedMoviesProvider.notifier);
    final movieId = widget.movie.id;
    setState(() => _markState = _MarkState.marking);

    await Future.delayed(const Duration(milliseconds: 200));
    if (mounted) setState(() => _markState = _MarkState.success);

    await Future.delayed(const Duration(milliseconds: 700));

    try {
      await notifier.updateStatus(movieId, MediaStatus.completed);
      if (mounted) setState(() => _markState = _MarkState.idle);
    } catch (_) {
      if (mounted) setState(() => _markState = _MarkState.idle);
      AppToast.show('Impossibile aggiornare lo stato del film');
    }
  }

  @override
  Widget build(BuildContext context) {
    final movie = widget.movie;
    final year = movie.releaseYear ?? movie.releaseDate?.year;
    final added = DateFormat('dd/MM/yyyy').format(movie.addedAt.toLocal());
    final addedLine = MediaMetric(Icons.playlist_add_rounded, added,
        semanticsLabel: 'Aggiunto il $added');
    return LibraryMediaCard(
      kicker: widget.featured ? 'DA VEDERE' : null,
      section: widget.sectionStart ? 'In lista' : null,
      sectionColor: libraryStatusLook(MediaStatus.planToWatch).$2,
      title: movie.title,
      thumbnail: _Poster(path: movie.posterPath),
      onTap: () => context.push('/movies/detail/${movie.tmdbId}'),
      badge: [if (year != null) '$year'],
      footer: addedLine,
      details: !widget.featured
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (year != null) ...[
                  MediaBadge('$year'),
                  const SizedBox(height: 6),
                ],
                addedLine,
              ],
            ),
      action: MediaCheck(
          featured: widget.featured,
          label: 'Segna film come visto',
          done: _markState != _MarkState.idle,
          onTap: _markWatched),
    );
  }
}

// ── Widget di supporto ────────────────────────────────────────────────────────

class _Poster extends StatelessWidget {
  final String? path;
  const _Poster({this.path});

  @override
  Widget build(BuildContext context) {
    final url = path != null ? 'https://image.tmdb.org/t/p/w185$path' : null;
    return url == null
        ? const _PosterFallback()
        : MediaImage(
            source: MediaImageSource.tmdbPoster,
            imageUrl: url,
            fit: BoxFit.cover,
            placeholder: (_, __) => const ColoredBox(color: AppColors.divider),
            errorWidget: (_, __, ___) => const _PosterFallback(),
          );
  }
}

class _PosterFallback extends StatelessWidget {
  const _PosterFallback();
  @override
  Widget build(BuildContext context) => const ColoredBox(
        color: AppColors.divider,
        child: Center(
          child: Icon(Icons.movie, color: AppColors.textSecondary, size: 28),
        ),
      );
}

// ── Stato vuoto "Da Vedere" ───────────────────────────────────────────────────

class _EmptyDaVedere extends StatelessWidget {
  const _EmptyDaVedere();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.movie_filter_outlined,
              size: 64,
              color: AppColors.textSecondary,
            ),
            const SizedBox(height: 16),
            const Text(
              'Lista desideri vuota',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Cerca un film e aggiungilo\nalla tua lista da vedere.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () => context.go('/search?filter=movie'),
              icon: const Icon(Icons.search),
              label: const Text('Cerca un film'),
              style: FilledButton.styleFrom(),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Stato vuoto "In Uscita" ───────────────────────────────────────────────────

class _EmptyInUscita extends StatelessWidget {
  const _EmptyInUscita();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.event_outlined,
              size: 64,
              color: AppColors.textSecondary,
            ),
            SizedBox(height: 16),
            Text(
              'Nessun film in uscita',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Quando aggiungi film non ancora usciti,\nli troverai qui con la data di uscita.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
