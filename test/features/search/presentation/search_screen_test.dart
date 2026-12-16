import 'package:drift/drift.dart' hide isNull;
import 'package:showtracker/core/database/app_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:showtracker/core/paged_search.dart';
import 'package:showtracker/core/theme/app_theme.dart';
import 'package:showtracker/features/search/data/discover_rules.dart';
import 'package:showtracker/features/search/presentation/discover_view.dart';
import 'package:showtracker/features/search/presentation/search_screen.dart';
import 'package:showtracker/features/search/providers/discover_providers.dart';
import 'package:showtracker/features/series/data/models/tmdb_show.dart';
import 'package:showtracker/features/series/providers/series_providers.dart';
import 'package:showtracker/features/movies/data/models/tmdb_movie.dart';
import 'package:showtracker/features/movies/providers/movies_providers.dart';
import 'package:showtracker/features/games/data/models/rawg_game.dart';
import 'package:showtracker/features/games/providers/games_providers.dart';

import '../../../support/app_test_harness.dart';

void main() {
  for (final query in ['', 'zelda']) {
    testWidgets(
        'offline Cerca mostra messaggio leggibile e retry (query="$query")',
        (tester) async {
      var online = false;
      var requests = 0;
      Future<SearchPage<TmdbShow>> fetch() async {
        requests++;
        if (!online) {
          throw http.ClientException(
              'SocketException: Failed host lookup api.themoviedb.org');
        }
        return const SearchPage(
            items: [TmdbShow(id: 42, name: 'Risultato dopo riconnessione')],
            hasMore: false);
      }

      final app =
          (await tester.runAsync(() => AppTestHarness.create(overrides: [
                showDiscoverProvider(DiscoverList.trending).overrideWith(
                  () => PagedListNotifier<TmdbShow>(
                      (_) => (_) => fetch(), (show) => show.id),
                ),
                showSearchProvider.overrideWith2((query) =>
                    PagedSearchNotifier<TmdbShow>(
                        query, (_) => (_, __) => fetch(), (show) => show.id)),
              ])))!;
      addTearDown(() => app.dispose(tester));
      await tester.pumpWidget(UncontrolledProviderScope(
        container: app.container,
        child: MaterialApp(
            theme: AppTheme.dark(),
            home: const SearchScreen(initialFilter: 'series')),
      ));
      await app.flush(tester);
      if (query.isNotEmpty) {
        await tester.enterText(find.byType(TextField), query);
        await tester.pump(const Duration(milliseconds: 400));
        await app.flush(tester);
      }
      expect(find.textContaining('Controlla la connessione'), findsOneWidget);
      for (final raw in [
        'ClientException',
        'SocketException',
        'api.themoviedb.org'
      ]) {
        expect(find.textContaining(raw), findsNothing);
      }
      expect(find.text('Riprova'), findsOneWidget);
      final beforeRetry = requests;
      online = true;
      await tester.tap(find.text('Riprova'));
      await app.flush(tester);
      expect(requests, beforeRetry + 1);
      expect(find.text('Risultato dopo riconnessione'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('discovery riprova e nasconde i titoli aggiunti senza refetch',
      (tester) async {
    var requests = 0;
    final app = (await tester.runAsync(() => AppTestHarness.create(overrides: [
          showDiscoverProvider(DiscoverList.trending).overrideWith(
            () => PagedListNotifier<TmdbShow>(
              (_) => (page) async {
                requests++;
                if (requests == 1) throw StateError('offline di prova');
                return const SearchPage(
                  items: [TmdbShow(id: 42, name: 'Serie da scoprire')],
                  hasMore: false,
                );
              },
              (show) => show.id,
            ),
          ),
        ])))!;
    addTearDown(() => app.dispose(tester));
    await tester.pumpWidget(UncontrolledProviderScope(
      container: app.container,
      child: MaterialApp(
        theme: AppTheme.dark(),
        home: const SearchScreen(initialFilter: 'series'),
      ),
    ));
    await app.flush(tester);
    expect(find.text('Riprova'), findsOneWidget);
    expect(requests, 1);
    await tester.tap(find.text('Riprova'));
    await app.flush(tester);
    expect(find.text('Serie da scoprire'), findsOneWidget);
    expect(requests, 2);
    await tester.runAsync(() => app.db.showsDao.insertShow(
          TrackedShowsCompanion(
            tmdbId: const Value(42),
            title: const Value('Serie da scoprire'),
            status: const Value(MediaStatus.planToWatch),
            addedAt: Value(DateTime(2026, 1, 1)),
          ),
        ));
    await app.flush(tester);
    expect(find.text('Serie da scoprire'), findsNothing);
    expect(requests, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('query vuota, debounce e clear non fanno richieste inutili',
      (tester) async {
    final queries = <String>[];
    var discoveries = 0;
    final app = (await tester.runAsync(() => AppTestHarness.create(overrides: [
          showDiscoverProvider(DiscoverList.trending).overrideWith(
            () => PagedListNotifier<TmdbShow>(
              (_) => (page) async {
                discoveries++;
                return const SearchPage(items: [], hasMore: false);
              },
              (show) => show.id,
            ),
          ),
          showSearchProvider.overrideWith2((query) => PagedSearchNotifier(
                query,
                (_) => (q, page) async {
                  queries.add(q);
                  return const SearchPage<TmdbShow>(items: [], hasMore: false);
                },
                (show) => show.id,
              )),
        ])))!;
    addTearDown(() => app.dispose(tester));
    await tester.pumpWidget(UncontrolledProviderScope(
      container: app.container,
      child: MaterialApp(
        theme: AppTheme.dark(),
        home: const SearchScreen(initialFilter: 'series'),
      ),
    ));
    await app.flush(tester);
    expect(find.byType(DiscoverView), findsOneWidget);
    expect(discoveries, 1);
    expect(queries, isEmpty);

    await tester.enterText(find.byType(TextField), 'z');
    await tester.pump(const Duration(milliseconds: 500));
    expect(queries, isEmpty);
    await tester.enterText(find.byType(TextField), 'zel');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(find.byType(TextField), 'zelda');
    await tester.pump(const Duration(milliseconds: 399));
    expect(queries, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    await app.flush(tester);
    expect(queries, ['zelda']);
    expect(find.byType(DiscoverView), findsNothing);

    await tester.enterText(find.byType(TextField), '');
    await app.flush(tester);
    expect(find.byType(DiscoverView), findsOneWidget);
    expect(queries, ['zelda']);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Tutti: righe senza overflow a testo grande, risultati divisi per tipo',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    const long = 'Un titolo molto lungo che va su due righe intere';
    PagedListNotifier<T> discover<T>(T item, int Function(T) id) =>
        PagedListNotifier<T>(
            (_) => (_) async => SearchPage(items: [item], hasMore: false), id);
    PagedSearchNotifier<T> search<T>(String q, T item, int Function(T) id) =>
        PagedSearchNotifier<T>(
            q,
            (_) => (_, __) async => SearchPage(items: [item], hasMore: false),
            id);
    final app = (await tester.runAsync(() => AppTestHarness.create(overrides: [
          showDiscoverProvider(DiscoverList.trending).overrideWith(
              () => discover(const TmdbShow(id: 1, name: long), (s) => s.id)),
          movieDiscoverProvider(DiscoverList.trending).overrideWith(
              () => discover(const TmdbMovie(id: 2, title: long), (m) => m.id)),
          gameDiscoverProvider(DiscoverList.trending).overrideWith(() =>
              discover(
                  const RawgGame(id: 3, slug: 'g', name: long), (g) => g.id)),
          showSearchProvider.overrideWith2((q) => search(
              q, const TmdbShow(id: 11, name: 'Serie trovata'), (s) => s.id)),
          movieSearchProvider.overrideWith2((q) => search(
              q, const TmdbMovie(id: 12, title: 'Film trovato'), (m) => m.id)),
          gameSearchProvider.overrideWith2((q) => search(
              q,
              const RawgGame(id: 13, slug: 'g', name: 'Gioco trovato'),
              (g) => g.id)),
        ])))!;
    addTearDown(() => app.dispose(tester));
    await tester.pumpWidget(UncontrolledProviderScope(
      container: app.container,
      child: MaterialApp(
        theme: AppTheme.dark(),
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!),
        home: const SearchScreen(),
      ),
    ));
    await app.flush(tester);
    // Le tre righe di "Tutti" stanno in una schermata, senza scorrere
    expect(find.text(long).hitTestable(), findsNWidgets(3));
    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel(RegExp('Dati da TMDB')), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'trovato');
    await tester.pump(const Duration(milliseconds: 400));
    await app.flush(tester);
    expect(find.text('3 risultati'), findsOneWidget);
    for (final section in ['Serie TV', 'Film']) {
      // Il nome compare sia nel selettore sia come titolo di sezione
      expect(find.text(section), findsNWidgets(2));
    }
    expect(find.text('Serie trovata'), findsOneWidget);
    expect(find.text('Film trovato'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (width, scale) in [(360.0, 1.0), (392.0, 1.0), (360.0, 2.0)]) {
    testWidgets(
        'schede Per te / Di tendenza / Più votati a ${width}dp e $scale×',
        (tester) async {
      tester.view.physicalSize = Size(width * 3, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final app =
          (await tester.runAsync(() => AppTestHarness.create(overrides: [
                showDiscoverProvider(DiscoverList.trending).overrideWith(
                  () => PagedListNotifier<TmdbShow>(
                      (_) => (_) async =>
                          const SearchPage(items: [], hasMore: false),
                      (show) => show.id),
                ),
              ])))!;
      addTearDown(() => app.dispose(tester));
      await tester.pumpWidget(UncontrolledProviderScope(
        container: app.container,
        child: MaterialApp(
          theme: AppTheme.dark(),
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!),
          home: const SearchScreen(initialFilter: 'series'),
        ),
      ));
      await app.flush(tester);
      for (final label in ['Per te', 'Di tendenza', 'Più votati']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
