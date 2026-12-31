import 'package:drift/drift.dart';
import '../app_database.dart';

part 'games_dao.drift.dart';

@DriftAccessor(tables: [TrackedGames])
class GamesDao extends DatabaseAccessor<AppDatabase> with _$GamesDaoMixin {
  GamesDao(super.db);

  Future<int> insertGame(TrackedGamesCompanion game) =>
      into(trackedGames).insert(game, mode: InsertMode.insertOrIgnore);

  Future<TrackedGame?> getByRawgId(int rawgId) =>
      (select(trackedGames)..where((t) => t.rawgId.equals(rawgId)))
          .getSingleOrNull();

  Future<void> updateStatus(int id, MediaStatus status) =>
      (update(trackedGames)..where((t) => t.id.equals(id)))
          .write(TrackedGamesCompanion(status: Value(status), updatedAt: Value(DateTime.now())));

  Future<void> updateRating(int id, double? rating) =>
      (update(trackedGames)..where((t) => t.id.equals(id)))
          .write(TrackedGamesCompanion(userRating: Value(rating), updatedAt: Value(DateTime.now())));

  /// Stato e voto in una sola scrittura: mai uno senza l'altro.
  Future<void> updateStatusAndRating(
          int id, MediaStatus status, double? rating) =>
      (update(trackedGames)..where((t) => t.id.equals(id))).write(
          TrackedGamesCompanion(
              status: Value(status),
              userRating: Value(rating),
              updatedAt: Value(DateTime.now())));

  /// Come `MoviesDao.updateMetadata`: solo titolo, copertina e data di uscita,
  /// senza toccare dati personali e `updatedAt`.
  Future<void> updateMetadata(
    int rawgId, {
    required String title,
    required String? coverUrl,
    required DateTime? releaseDate,
  }) async {
    final saved = await getByRawgId(rawgId);
    if (saved == null || saved.title == 'Sconosciuto') return;
    final updated = saved.copyWith(
      title: title.isEmpty ? saved.title : title,
      coverUrl: Value(coverUrl ?? saved.coverUrl),
      releaseDate: Value(releaseDate),
    );
    if (updated == saved) return;
    await (update(trackedGames)..where((t) => t.id.equals(saved.id)))
        .write(TrackedGamesCompanion(
      title: Value(updated.title),
      coverUrl: Value(updated.coverUrl),
      releaseDate: Value(updated.releaseDate),
    ));
  }

  Future<int> deleteGame(int id) =>
      (delete(trackedGames)..where((t) => t.id.equals(id))).go();

  Stream<List<TrackedGame>> watchAll() =>
      (select(trackedGames)
            ..orderBy([(t) => OrderingTerm.desc(t.addedAt)]))
          .watch();
}
