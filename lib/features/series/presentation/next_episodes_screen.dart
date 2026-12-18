import '../../../core/widgets/library_tabs.dart';
import '../../sync/presentation/sync_status_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/database/app_database.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/library_header_link.dart';
import '../../../core/widgets/release_timeline.dart';
import '../providers/series_providers.dart';
import 'widgets/next_episode_card.dart';
import 'widgets/upcoming_episode_card.dart';

/// Schermata principale del tab Serie.
/// Due tab: "Da Vedere" (prossimo episodio per serie in visione)
/// e "In Uscita" (episodi futuri delle serie tracciate).
class NextEpisodesScreen extends ConsumerStatefulWidget {
  final int initialTab;
  const NextEpisodesScreen({super.key, this.initialTab = 0});

  @override
  ConsumerState<NextEpisodesScreen> createState() => _NextEpisodesScreenState();
}

class _NextEpisodesScreenState extends ConsumerState<NextEpisodesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
        length: 2, vsync: this, initialIndex: widget.initialTab.clamp(0, 1));
    _tabController.addListener(_onTabChanged);
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  void _onTabChanged() {
    // Invalidate "In Uscita" whenever the user switches to it so the episode
    // names are always fresh (they may have been cached by opening a detail page).
    if (_tabController.index == 1 && !_tabController.indexIsChanging) {
      ref.invalidate(upcomingEpisodesProvider);
    }
  }

  @override
  void didUpdateWidget(NextEpisodesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialTab != oldWidget.initialTab &&
        widget.initialTab != _tabController.index) {
      _tabController.animateTo(widget.initialTab.clamp(0, 1));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Niente whenData: su un ricaricamento restituisce AsyncLoading senza il
    // valore precedente e la lista tornerebbe agli scheletri a ogni episodio
    // segnato. La suddivisione si calcola sui dati, quando ci sono.
    final visibleAsync = ref.watch(visibleWatchingShowsProvider);
    final visible = visibleAsync.value;
    final activeCount =
        visible == null ? 0 : _splitByActivity(visible).active.length;
    final allShowsAsync = ref.watch(trackedShowsProvider);
    final totalCount = allShowsAsync.value?.length ?? 0;
    final isLoading = allShowsAsync.isLoading && !allShowsAsync.hasValue;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // ── Header ────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child:
                  _SeriesHeader(totalCount: totalCount, isLoading: isLoading),
            ),

            // ── TabBar ────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: LibraryTabs(controller: _tabController, labels: [
                activeCount == 0 ? 'Da Vedere' : 'Da Vedere ($activeCount)',
                'In Uscita'
              ]),
            ),

            // ── TabBarView ────────────────────────────────────────────
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _DaVedereTab(shows: visibleAsync),
                  const _InUscitaTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Tab "Da Vedere" ───────────────────────────────────────────────────────────

/// Serie viste negli ultimi 30 giorni e quelle "non viste da tempo".
({
  List<ShowWithWatchedEpisodes> active,
  List<ShowWithWatchedEpisodes> inactive
}) _splitByActivity(List<ShowWithWatchedEpisodes> shows) {
  final threshold = DateTime.now().subtract(const Duration(days: 30));
  final active = <ShowWithWatchedEpisodes>[];
  final inactive = <ShowWithWatchedEpisodes>[];
  for (final item in shows) {
    final last = item.show.lastWatchedAt;
    if (last != null && last.isBefore(threshold)) {
      inactive.add(item);
    } else {
      active.add(item);
    }
  }
  return (active: active, inactive: inactive);
}

class _DaVedereTab extends ConsumerStatefulWidget {
  const _DaVedereTab({required this.shows});
  final AsyncValue<List<ShowWithWatchedEpisodes>> shows;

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

    final allShowsAsync = ref.watch(trackedShowsProvider);
    final totalCount = allShowsAsync.value?.length ?? 0;

    return widget.shows.when(
      skipLoadingOnReload: true,
      loading: () => const _SkeletonListView(featured: true),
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
      data: (shows) {
        final groups = _splitByActivity(shows);
        final daVedere = groups.active;
        final nonVisti = groups.inactive;
        final empty = daVedere.isEmpty && nonVisti.isEmpty;
        // We still need to know if they have ANY shows tracked to show the right empty state
        final watchingRaw =
            ref.read(watchingShowsWithEpisodesProvider).value ?? [];
        if (watchingRaw.isEmpty && empty) {
          return _EmptyWatching(totalCount: totalCount);
        }

        if (empty) {
          return const Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.done_all,
                    size: 64,
                    color: AppColors.success,
                  ),
                  SizedBox(height: 16),
                  Text(
                    'Sei in pari!',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Hai visto tutti gli episodi disponibili delle tue serie. '
                    'Controlla la scheda "In Uscita" per i prossimi episodi.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
          );
        }

        final daVedereIndices = {
          for (var i = 0; i < daVedere.length; i++) daVedere[i].show.id: i,
        };
        final nonVistiIndices = {
          for (var i = 0; i < nonVisti.length; i++) nonVisti[i].show.id: i,
        };

        return CustomScrollView(
          slivers: [
            const SliverPadding(padding: EdgeInsets.only(top: 12)),
            if (daVedere.isNotEmpty) ...[
              SliverList(
                key: const ValueKey('watching-list'),
                delegate: SliverChildBuilderDelegate(
                  (context, index) => NextEpisodeCard(
                    key: ValueKey(daVedere[index].show.id),
                    showData: daVedere[index],
                    featured: index == 0,
                    sectionStart: index == 1,
                  ),
                  // Una rimozione sposta gli indici: la sola ValueKey non
                  // permette al delegate lazy di ritrovare gli elementi vivi.
                  findChildIndexCallback: (key) =>
                      key is ValueKey<int> ? daVedereIndices[key.value] : null,
                  childCount: daVedere.length,
                ),
              ),
            ],
            if (nonVisti.isNotEmpty) ...[
              SliverToBoxAdapter(
                key: const ValueKey('inactive-header'),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Text('Non visti da tempo (${nonVisti.length})',
                      style: Theme.of(context).textTheme.titleLarge),
                ),
              ),
              SliverList(
                key: const ValueKey('inactive-list'),
                delegate: SliverChildBuilderDelegate(
                  (context, index) => NextEpisodeCard(
                    key: ValueKey(nonVisti[index].show.id),
                    showData: nonVisti[index],
                  ),
                  findChildIndexCallback: (key) =>
                      key is ValueKey<int> ? nonVistiIndices[key.value] : null,
                  childCount: nonVisti.length,
                ),
              ),
            ],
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
    final upcomingAsync = ref.watch(upcomingEpisodesProvider);

    return upcomingAsync.when(
      skipLoadingOnReload: true,
      loading: () => const _SkeletonListView(),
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
      data: (items) => items.isEmpty
          ? const _EmptyUpcoming()
          : ReleaseTimeline(
              items: items,
              now: DateTime.now(),
              dateFor: (info) => info.airDate,
              keyFor: (info) => ValueKey((
                info.show.id,
                info.episode.seasonNumber,
                info.episode.episodeNumber,
              )),
              cardBuilder: (context, info) => UpcomingEpisodeCard(
                show: info.show,
                episode: info.episode,
                preciseAirTime: info.preciseAirTime,
                seasonName: info.seasonName,
              ),
            ),
    );
  }
}

// ── Header ────────────────────────────────────────────────────────────────────

class _SeriesHeader extends StatelessWidget {
  final int totalCount;
  final bool isLoading;
  const _SeriesHeader({required this.totalCount, this.isLoading = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: LibraryHeaderLink(
            icon: Icons.live_tv_outlined,
            title: 'Serie',
            tooltip: 'Vai alle mie serie',
            onTap: () => context.push('/series/list'),
            subtitle: isLoading
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : Text('$totalCount',
                    semanticsLabel: '$totalCount titoli in libreria',
                    style: const TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w600,
                        fontSize: 18)),
          ),
        ),
        const SyncStatusAction(),
        LibrarySearchButton(
          onPressed: () => context.go('/search?filter=series'),
          tooltip: 'Cerca serie',
        ),
      ],
    );
  }
}

// ── Stato vuoto "Da Vedere" ───────────────────────────────────────────────────

class _EmptyWatching extends StatelessWidget {
  final int totalCount;
  const _EmptyWatching({required this.totalCount});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.play_circle_outline,
              size: 64,
              color: AppColors.textSecondary,
            ),
            const SizedBox(height: 16),
            const Text(
              'Nessuna serie in visione',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              totalCount == 0
                  ? 'Cerca una serie e inizia a seguirla.'
                  : 'Apri una serie e imposta lo status su "In visione".',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 24),
            if (totalCount == 0)
              FilledButton.icon(
                onPressed: () => context.go('/search?filter=series'),
                icon: const Icon(Icons.search),
                label: const Text('Cerca una serie'),
                style: FilledButton.styleFrom(),
              )
            else
              OutlinedButton.icon(
                onPressed: () => context.push('/series/list'),
                icon:
                    const Icon(Icons.live_tv_outlined, color: AppColors.accent),
                label: const Text(
                  'Vai alle mie serie',
                  style: TextStyle(color: AppColors.accent),
                ),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppColors.accent),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Stato vuoto "In Uscita" ───────────────────────────────────────────────────

class _EmptyUpcoming extends StatelessWidget {
  const _EmptyUpcoming();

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
              'Nessun episodio in uscita',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Quando le serie che segui hanno nuovi episodi in arrivo, li troverai qui.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Skeleton Loader con Header ────────────────────────────────────────────────

class _SkeletonListView extends StatelessWidget {
  final bool featured;
  const _SkeletonListView({this.featured = false});
  @override
  Widget build(BuildContext context) => CustomScrollView(
        slivers: [
          const SliverPadding(padding: EdgeInsets.only(top: 12)),
          if (featured)
            const SliverToBoxAdapter(
                child: NextEpisodeSkeletonCard(featured: true)),
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) => const NextEpisodeSkeletonCard(),
              childCount: 4,
            ),
          ),
        ],
      );
}
