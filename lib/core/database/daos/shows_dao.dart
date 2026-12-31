import 'package:drift/drift.dart';
import '../app_database.dart';

part 'shows_dao.drift.dart';

class ShowWithWatchedEpisodes {
  final TrackedShow show;

  /// Mappa stagione → set di numeri episodio visti.
  final Map<int, Set<int>> watchedBySeason;

  /// Uscita del prossimo episodio da vedere, se già disponibile e datato.
  /// La calcola `visibleWatchingShowsProvider`; dal solo DB resta null.
  final DateTime? nextAiredAt;

  const ShowWithWatchedEpisodes({
    required this.show,
    required this.watchedBySeason,
    this.nextAiredAt,
  });

  ShowWithWatchedEpisodes withNextAiredAt(DateTime? at) =>
      ShowWithWatchedEpisodes(
        show: show,
        watchedBySeason: watchedBySeason,
        nextAiredAt: at,
      );

  int get watchedCount =>
      watchedBySeason.values.fold(0, (sum, s) => sum + s.length);
}

@DriftAccessor(tables: [TrackedShows, TrackedEpisodes, TrackedSeasons])
class ShowsDao extends DatabaseAccessor<AppDatabase> with _$ShowsDaoMixin {
  ShowsDao(super.db);

  // ── Shows: one-shot ──────────────────────────────────────────────────────

  Future<int> insertShow(TrackedShowsCompanion show) =>
      into(trackedShows).insert(show);

  /// Serie e conteggi delle stagioni insieme o per niente: una serie rimasta
  /// senza conteggi non si potrebbe nemmeno riaggiungere.
  Future<int> insertShowWithSeasons(
          TrackedShowsCompanion show, Map<int, int> counts) =>
      transaction(() async {
        final id = await insertShow(show);
        await insertSeasons(id, counts);
        return id;
      });

  Future<List<TrackedShow>> getAll() =>
      (select(trackedShows)..orderBy([(t) => OrderingTerm.desc(t.addedAt)]))
          .get();

  Future<TrackedShow?> getById(int id) =>
      (select(trackedShows)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<TrackedShow?> getByTmdbId(int tmdbId) =>
      (select(trackedShows)..where((t) => t.tmdbId.equals(tmdbId)))
          .getSingleOrNull();

  Future<void> updateStatus(int id, MediaStatus status) =>
      (update(trackedShows)..where((t) => t.id.equals(id))).write(
          TrackedShowsCompanion(
              status: Value(status), updatedAt: Value(DateTime.now())));

  Future<void> updateRating(int id, double? rating) =>
      (update(trackedShows)..where((t) => t.id.equals(id))).write(
          TrackedShowsCompanion(
              userRating: Value(rating), updatedAt: Value(DateTime.now())));

  Future<int> deleteShow(int id) => transaction(() async {
        // La rimozione elimina anche i progressi, senza affidarsi a cascade
        // (le foreign key esistenti non lo prevedono).
        await (delete(trackedEpisodes)..where((t) => t.showId.equals(id))).go();
        await (delete(trackedSeasons)..where((t) => t.showId.equals(id))).go();
        return (delete(trackedShows)..where((t) => t.id.equals(id))).go();
      });

  // ── Shows: stream (reactive) ─────────────────────────────────────────────

  Stream<List<TrackedShow>> watchAll() =>
      (select(trackedShows)..orderBy([(t) => OrderingTerm.desc(t.addedAt)]))
          .watch();

  // ── Episodes: one-shot ───────────────────────────────────────────────────

  /// Inserisce o aggiorna lo stato di un episodio.
  /// Sicuro da chiamare anche se la riga non esiste ancora.
  Future<void> markEpisodeWatched(
    int showId,
    int season,
    int episode, {
    bool watched = true,
  }) =>
      transaction(() async {
        final now = DateTime.now();
        if (watched) {
          await (update(trackedShows)..where((t) => t.id.equals(showId))).write(
              TrackedShowsCompanion(
                  lastWatchedAt: Value(now), updatedAt: Value(now)));
        }

        final updated = await (update(trackedEpisodes)
              ..where(
                (t) =>
                    t.showId.equals(showId) &
                    t.seasonNumber.equals(season) &
                    t.episodeNumber.equals(episode),
              ))
            .write(TrackedEpisodesCompanion(
                watched: Value(watched), updatedAt: Value(now)));

        if (updated == 0) {
          await into(trackedEpisodes).insert(
            TrackedEpisodesCompanion(
              showId: Value(showId),
              seasonNumber: Value(season),
              episodeNumber: Value(episode),
              watched: Value(watched),
              updatedAt: Value(now),
            ),
          );
        }
      });

  Future<List<TrackedEpisode>> getEpisodesByShow(int showId) =>
      (select(trackedEpisodes)
            ..where((t) => t.showId.equals(showId))
            ..orderBy([
              (t) => OrderingTerm.asc(t.seasonNumber),
              (t) => OrderingTerm.asc(t.episodeNumber),
            ]))
          .get();

  /// Tutti e soli gli episodi visti, raggruppabili in memoria per l'export sync.
  /// Una lettura indipendente dal numero di serie, senza payload non visti.
  Future<List<TrackedEpisode>> getAllWatchedEpisodes() =>
      (select(trackedEpisodes)
            ..where((t) => t.watched.equals(true))
            ..orderBy([
              (t) => OrderingTerm.asc(t.showId),
              (t) => OrderingTerm.asc(t.seasonNumber),
              (t) => OrderingTerm.asc(t.episodeNumber),
            ]))
          .get();

  Future<int> countWatchedEpisodes(int showId) async {
    final countExpr = trackedEpisodes.id.count();
    final result = await (selectOnly(trackedEpisodes)
          ..addColumns([countExpr])
          ..where(trackedEpisodes.showId.equals(showId) &
              trackedEpisodes.watched.equals(true)))
        .getSingle();
    return result.read(countExpr) ?? 0;
  }

  Future<void> updateShowMetadata(
    int id,
    int? totalEpisodes,
    int? totalSeasons,
    String? status, {
    Value<String> title = const Value.absent(),
    Value<int?> nextEpisodeNumber = const Value.absent(),
    Value<int?> nextEpisodeSeason = const Value.absent(),
    Value<String?> nextEpisodeName = const Value.absent(),
    Value<DateTime?> nextEpisodeAirDate = const Value.absent(),
  }) async {
    await (update(trackedShows)..where((t) => t.id.equals(id))).write(
      TrackedShowsCompanion(
        title: title,
        totalEpisodes: Value(totalEpisodes),
        totalSeasons: Value(totalSeasons),
        tmdbStatus: Value(status),
        nextEpisodeNumber: nextEpisodeNumber,
        nextEpisodeSeason: nextEpisodeSeason,
        nextEpisodeName: nextEpisodeName,
        nextEpisodeAirDate: nextEpisodeAirDate,
      ),
    );
  }

  // ── Episodes: stream (reactive) ──────────────────────────────────────────

  Stream<List<TrackedEpisode>> watchEpisodesByShow(int showId) =>
      (select(trackedEpisodes)..where((t) => t.showId.equals(showId))).watch();

  // ── Seasons: episodi per stagione (dal DB, senza API) ────────────────────

  /// Salva o aggiorna il numero di episodi per ogni stagione di una serie.
  ///
  /// Con [prune] toglie anche i conteggi delle stagioni assenti da [counts]:
  /// solo se [counts] viene da dati completi e aggiornati. I progressi restano.
  Future<void> insertSeasons(int showId, Map<int, int> counts,
      {bool prune = false}) async {
    await transaction(() async {
      if (prune) {
        await (delete(trackedSeasons)
              ..where((t) =>
                  t.showId.equals(showId) & t.seasonNumber.isNotIn(counts.keys)))
            .go();
      }
      await batch((b) {
        for (final entry in counts.entries) {
          final row = TrackedSeasonsCompanion(
            showId: Value(showId),
            seasonNumber: Value(entry.key),
            episodeCount: Value(entry.value),
          );
          // Il target resta la chiave naturale, non l'id autoincrementale.
          b.insert(
            trackedSeasons,
            row,
            onConflict: DoUpdate(
              (_) => row,
              target: [trackedSeasons.showId, trackedSeasons.seasonNumber],
            ),
          );
        }
      });
    });
  }

  /// Restituisce la mappa stagione→episodeCount per una serie.
  Future<Map<int, int>> getSeasonCounts(int showId) async {
    final rows = await (select(trackedSeasons)
          ..where((t) => t.showId.equals(showId)))
        .get();
    return {for (final r in rows) r.seasonNumber: r.episodeCount};
  }

  /// Una sola query reattiva per tutti i conteggi, condivisa dai consumer.
  /// La chiave esterna è l'id locale della serie, quella interna la stagione.
  Stream<Map<int, Map<int, int>>> watchSeasonCounts() =>
      select(trackedSeasons).watch().map((rows) {
        final result = <int, Map<int, int>>{};
        for (final row in rows) {
          result.putIfAbsent(row.showId, () => {})[row.seasonNumber] =
              row.episodeCount;
        }
        return result;
      });

  /// Restituisce true se almeno un episodio precedente a
  /// [targetSeason]/[targetEpisode] non è ancora segnato come visto.
  Future<bool> hasMissingPreviousEpisodes(
    int showId,
    int targetSeason,
    int targetEpisode,
  ) async {
    if (targetSeason == 1 && targetEpisode <= 1) return false;

    final allEpisodes = await getEpisodesByShow(showId);
    final watchedMap = <int, Set<int>>{};
    for (final ep in allEpisodes.where((e) => e.watched)) {
      watchedMap.putIfAbsent(ep.seasonNumber, () => {}).add(ep.episodeNumber);
    }

    final seasonCounts = await getSeasonCounts(showId);

    for (int s = 1; s <= targetSeason; s++) {
      final maxEp =
          s < targetSeason ? (seasonCounts[s] ?? 0) : targetEpisode - 1;
      final watchedInSeason = watchedMap[s] ?? {};
      for (int e = 1; e <= maxEp; e++) {
        if (!watchedInSeason.contains(e)) return true;
      }
    }
    return false;
  }

  /// Segna come visti in un'unica transazione tutti gli episodi precedenti
  /// a [targetSeason]/[targetEpisode] (stagioni precedenti incluse).
  Future<void> markAllPreviousEpisodesWatched(
    int showId,
    int targetSeason,
    int targetEpisode,
  ) =>
      transaction(() async {
        final now = DateTime.now();
        if (targetSeason > 1 || targetEpisode > 1) {
          await (update(trackedShows)..where((t) => t.id.equals(showId))).write(
              TrackedShowsCompanion(
                  lastWatchedAt: Value(now), updatedAt: Value(now)));
        }

        final seasonCounts = await getSeasonCounts(showId);
        await batch((b) {
          for (int s = 1; s <= targetSeason; s++) {
            final maxEp =
                s < targetSeason ? (seasonCounts[s] ?? 0) : targetEpisode - 1;
            for (int e = 1; e <= maxEp; e++) {
              b.insert(
                trackedEpisodes,
                TrackedEpisodesCompanion(
                  showId: Value(showId),
                  seasonNumber: Value(s),
                  episodeNumber: Value(e),
                  watched: const Value(true),
                  updatedAt: Value(now),
                ),
                mode: InsertMode.insertOrReplace,
              );
            }
          }
        });
      });

  // ── Query aggregata: serie in visione + episodi visti ────────────────────

  /// Emette tutte le serie con status watching/paused già unite ai loro
  /// episodi visti in un'unica query JOIN.
  /// Elimina gli N stream separati di watchedEpisodesBySeason nelle card.
  Stream<List<ShowWithWatchedEpisodes>> watchWatchingShowsWithEpisodes() {
    final query = select(trackedShows).join([
      leftOuterJoin(
        trackedEpisodes,
        trackedEpisodes.showId.equalsExp(trackedShows.id) &
            trackedEpisodes.watched.equals(true),
      ),
    ])
      ..where(
        trackedShows.status.equalsValue(MediaStatus.watching),
      )
      ..orderBy([OrderingTerm.desc(trackedShows.addedAt)]);

    return query.watch().map((rows) {
      final showMap = <int, TrackedShow>{};
      final episodesMap = <int, Map<int, Set<int>>>{};
      final orderedIds = <int>[];

      for (final row in rows) {
        final show = row.readTable(trackedShows);
        final ep = row.readTableOrNull(trackedEpisodes);

        if (!showMap.containsKey(show.id)) {
          showMap[show.id] = show;
          orderedIds.add(show.id);
        }
        if (ep != null) {
          episodesMap
              .putIfAbsent(show.id, () => {})
              .putIfAbsent(ep.seasonNumber, () => {})
              .add(ep.episodeNumber);
        }
      }

      return orderedIds
          .map((id) => ShowWithWatchedEpisodes(
                show: showMap[id]!,
                watchedBySeason: episodesMap[id] ?? {},
              ))
          .toList();
    });
  }
}
