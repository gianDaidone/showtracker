import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/paged_search.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/paged_list_footer.dart';
import '../../games/data/models/rawg_game.dart';
import '../../games/providers/games_providers.dart';
import '../../movies/data/models/tmdb_movie.dart';
import '../../movies/providers/movies_providers.dart';
import '../../series/data/models/tmdb_show.dart';
import '../../series/providers/series_providers.dart';
import '../data/discover_rules.dart';
import '../providers/discover_providers.dart';
import '../providers/search_providers.dart';
import 'widgets/search_result_tile.dart';
import 'widgets/search_error_message.dart';
import 'widgets/search_status.dart';

/// Elementi per riga con il filtro "Tutti": una pagina TMDB.
const _rowCap = 20;

/// Cosa mostra Cerca a barra vuota: con "Tutti" ([type] null) una riga
/// orizzontale per tipo, con un filtro le liste Per te / Di tendenza / Più
/// votati di quel tipo, a scorrimento verticale.
class DiscoverView extends ConsumerStatefulWidget {
  final SearchResultType? type;
  final ValueChanged<SearchResultType> onSeeAll;

  const DiscoverView({super.key, required this.type, required this.onSeeAll});

  @override
  ConsumerState<DiscoverView> createState() => _DiscoverViewState();
}

class _DiscoverViewState extends ConsumerState<DiscoverView> {
  /// Lista scelta con le chip, per tipo: cambiando filtro e tornando indietro
  /// resta quella.
  final _chosen = <SearchResultType, DiscoverList>{};

  @override
  Widget build(BuildContext context) {
    final type = widget.type;
    if (type == null) {
      final types = [
        for (final t in SearchResultType.values)
          if (t != SearchResultType.game || kEnableGames) t,
      ];
      // Le righe si dividono l'altezza disponibile, così con schermi comuni
      // si vedono tutte senza scorrere; su schermi bassi la lista scorre.
      return LayoutBuilder(
        builder: (context, box) => ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 16),
          children: [
            for (final t in types)
              _DiscoverRow(
                type: t,
                height: (box.maxHeight - 24) / types.length,
                onSeeAll: () => widget.onSeeAll(t),
              ),
          ],
        ),
      );
    }

    final hasSeeds = _watchHasSeeds(ref, type);
    if (hasSeeds == null) return const _Spinner();
    final list = _chosen[type] ??
        (hasSeeds ? DiscoverList.forYou : DiscoverList.trending);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ListChips(
          active: list,
          onSelect: (l) => setState(() => _chosen[type] = l),
        ),
        Expanded(
          child: _DiscoverList(
            // Chiave per tipo e lista: altrimenti la posizione di scorrimento
            // passerebbe da una lista all'altra
            key: ValueKey((type, list)),
            type: type,
            list: list,
            hasSeeds: hasSeeds,
          ),
        ),
      ],
    );
  }
}

// ── Dati ──────────────────────────────────────────────────────────────────────

/// Se l'utente ha titoli di [type] da cui partire per "Per te"; null finché i
/// tracciati non sono caricati.
bool? _watchHasSeeds(WidgetRef ref, SearchResultType type) {
  bool? has<T>(AsyncValue<List<T>> a, List<T> Function(List<T>) seeds) =>
      a.hasValue ? seeds(a.requireValue).isNotEmpty : null;
  return switch (type) {
    SearchResultType.series =>
      ref.watch(trackedShowsProvider.select((a) => has(a, showSeeds))),
    SearchResultType.movie =>
      ref.watch(trackedMoviesProvider.select((a) => has(a, movieSeeds))),
    SearchResultType.game =>
      ref.watch(trackedGamesProvider.select((a) => has(a, gameSeeds))),
  };
}

/// Una lista da scoprire già convertita in [SearchResult], senza i titoli che
/// l'utente traccia già (in qualsiasi stato).
class _Feed {
  final AsyncValue<PagedResults<Object?>> async;
  final List<SearchResult> items;
  final VoidCallback loadMore;
  final VoidCallback retry;

  const _Feed({
    required this.async,
    required this.items,
    required this.loadMore,
    required this.retry,
  });
}

_Feed _watchFeed(WidgetRef ref, SearchResultType type, DiscoverList list) {
  switch (type) {
    case SearchResultType.series:
      final p = showDiscoverProvider(list);
      final async = ref.watch(p);
      final tracked = {
        for (final s
            in ref.watch(trackedShowsProvider).value ?? const <TrackedShow>[])
          s.tmdbId,
      };
      return _Feed(
        async: async,
        items: [
          for (final s in async.value?.items ?? const <TmdbShow>[])
            if (!tracked.contains(s.id)) SearchResult.fromShow(s),
        ],
        loadMore: () => ref.read(p.notifier).loadMore(),
        retry: () => ref.invalidate(p),
      );
    case SearchResultType.movie:
      final p = movieDiscoverProvider(list);
      final async = ref.watch(p);
      final tracked = {
        for (final m
            in ref.watch(trackedMoviesProvider).value ?? const <TrackedMovy>[])
          m.tmdbId,
      };
      return _Feed(
        async: async,
        items: [
          for (final m in async.value?.items ?? const <TmdbMovie>[])
            if (!tracked.contains(m.id)) SearchResult.fromMovie(m),
        ],
        loadMore: () => ref.read(p.notifier).loadMore(),
        retry: () => ref.invalidate(p),
      );
    case SearchResultType.game:
      final p = gameDiscoverProvider(list);
      final async = ref.watch(p);
      final tracked = {
        for (final g
            in ref.watch(trackedGamesProvider).value ?? const <TrackedGame>[])
          g.rawgId,
      };
      return _Feed(
        async: async,
        items: [
          for (final g in async.value?.items ?? const <RawgGame>[])
            if (!tracked.contains(g.id)) SearchResult.fromGame(g),
        ],
        loadMore: () => ref.read(p.notifier).loadMore(),
        retry: () => ref.invalidate(p),
      );
  }
}

// ── "Tutti": una riga orizzontale per tipo ────────────────────────────────────

class _DiscoverRow extends ConsumerWidget {
  final SearchResultType type;

  /// Altezza a disposizione della riga, intestazione compresa.
  final double height;
  final VoidCallback onSeeAll;

  const _DiscoverRow(
      {required this.type, required this.height, required this.onSeeAll});

  /// Titolo e anno sotto la copertina, spazi compresi.
  static double textHeight(TextScaler scale) =>
      scale.scale(15 * 1.25 + 13 * 1.4) + 12;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scale = MediaQuery.textScalerOf(context);
    final posterWidth =
        ((MediaQuery.sizeOf(context).width - 56) / 3).clamp(100.0, 170.0);
    final header = math.max(48.0, scale.scale(21 * 1.3)) + 4;
    // La copertina si adatta allo spazio, entro un minimo leggibile
    final posterHeight = (height - header - textHeight(scale) - 8)
        .clamp(64.0, posterWidth * .85)
        .toDouble();
    final rowHeight = posterHeight + textHeight(scale);
    final hasSeeds = _watchHasSeeds(ref, type);

    // "Per te" se ci sono semi; se non dà niente (consigli tutti già
    // tracciati), "Di tendenza", così la riga non resta vuota.
    var list = hasSeeds == true ? DiscoverList.forYou : DiscoverList.trending;
    var feed = hasSeeds == null ? null : _watchFeed(ref, type, list);
    if (feed != null &&
        list == DiscoverList.forYou &&
        feed.async.hasValue &&
        !feed.async.isLoading &&
        feed.items.isEmpty) {
      list = DiscoverList.trending;
      feed = _watchFeed(ref, type, list);
    }

    final items = feed?.items.take(_rowCap).toList() ?? const [];
    final Widget body;
    if (feed == null || (feed.async.isLoading && items.isEmpty)) {
      body = ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        physics: const NeverScrollableScrollPhysics(),
        itemCount: 5,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, __) => Align(
          alignment: Alignment.topCenter,
          child: Container(
            width: posterWidth,
            height: posterHeight,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadii.image),
            ),
          ),
        ),
      );
    } else if (feed.async.hasError && items.isEmpty) {
      body = SearchRowMessage(
          message: searchErrorMessage(feed.async.error!),
          error: true,
          onRetry: feed.retry);
    } else if (items.isEmpty) {
      body = const SearchRowMessage(message: 'Niente da mostrare per ora');
    } else {
      body = ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: items.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, i) => i == items.length
            ? _SeeAllCard(
                width: posterWidth,
                height: posterHeight,
                onTap: onSeeAll,
              )
            : _PosterCard(
                result: items[i],
                width: posterWidth,
                height: posterHeight,
              ),
      );
    }

    final suffix = list == DiscoverList.forYou ? 'per te' : 'di tendenza';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      '${searchTypeLabel(type)} $suffix',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                ),
                IconButton(
                    tooltip: 'Vedi tutti',
                    color: AppColors.textSecondary,
                    onPressed: onSeeAll,
                    icon: const Icon(Icons.chevron_right_rounded)),
              ],
            ),
          ),
          SizedBox(height: rowHeight, child: body),
        ],
      ),
    );
  }
}

class _PosterCard extends StatelessWidget {
  final SearchResult result;
  final double width;
  final double height;

  const _PosterCard({
    required this.result,
    required this.width,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => openSearchResult(context, result),
      borderRadius: BorderRadius.circular(AppRadii.image),
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SearchResultThumbnail(
              url: result.imageUrl,
              type: result.type,
              width: width,
              height: height,
            ),
            const SizedBox(height: 8),
            Text(
              result.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
            ),
            if (result.subtitle?.isNotEmpty == true) ...[
              const SizedBox(height: 2),
              Text(
                result.subtitle!,
                maxLines: 1,
                style: const TextStyle(
                    color: AppColors.textSecondary, fontSize: 13, height: 1.4),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SeeAllCard extends StatelessWidget {
  final double width;
  final double height;
  final VoidCallback onTap;

  const _SeeAllCard({
    required this.width,
    required this.height,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.image),
          side: const BorderSide(color: AppColors.divider),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: width,
            height: height,
            child: Semantics(
              button: true,
              label: 'Vedi tutti',
              excludeSemantics: true,
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: EdgeInsets.all(8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: AppColors.selected,
                        child: Icon(Icons.arrow_forward_rounded,
                            color: AppColors.highlight),
                      ),
                      SizedBox(height: 8),
                      Text('Vedi tutti',
                          style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ── Filtro singolo: chip + lista verticale ────────────────────────────────────

/// Schede testuali con icona; quella attiva è arancione e sottolineata.
class _ListChips extends StatelessWidget {
  final DiscoverList active;
  final ValueChanged<DiscoverList> onSelect;

  const _ListChips({required this.active, required this.onSelect});

  static IconData _icon(DiscoverList l) => switch (l) {
        DiscoverList.forYou => Icons.auto_awesome_outlined,
        DiscoverList.trending => Icons.local_fire_department_outlined,
        DiscoverList.topRated => Icons.star_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final tabs = [
      for (final l in DiscoverList.values)
        _ListTab(
          label: l.label,
          icon: _icon(l),
          selected: l == active,
          onTap: () => onSelect(l),
        ),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      child: LayoutBuilder(builder: (context, box) {
        // Schede distribuite su tutta la riga; se il testo ingrandito non
        // ci sta, la riga scorre invece di rimpicciolire il carattere.
        final scale = MediaQuery.textScalerOf(context);
        var needed = 0.0;
        for (final l in DiscoverList.values) {
          final p = TextPainter(
              text: TextSpan(text: l.label, style: _ListTab.style),
              textScaler: scale,
              textDirection: Directionality.of(context))
            ..layout();
          needed += p.width + 18 + 6 + 2 * _ListTab.padding;
          p.dispose();
        }
        if (needed > box.maxWidth) {
          return SingleChildScrollView(
              scrollDirection: Axis.horizontal, child: Row(children: tabs));
        }
        return Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround, children: tabs);
      }),
    );
  }
}

class _ListTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ListTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  static const padding = 10.0;
  static const style =
      TextStyle(fontFamily: 'Geist', fontSize: 14, fontWeight: FontWeight.w700);

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.highlight : AppColors.muted;
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.chip),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: padding),
            child: Center(
              widthFactor: 1,
              child: IntrinsicWidth(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 10),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(icon, size: 18, color: color),
                      const SizedBox(width: 6),
                      Text(label, style: style.copyWith(color: color)),
                    ]),
                    const SizedBox(height: 8),
                    AnimatedContainer(
                      duration: reduce
                          ? Duration.zero
                          : const Duration(milliseconds: 180),
                      height: 3,
                      decoration: BoxDecoration(
                        color: selected ? AppColors.accent : Colors.transparent,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DiscoverList extends ConsumerWidget {
  final SearchResultType type;
  final DiscoverList list;
  final bool hasSeeds;

  const _DiscoverList({
    super.key,
    required this.type,
    required this.list,
    required this.hasSeeds,
  });

  String get _noun => switch (type) {
        SearchResultType.series => 'serie',
        SearchResultType.movie => 'film',
        SearchResultType.game => 'gioco',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feed = _watchFeed(ref, type, list);
    final paged = feed.async.value;

    if (paged == null || (feed.async.isLoading && feed.items.isEmpty)) {
      if (feed.async.hasError) {
        return SearchStatusMessage(
          icon: Icons.wifi_off_rounded,
          title: 'Caricamento non riuscito',
          message: searchErrorMessage(feed.async.error!),
          error: true,
          onRetry: feed.retry,
        );
      }
      return const _Spinner();
    }

    final hasFooter = paged.hasMore || paged.loadMoreFailed;
    if (feed.items.isEmpty && !hasFooter) {
      final noSeeds = list == DiscoverList.forYou && !hasSeeds;
      return SearchStatusMessage(
        icon: noSeeds ? Icons.auto_awesome_outlined : Icons.explore_outlined,
        title: noSeeds ? 'Ancora nessun consiglio' : 'Niente da mostrare',
        message: noSeeds
            ? 'Segui o completa qualche $_noun e qui troverai dei consigli'
            : 'Prova un\'altra lista o torna più tardi',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: feed.items.length + (hasFooter ? 1 : 0),
      itemBuilder: (_, i) => i == feed.items.length
          ? PagedListFooter(results: paged, onLoadMore: feed.loadMore)
          : SearchResultTile(
              key: ValueKey(feed.items[i].mediaId),
              result: feed.items[i],
            ),
    );
  }
}

// ── Stati comuni ──────────────────────────────────────────────────────────────

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator());
}
