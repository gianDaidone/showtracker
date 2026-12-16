import '../../../core/widgets/library_filter.dart';
import '../../sync/presentation/sync_status_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/database/database_provider.dart';
import '../../../core/riverpod_utils.dart';
import '../../../core/services/app_toast.dart';
import '../../../core/widgets/animated_refresh_button.dart';
import '../../../core/widgets/media_detail.dart';
import '../../../core/theme/app_theme.dart';
import '../data/local_show_snapshot.dart';
import '../data/models/tmdb_show_detail.dart';
import '../data/tmdb_service.dart';
import '../providers/series_providers.dart';
import 'widgets/season_section.dart';

void _leaveDetail(BuildContext context) => leaveDetail(context, '/series');

class ShowDetailScreen extends ConsumerWidget {
  final int tmdbId;
  const ShowDetailScreen({super.key, required this.tmdbId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(showDetailProvider(tmdbId));

    // Mantieni i dati precedenti durante un refresh (es. quando l'utente
    // tocca l'icona "Aggiorna dati anime"): la pagina resta visibile e
    // l'icona stessa mostra lo spinner finché non arrivano i dati nuovi.
    final detail = detailAsync.value;
    return Scaffold(
      appBar:
          detail == null ? AppBar(actions: const [SyncStatusAction()]) : null,
      backgroundColor: AppColors.background,
      body: detail != null
          ? _DetailBody(detail: detail)
          : detailAsync.when(
              loading: () => const Center(
                child: CircularProgressIndicator(color: AppColors.accent),
              ),
              error: (e, _) => _ErrorBody(tmdbId: tmdbId, error: e),
              data: (_) => const SizedBox.shrink(),
            ),
    );
  }
}

// ── Body ──────────────────────────────────────────────────────────────────────

class _DetailBody extends ConsumerStatefulWidget {
  final TmdbShowDetail detail;
  const _DetailBody({required this.detail});

  @override
  ConsumerState<_DetailBody> createState() => _DetailBodyState();
}

class _DetailBodyState extends ConsumerState<_DetailBody> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || widget.detail.isLocalSnapshot) return;
      final trackedList = ref.read(trackedShowsProvider).value ?? [];
      final trackedShow =
          trackedList.where((s) => s.tmdbId == widget.detail.id).firstOrNull;
      if (trackedShow != null) {
        // Reschedule anime notification once when the detail page opens so that
        // stale cached nextAiringEpisode data doesn't block scheduling.
        if (widget.detail.isAnime && widget.detail.animeSeasonsData != null) {
          ref
              .read(trackedShowsProvider.notifier)
              .rescheduleNotification(widget.detail);
        }
        await ref
            .read(trackedShowsProvider.notifier)
            .syncMetadata(widget.detail, trackedShow.id);
      }
    });
  }

  @override
  void didUpdateWidget(_DetailBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.detail.isLocalSnapshot) return;
    final wasMissing = oldWidget.detail.animeSeasonsData == null;
    final isPresent = widget.detail.animeSeasonsData != null;
    final shouldReschedule = widget.detail.isAnime && wasMissing && isPresent;

    if (shouldReschedule || oldWidget.detail != widget.detail) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted || widget.detail.isLocalSnapshot) return;
        final trackedList = ref.read(trackedShowsProvider).value ?? [];
        final trackedShow =
            trackedList.where((s) => s.tmdbId == widget.detail.id).firstOrNull;
        if (trackedShow != null) {
          if (shouldReschedule) {
            // Quando i dati anime arrivano per la prima volta dopo un refresh
            // (animeSeasonsData passa da null a popolato), riprogramma la notifica
            // con l'orario preciso AniList: initState non si rinnova sui rebuild.
            ref
                .read(trackedShowsProvider.notifier)
                .rescheduleNotification(widget.detail);
          }
          if (oldWidget.detail != widget.detail) {
            await ref
                .read(trackedShowsProvider.notifier)
                .syncMetadata(widget.detail, trackedShow.id);
          }
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final detail = widget.detail;
    final trackedList = ref.watch(trackedShowsProvider).value ?? [];
    final TrackedShow? trackedShow =
        trackedList.where((s) => s.tmdbId == detail.id).firstOrNull;

    return CustomScrollView(
      slivers: [
        _BackdropAppBar(detail: detail),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Header(detail: detail),
                const SizedBox(height: 16),
                if (trackedShow == null)
                  _TrackButton(detail: detail, trackedShow: trackedShow)
                else
                  _StatusSelector(trackedShow: trackedShow),
                const SizedBox(height: 16),
                if (detail.isLocalSnapshot) ...[
                  const DetailWarningBanner(
                    message: 'Modalità offline: dati salvati sul dispositivo. '
                        'Alcune informazioni potrebbero essere incomplete.',
                  ),
                  const SizedBox(height: 24),
                ],
                if (detail.isAnime && detail.animeSeasonsData == null) ...[
                  _AnimeDataUnavailableBanner(
                    isLocalSnapshot: detail.isLocalSnapshot,
                  ),
                  const SizedBox(height: 24),
                ],
                if (detail.overview?.isNotEmpty == true) ...[
                  const DetailSectionTitle('Trama'),
                  const SizedBox(height: 8),
                  DetailOverview(detail.overview!),
                  const SizedBox(height: 16),
                ],
                _InfoBox(detail: detail),
                const SizedBox(height: 20),
                const DetailSectionTitle('Episodi',
                    textKey: ValueKey('episodes-heading')),
              ],
            ),
          ),
        ),
        if (detail.seasons.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Nessuna stagione disponibile.',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
          )
        else
          for (final season in detail.seasons)
            SeasonSection(
              // Synthetic anime seasons share a TMDB season: retain each
              // cour's expansion independently, never by list position.
              key: ValueKey((
                detail.id,
                season.seasonNumber,
                detail.animeSeasonsData
                    ?.where((cour) => cour.seasonNumber == season.seasonNumber)
                    .firstOrNull
                    ?.anilistId,
              )),
              detail: detail,
              season: season,
              trackedShow: trackedShow,
            ),
        if (trackedShow != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: _RemoveShowButton(
                  title: detail.name, trackedShow: trackedShow),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
  }
}

// ── Avviso: dati AniList non disponibili ──────────────────────────────────────

/// Senza la mappatura cour le coordinate TMDB non sono sicure per i progressi.
class _AnimeDataUnavailableBanner extends StatelessWidget {
  final bool isLocalSnapshot;
  const _AnimeDataUnavailableBanner({required this.isLocalSnapshot});

  @override
  Widget build(BuildContext context) {
    return DetailWarningBanner(
      message: isLocalSnapshot
          ? 'Dati anime incompleti: la suddivisione in parti non è salvata sul '
              'dispositivo. Non è possibile segnare episodi finché i dati '
              'non vengono aggiornati online.'
          : 'Dati AniList non disponibili. Le stagioni qui sotto sono quelle '
              'grezze di TMDB: nomi, suddivisione in parti e conteggi possono '
              'non corrispondere. Non è possibile segnare episodi finché i '
              'dati anime non tornano disponibili.',
    );
  }
}

// ── Backdrop AppBar ───────────────────────────────────────────────────────────

class _BackdropAppBar extends StatelessWidget {
  final TmdbShowDetail detail;
  const _BackdropAppBar({required this.detail});

  @override
  Widget build(BuildContext context) => DetailBackdropAppBar(
        imageUrl: detail.backdropUrl,
        fallbackRoute: '/series',
        actions: [
          const SyncStatusAction(),
          _RefreshButton(tmdbId: detail.id, isAnime: detail.isAnime),
        ],
      );
}

// ── Refresh button ────────────────────────────────────────────────────────────

class _RefreshButton extends ConsumerStatefulWidget {
  final int tmdbId;
  final bool isAnime;
  const _RefreshButton({required this.tmdbId, required this.isAnime});

  @override
  ConsumerState<_RefreshButton> createState() => _RefreshButtonState();
}

class _RefreshButtonState extends ConsumerState<_RefreshButton> {
  RefreshState _state = RefreshState.idle;

  Future<void> _refresh() async {
    if (_state != RefreshState.idle) return;
    setState(() => _state = RefreshState.refreshing);
    final container = ProviderScope.containerOf(context, listen: false);

    var ok = true;
    try {
      // Un refresh fallito non deve cancellare l'unica copia disponibile offline.
      await container.read(cacheDaoProvider).expireCacheForShow(widget.tmdbId);

      if (widget.isAnime) {
        await container
            .read(animeCacheDaoProvider)
            .expireAnimeCacheForShow(widget.tmdbId);
        container.invalidate(animeDataProvider(widget.tmdbId));
      }
      container.invalidate(rawShowDetailProvider(widget.tmdbId));
      container.invalidate(showDetailProvider(widget.tmdbId));

      // Il listener temporaneo mantiene vivo il provider anche se si esce
      // dalla pagina prima che termini la richiesta (Riverpod 3).
      final detail = await container.readFuture(
        showDetailProvider(widget.tmdbId).future,
      );
      await Future.delayed(const Duration(milliseconds: 1200));

      if (detail.isLocalSnapshot) {
        ok = false;
        AppToast.show(
          'Aggiornamento non riuscito: sono mostrati i dati salvati sul dispositivo. Riprova quando la connessione è disponibile.',
        );
      } else if (detail.isAnime && detail.animeSeasonsData == null) {
        ok = false;
        AppToast.show(
          'AniList non raggiungibile: stagioni e conteggi anime non aggiornati.',
        );
      } else if (detail.isAnime &&
          await container
                  .read(animeCacheDaoProvider)
                  .getFreshAnimeSeasons(widget.tmdbId) ==
              null) {
        // Ci sono dati anime, ma la cache è ancora quella fatta scadere qui
        // sopra: il download (o il salvataggio) è fallito e `animeData` ha
        // ripiegato sulla copia vecchia. Mostrare la spunta verde farebbe
        // credere all'utente di vedere dati aggiornati.
        ok = false;
        AppToast.show(
          'Aggiornamento da AniList non riuscito: stagioni e conteggi sono quelli salvati in precedenza.',
        );
      }
    } catch (error) {
      ok = false;
      AppToast.show(
        isRecoverableSeriesError(error)
            ? 'Connessione non disponibile: aggiornamento non riuscito. Riprova più tardi.'
            : 'Impossibile aggiornare i dati della serie. Riprova più tardi.',
      );
    }

    if (!mounted) return;
    setState(() => _state = ok ? RefreshState.success : RefreshState.error);
    await Future.delayed(const Duration(milliseconds: 1500));
    if (mounted) setState(() => _state = RefreshState.idle);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedRefreshButton(
      state: _state,
      onPressed: _refresh,
    );
  }
}

// ── Header (poster + meta) ────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  final TmdbShowDetail detail;
  const _Header({required this.detail});

  @override
  Widget build(BuildContext context) => DetailHeader(
        title: detail.name,
        posterUrl: detail.backdropUrl == null ? detail.posterUrl : null,
        rating: detail.voteAverage,
        metadata: [if (detail.year != null) '${detail.year}'],
        badges: [if (detail.isAnime) const DetailAccentBadge('ANIME')],
        genres: detail.genres,
      );
}

// ── Track button ──────────────────────────────────────────────────────────────

class _TrackButton extends ConsumerStatefulWidget {
  final TmdbShowDetail detail;
  final TrackedShow? trackedShow;
  const _TrackButton({required this.detail, required this.trackedShow});

  @override
  ConsumerState<_TrackButton> createState() => _TrackButtonState();
}

class _TrackButtonState extends ConsumerState<_TrackButton> {
  bool _loading = false;

  @override
  Widget build(BuildContext context) {
    if (widget.trackedShow != null) return const SizedBox.shrink();
    return DetailPrimaryButton(
      label: 'Aggiungi alla libreria',
      loading: _loading,
      onPressed: _add,
    );
  }

  Future<void> _add() async {
    setState(() => _loading = true);
    try {
      await ref.read(trackedShowsProvider.notifier).addShow(widget.detail);
    } catch (e) {
      AppToast.show('Impossibile aggiungere "${widget.detail.name}"');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
}

// ── Remove button (Secondary Action) ──────────────────────────────────────────

class _RemoveShowButton extends ConsumerStatefulWidget {
  final String title;
  final TrackedShow trackedShow;

  /// Chiamato dopo una rimozione riuscita.
  final VoidCallback? onRemoved;

  const _RemoveShowButton({
    required this.title,
    required this.trackedShow,
    this.onRemoved,
  });

  @override
  ConsumerState<_RemoveShowButton> createState() => _RemoveShowButtonState();
}

class _RemoveShowButtonState extends ConsumerState<_RemoveShowButton> {
  bool _loading = false;

  @override
  Widget build(BuildContext context) =>
      DetailRemoveButton(loading: _loading, onPressed: _remove);

  Future<void> _remove() async {
    final confirmed = await confirmDetailRemoval(
      context,
      title: 'Rimuovi serie?',
      message:
          'Rimuoverai "${widget.title}" e tutti i progressi episodi salvati.',
    );
    if (!confirmed || !mounted) return;

    setState(() => _loading = true);
    try {
      await ref
          .read(trackedShowsProvider.notifier)
          .removeShow(widget.trackedShow.id);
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
  final TrackedShow trackedShow;
  const _StatusSelector({required this.trackedShow});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: MediaStatus.values.map((s) {
          final selected = trackedShow.status == s;
          return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: LibraryFilter(
                label: s.label,
                isSelected: selected,
                onTap: () => ref
                    .read(trackedShowsProvider.notifier)
                    .updateStatus(trackedShow.id, s),
              ));
        }).toList(),
      ),
    );
  }
}

// ── Error body ────────────────────────────────────────────────────────────────

/// Mostrato quando il dettaglio TMDB non si carica. Deve restare sempre
/// possibile uscire e, se la serie è in libreria, rimuoverla: una voce
/// eliminata da TMDB (404) non tornerà più e senza questi comandi resterebbe
/// bloccata nella lista serie.
class _ErrorBody extends ConsumerWidget {
  final int tmdbId;
  final Object error;
  const _ErrorBody({required this.tmdbId, required this.error});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trackedList = ref.watch(trackedShowsProvider).value ?? [];
    final TrackedShow? trackedShow =
        trackedList.where((s) => s.tmdbId == tmdbId).firstOrNull;
    final error = this.error;
    final isNotFound = error is TmdbException && error.isNotFound;

    final String message;
    if (isNotFound) {
      message = trackedShow != null
          ? 'Questa serie non esiste più su TMDB: potrebbe essere stata '
              "eliminata o unita a un'altra voce. Puoi rimuoverla dalla "
              "libreria e, se è confluita in un'altra serie, cercare e "
              'seguire quella.'
          : 'Questa serie non esiste più su TMDB: potrebbe essere stata '
              "eliminata o unita a un'altra voce.";
    } else if (isRecoverableSeriesError(error)) {
      message =
          'Impossibile collegarsi al servizio. Controlla la connessione e '
          'riprova: non ci sono dati salvati sufficienti per mostrare questa serie.';
    } else {
      message = error.toString();
    }

    return DetailErrorView(
      fallbackRoute: '/series',
      icon: isNotFound ? Icons.search_off_rounded : Icons.error_outline,
      title: trackedShow?.title,
      message: message,
      // Anche un 404 può essere transitorio (cache TMDB in aggiornamento),
      // quindi il tentativo resta sempre possibile.
      onRetry: () {
        ref.invalidate(rawShowDetailProvider(tmdbId));
        ref.invalidate(showDetailProvider(tmdbId));
      },
      extra: [
        if (trackedShow != null) ...[
          const SizedBox(height: 8),
          _RemoveShowButton(
            title: trackedShow.title,
            trackedShow: trackedShow,
            onRemoved: () {
              if (context.mounted) _leaveDetail(context);
            },
          ),
        ],
      ],
    );
  }
}

// ── Info Box ──────────────────────────────────────────────────────────────────

class _InfoBox extends StatelessWidget {
  final TmdbShowDetail detail;
  const _InfoBox({required this.detail});

  @override
  Widget build(BuildContext context) {
    Color statusColor;
    final s = detail.statusLabel.toLowerCase();
    if (s.contains('corso') ||
        s.contains('returning') ||
        s.contains('airing')) {
      statusColor = AppColors.success;
    } else if (s.contains('terminat') ||
        s.contains('ended') ||
        s.contains('completa')) {
      statusColor = AppColors.muted;
    } else if (s.contains('cancellat') ||
        s.contains('eliminat') ||
        s.contains('canceled')) {
      statusColor = AppColors.failure;
    } else {
      statusColor = AppColors.highlight;
    }

    return DetailInfoPanel(stats: [
      DetailInfo('Stagioni', '${detail.numberOfSeasons ?? "-"}'),
      DetailInfo('Episodi', '${detail.numberOfEpisodes ?? "-"}'),
      DetailInfo('Stato', detail.statusLabel, color: statusColor),
    ]);
  }
}
