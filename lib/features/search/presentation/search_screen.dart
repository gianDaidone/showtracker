import '../../sync/presentation/sync_status_action.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants.dart';
import '../../../core/paged_search.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_search_field.dart';
import '../../../core/widgets/library_tabs.dart';
import '../../../core/widgets/paged_list_footer.dart';
import '../../../core/widgets/section_header_title.dart';
import '../../games/data/models/rawg_game.dart';
import '../../games/providers/games_providers.dart';
import '../../movies/data/models/tmdb_movie.dart';
import '../../movies/providers/movies_providers.dart';
import '../../series/data/models/tmdb_show.dart';
import '../../series/providers/series_providers.dart';
import '../providers/search_providers.dart';
import 'discover_view.dart';
import 'widgets/search_result_tile.dart';
import 'widgets/search_error_message.dart';
import 'widgets/search_status.dart';

// Filtro attivo

enum _SearchFilter {
  all,
  series,
  movie,
  game;

  /// Il tipo mostrato da questo filtro; null per "Tutti".
  SearchResultType? get resultType => switch (this) {
        all => null,
        series => SearchResultType.series,
        movie => SearchResultType.movie,
        game => SearchResultType.game,
      };

  static _SearchFilter of(SearchResultType type) => switch (type) {
        SearchResultType.series => series,
        SearchResultType.movie => movie,
        SearchResultType.game => game,
      };
}

/// Risultati per tipo mostrati con il filtro "Tutti" (una pagina TMDB).
const _allFilterCap = 20;

_SearchFilter _parseFilter(String? raw) => switch (raw) {
      'series' => _SearchFilter.series,
      'movie' => _SearchFilter.movie,
      'game' => _SearchFilter.game,
      _ => _SearchFilter.all,
    };

// Screen

class SearchScreen extends StatefulWidget {
  final String? initialFilter;
  const SearchScreen({super.key, this.initialFilter});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen>
    with SingleTickerProviderStateMixin {
  static const _filters = [
    (type: _SearchFilter.all, label: 'Tutti'),
    (type: _SearchFilter.series, label: 'Serie TV'),
    (type: _SearchFilter.movie, label: 'Film'),
    if (kEnableGames) (type: _SearchFilter.game, label: 'Giochi'),
  ];

  final _controller = TextEditingController();
  late final TabController _tabs;
  Timer? _debounce;
  String _query = '';
  late _SearchFilter _filter;

  @override
  void initState() {
    super.initState();
    _filter = _parseFilter(widget.initialFilter);
    _tabs = TabController(
        length: _filters.length, initialIndex: _indexOf(_filter), vsync: this)
      ..addListener(_onTab);
  }

  int _indexOf(_SearchFilter f) =>
      math.max(0, _filters.indexWhere((d) => d.type == f));

  void _onTab() {
    final f = _filters[_tabs.index].type;
    if (f != _filter) setState(() => _filter = f);
  }

  void _select(_SearchFilter f) {
    setState(() => _filter = f);
    _tabs.animateTo(_indexOf(f));
  }

  @override
  void didUpdateWidget(SearchScreen old) {
    super.didUpdateWidget(old);
    if (widget.initialFilter != old.initialFilter) {
      _select(_parseFilter(widget.initialFilter));
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _tabs.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.length < 2) {
      setState(() => _query = '');
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) setState(() => _query = trimmed);
    });
  }

  void _onClear() {
    _controller.clear();
    _debounce?.cancel();
    setState(() => _query = '');
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(switch (widget.initialFilter) {
        'game' => '/games',
        'movie' => '/movies',
        _ => '/series'
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).height -
            MediaQuery.viewInsetsOf(context).bottom <
        450;
    final field = AppSearchField(
      controller: _controller,
      hint: 'Cerca serie TV, film e giochi...',
      onChanged: _onChanged,
      onSubmitted: (v) {
        _debounce?.cancel();
        setState(() => _query = v.trim());
      },
      onClear: _onClear,
    );
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            if (!compact)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 16, 4),
                child: Row(children: [
                  IconButton(
                    tooltip: 'Indietro',
                    icon: const Icon(Icons.arrow_back_rounded,
                        color: AppColors.textPrimary),
                    onPressed: _back,
                  ),
                  const SizedBox(width: 2),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: const SectionHeaderTitle(
                          icon: Icons.search_rounded, title: 'Ricerca'),
                    ),
                  ),
                  const SyncStatusAction(),
                  const SizedBox(width: 8),
                  const SearchDataSources(),
                ]),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(16, compact ? 6 : 8, 16, 0),
              child: compact
                  ? Row(children: [
                      BackButton(onPressed: _back),
                      const SyncStatusAction(),
                      Expanded(child: field),
                    ])
                  : field,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: LibraryTabs(
                controller: _tabs,
                labels: [for (final f in _filters) f.label],
              ),
            ),
            Expanded(
              child: _query.isEmpty
                  ? DiscoverView(
                      type: _filter.resultType,
                      onSeeAll: (type) => _select(_SearchFilter.of(type)),
                    )
                  : _Results(query: _query, filter: _filter),
            ),
          ],
        ),
      ),
    );
  }
}

// Risultati

class _Results extends ConsumerWidget {
  final String query;
  final _SearchFilter filter;
  const _Results({required this.query, required this.filter});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showShows =
        filter == _SearchFilter.all || filter == _SearchFilter.series;
    final showMovies =
        filter == _SearchFilter.all || filter == _SearchFilter.movie;
    final showGames =
        filter == _SearchFilter.all || filter == _SearchFilter.game;

    const none = AsyncValue<PagedResults<Never>>.data(PagedResults.empty());
    final AsyncValue<PagedResults<TmdbShow>> showsAsync =
        showShows ? ref.watch(showSearchProvider(query)) : none;
    final AsyncValue<PagedResults<TmdbMovie>> moviesAsync =
        showMovies ? ref.watch(movieSearchProvider(query)) : none;
    final AsyncValue<PagedResults<RawgGame>> gamesAsync =
        showGames ? ref.watch(gameSearchProvider(query)) : none;

    // Spinner a pagina intera solo mentre il provider attivo carica
    final isFullLoading = switch (filter) {
      _SearchFilter.series => showsAsync.isLoading,
      _SearchFilter.movie => moviesAsync.isLoading,
      _SearchFilter.game => gamesAsync.isLoading,
      _ =>
        showsAsync.isLoading && moviesAsync.isLoading && gamesAsync.isLoading,
    };

    if (isFullLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final anyLoading = switch (filter) {
      _SearchFilter.series => showsAsync.isLoading,
      _SearchFilter.movie => moviesAsync.isLoading,
      _SearchFilter.game => gamesAsync.isLoading,
      _ =>
        showsAsync.isLoading || moviesAsync.isLoading || gamesAsync.isLoading,
    };

    // Con "Tutti" ogni tipo resta alla prima pagina (20 risultati), così uno
    // non sommerge gli altri; con un filtro la lista scorre e carica le
    // pagine successive.
    final single = filter != _SearchFilter.all;
    List<T> visible<T>(List<T> items) =>
        single ? items : items.take(_allFilterCap).toList();
    final rawShows = visible(showsAsync.value?.items ?? const <TmdbShow>[]);
    final rawMovies = visible(moviesAsync.value?.items ?? const <TmdbMovie>[]);
    final rawGames = visible(gamesAsync.value?.items ?? const <RawgGame>[]);

    // La lista paginata del filtro attivo (null con "Tutti")
    final (PagedResults<Object?>? paged, VoidCallback? loadMore) =
        switch (filter) {
      _SearchFilter.series => (
          showsAsync.value,
          () => ref.read(showSearchProvider(query).notifier).loadMore(),
        ),
      _SearchFilter.movie => (
          moviesAsync.value,
          () => ref.read(movieSearchProvider(query).notifier).loadMore(),
        ),
      _SearchFilter.game => (
          gamesAsync.value,
          () => ref.read(gameSearchProvider(query).notifier).loadMore(),
        ),
      _ => (null, null),
    };
    final hasFooter = paged != null && (paged.hasMore || paged.loadMoreFailed);

    final results = [
      ...rawShows.map(SearchResult.fromShow),
      ...rawMovies.map(SearchResult.fromMovie),
      ...rawGames.map(SearchResult.fromGame),
    ];

    if (results.isEmpty && !anyLoading) {
      // Una ricerca fallita non è "nessun risultato": prima il messaggio
      // mostrava lo stesso testo e nascondeva l'errore.
      final failed = [
        if (showShows) showsAsync,
        if (showMovies) moviesAsync,
        if (showGames) gamesAsync,
      ].where((a) => a.hasError);
      if (failed.isNotEmpty) {
        return SearchStatusMessage(
          icon: Icons.wifi_off_rounded,
          title: 'Ricerca non riuscita',
          message: searchErrorMessage(failed.first.error!),
          error: true,
          onRetry: () {
            if (showShows && showsAsync.hasError) {
              ref.invalidate(showSearchProvider(query));
            }
            if (showMovies && moviesAsync.hasError) {
              ref.invalidate(movieSearchProvider(query));
            }
            if (showGames && gamesAsync.hasError) {
              ref.invalidate(gameSearchProvider(query));
            }
          },
        );
      }
      final noun = switch (filter) {
        _SearchFilter.series => 'Nessuna serie trovata',
        _SearchFilter.movie => 'Nessun film trovato',
        _SearchFilter.game => 'Nessun gioco trovato',
        _SearchFilter.all => 'Nessun contenuto trovato',
      };
      return SearchStatusMessage(
        icon: Icons.search_off_rounded,
        title: 'Nessun risultato',
        message: '$noun per "$query"',
      );
    }

    // Con un filtro il totale dichiarato dall'API, non solo i caricati
    final count = paged?.totalCount ?? results.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(
            children: [
              Text(
                '$count '
                '${count == 1 ? 'risultato' : 'risultati'}',
                style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600),
              ),
              if (anyLoading) ...[
                const SizedBox(width: 8),
                const SizedBox.square(
                  dimension: 12,
                  child: CircularProgressIndicator(strokeWidth: 1.5),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.only(top: 4, bottom: 24),
            itemCount: results.length + (hasFooter ? 1 : 0),
            itemBuilder: (_, i) {
              if (i == results.length) {
                return PagedListFooter(results: paged!, onLoadMore: loadMore!);
              }
              final r = results[i];
              // Con "Tutti" un titolo di sezione all'inizio di ogni tipo
              final first =
                  !single && (i == 0 || results[i - 1].type != r.type);
              return SearchResultTile(
                key: ValueKey((r.type, r.mediaId)),
                result: r,
                section: first ? searchTypeLabel(r.type) : null,
              );
            },
          ),
        ),
      ],
    );
  }
}
