import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:showtracker/core/database/app_database.dart';
import 'package:showtracker/core/database/database_provider.dart';
import 'package:showtracker/core/riverpod_utils.dart';
import 'package:showtracker/features/movies/data/models/tmdb_movie_detail.dart';
import 'package:showtracker/features/movies/providers/movies_providers.dart';
import 'package:showtracker/features/series/data/tmdb_service.dart';
import 'package:showtracker/features/series/providers/series_providers.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer container;
  late Map<String, Object?> remote;
  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    container = ProviderContainer(retry: noProviderRetry, overrides: [
      databaseProvider.overrideWithValue(db),
      tmdbServiceProvider.overrideWithValue(TmdbService(MockClient(
          (_) async => http.Response(jsonEncode(remote), 200)))),
    ]);
    // Riverpod 3 mette in pausa gli stream senza listener, anche keepAlive.
    container.listen(trackedMoviesProvider, (_, __) {});
    await container.read(trackedMoviesProvider.future);
  });
  tearDown(() async {
    container.dispose();
    await db.close();
  });

  test('notifier salva metadati, transizioni e rimozione nello stream reale',
      () async {
    final notifier = container.read(trackedMoviesProvider.notifier);
    expect(await container.read(trackedMoviesProvider.future), isEmpty);
    final added = Completer<List<TrackedMovy>>();
    final removed = Completer<List<TrackedMovy>>();
    var sawMovie = false;
    final sub = container.listen(trackedMoviesProvider, (_, state) {
      final movies = state.value;
      if (movies == null) return;
      if (movies.isNotEmpty) {
        sawMovie = true;
        if (!added.isCompleted) added.complete(movies);
      } else if (sawMovie && !removed.isCompleted) {
        removed.complete(movies);
      }
    });
    addTearDown(sub.close);
    await notifier.addMovie(const TmdbMovieDetail(
      id: 100,
      title: 'Film',
      overview: 'Trama',
      posterPath: '/poster.jpg',
      releaseDate: '2035-12-07',
      genres: [],
    ));
    final streamed = (await added.future).single;
    final movie = (await db.moviesDao.getByTmdbId(100))!;
    expect(streamed.id, movie.id);
    expect(movie.title, 'Film');
    expect(movie.overview, 'Trama');
    expect(movie.posterPath, '/poster.jpg');
    expect(movie.releaseYear, 2035);
    expect(movie.releaseDate, DateTime(2035, 12, 7));
    expect(movie.status, MediaStatus.planToWatch);
    expect(movie.userRating, isNull);

    for (final status in [
      MediaStatus.watching,
      MediaStatus.completed,
      MediaStatus.dropped,
      MediaStatus.planToWatch
    ]) {
      await notifier.updateStatus(movie.id, status);
      expect((await db.moviesDao.getByTmdbId(100))!.status, status);
    }
    await notifier.removeMovie(movie.id);
    expect(await db.moviesDao.getByTmdbId(100), isNull);
    expect(await removed.future, isEmpty);
  });

  test('aggiunta senza metadati opzionali non inventa data, anno o trama',
      () async {
    await container.read(trackedMoviesProvider.notifier).addMovie(
          const TmdbMovieDetail(
              id: 101, title: 'Film annunciato', overview: '', genres: []),
        );
    final movie = (await db.moviesDao.getByTmdbId(101))!;
    expect(movie.overview, isNull);
    expect(movie.releaseDate, isNull);
    expect(movie.releaseYear, isNull);
    expect(movie.posterPath, isNull);
    expect(movie.status, MediaStatus.planToWatch);
  });

  group('dettaglio online di un film in libreria', () {
    final personal = DateTime.utc(2026, 2, 3);

    Future<TrackedMovy> seed({String title = 'Titolo vecchio'}) async {
      await db.moviesDao.insertMovie(TrackedMoviesCompanion(
        tmdbId: const Value(100),
        title: Value(title),
        posterPath: const Value('/vecchia.jpg'),
        status: const Value(MediaStatus.dropped),
        userRating: const Value(6.5),
        userNotes: const Value('nota'),
        releaseYear: const Value(2035),
        releaseDate: Value(DateTime(2035, 12, 1)),
        addedAt: Value(personal),
        updatedAt: Value(personal),
      ));
      return (await db.moviesDao.getByTmdbId(100))!;
    }

    test('aggiorna data, titolo e copertina senza toccare i dati personali',
        () async {
      final before = await seed();
      remote = {
        'id': 100,
        'title': 'Titolo nuovo',
        'poster_path': '/nuova.jpg',
        'release_date': '2036-06-01',
      };
      await container.readFuture(movieDetailProvider(100).future);
      expect(
        await db.moviesDao.getByTmdbId(100),
        before.copyWith(
          title: 'Titolo nuovo',
          posterPath: const Value('/nuova.jpg'),
          releaseYear: const Value(2036),
          releaseDate: Value(DateTime(2036, 6, 1)),
        ),
      );
    });

    test('data ritirata: torna senza data, titolo e copertina restano',
        () async {
      final before = await seed();
      remote = {'id': 100, 'title': '', 'release_date': ''};
      await container.readFuture(movieDetailProvider(100).future);
      expect(
        await db.moviesDao.getByTmdbId(100),
        before.copyWith(
          releaseYear: const Value(null),
          releaseDate: const Value(null),
        ),
      );
    });

    test('un film non in libreria non viene aggiunto', () async {
      remote = {'id': 100, 'title': 'Film', 'release_date': '2036-06-01'};
      await container.readFuture(movieDetailProvider(100).future);
      expect(await db.moviesDao.getByTmdbId(100), isNull);
    });

    test('un segnaposto resta al recupero completo della sync', () async {
      final before = await seed(title: 'Sconosciuto');
      remote = {'id': 100, 'title': 'Film', 'release_date': '2036-06-01'};
      await container.readFuture(movieDetailProvider(100).future);
      expect(await db.moviesDao.getByTmdbId(100), before);
    });
  });
}
