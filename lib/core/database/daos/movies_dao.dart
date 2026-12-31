import 'package:drift/drift.dart';
import '../app_database.dart';

part 'movies_dao.drift.dart';

@DriftAccessor(tables: [TrackedMovies])
class MoviesDao extends DatabaseAccessor<AppDatabase> with _$MoviesDaoMixin {
  MoviesDao(super.db);

  Future<int> insertMovie(TrackedMoviesCompanion movie) =>
      into(trackedMovies).insert(movie);

  Future<TrackedMovy?> getByTmdbId(int tmdbId) =>
      (select(trackedMovies)..where((t) => t.tmdbId.equals(tmdbId)))
          .getSingleOrNull();

  Future<void> updateStatus(int id, MediaStatus status) =>
      (update(trackedMovies)..where((t) => t.id.equals(id)))
          .write(TrackedMoviesCompanion(status: Value(status), updatedAt: Value(DateTime.now())));

  Future<void> updateRating(int id, double? rating) =>
      (update(trackedMovies)..where((t) => t.id.equals(id)))
          .write(TrackedMoviesCompanion(userRating: Value(rating), updatedAt: Value(DateTime.now())));

  /// Allinea i metadati di un film in libreria al dettaglio online, senza
  /// toccare i dati personali né `updatedAt`, che decide i conflitti di sync.
  /// La data segue sempre il servizio, anche se ritirata; titolo e copertina
  /// mancanti non cancellano quelli salvati. I segnaposto restano al recupero
  /// della sync, che ne compila tutti i campi.
  Future<void> updateMetadata(
    int tmdbId, {
    required String title,
    required String? posterPath,
    required int? releaseYear,
    required DateTime? releaseDate,
  }) async {
    final saved = await getByTmdbId(tmdbId);
    if (saved == null || saved.title == 'Sconosciuto') return;
    final updated = saved.copyWith(
      title: title.isEmpty ? saved.title : title,
      posterPath: Value(posterPath ?? saved.posterPath),
      releaseYear: Value(releaseYear),
      releaseDate: Value(releaseDate),
    );
    if (updated == saved) return;
    await (update(trackedMovies)..where((t) => t.id.equals(saved.id)))
        .write(TrackedMoviesCompanion(
      title: Value(updated.title),
      posterPath: Value(updated.posterPath),
      releaseYear: Value(updated.releaseYear),
      releaseDate: Value(updated.releaseDate),
    ));
  }

  Future<int> deleteMovie(int id) =>
      (delete(trackedMovies)..where((t) => t.id.equals(id))).go();

  Stream<List<TrackedMovy>> watchAll() =>
      (select(trackedMovies)
            ..orderBy([(t) => OrderingTerm.desc(t.addedAt)]))
          .watch();

  Stream<List<TrackedMovy>> watchUpcoming() {
    final now = DateTime.now();
    return (select(trackedMovies)
          ..where((t) => t.releaseDate.isBiggerThanValue(now))
          ..orderBy([(t) => OrderingTerm.asc(t.releaseDate)]))
        .watch();
  }
}
