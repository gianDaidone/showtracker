import 'package:drift/drift.dart' hide isNull;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:showtracker/core/auth/rawg_auth_state.dart';
import 'package:showtracker/core/database/app_database.dart';
import 'package:showtracker/core/router/app_router.dart';
import 'package:showtracker/core/widgets/library_media_card.dart';
import 'package:showtracker/features/games/data/rawg_service.dart';
import 'package:showtracker/features/games/presentation/search_games_screen.dart';
import 'package:showtracker/features/games/providers/games_providers.dart';

import '../../../support/app_test_harness.dart';

class _BrokenGames extends TrackedGamesNotifier {
  @override
  Stream<List<TrackedGame>> build() =>
      Stream.error(StateError('SqliteException(11): dettaglio tecnico'));
}

void main() {
  const failed = 'Impossibile aggiornare lo stato del gioco';

  Future<AppTestHarness> open(WidgetTester tester, MediaStatus status) async {
    final app = (await tester.runAsync(() =>
        AppTestHarness.create(rawgAuth: const RawgAuthenticated('test-key'))))!;
    addTearDown(() => app.dispose(tester));
    await tester.runAsync(() async {
      await app.db.gamesDao.insertGame(TrackedGamesCompanion(
        rawgId: const Value(1),
        title: const Value('Portal'),
        status: Value(status),
        releaseDate: Value(DateTime(2020)),
        addedAt: Value(DateTime(2026)),
      ));
      await app.db.customStatement('CREATE TRIGGER blocco BEFORE UPDATE '
          "ON tracked_games BEGIN SELECT RAISE(ABORT, 'disco pieno'); END");
    });
    app.container.listen(trackedGamesProvider, (_, __) {});
    await tester
        .runAsync(() => app.container.read(trackedGamesProvider.future));
    await app.pump(tester);
    await tester.tap(find.text('Giochi').last);
    await app.flush(tester);
    return app;
  }

  MediaCheck check(WidgetTester tester) =>
      tester.widget<MediaCheck>(find.byType(MediaCheck));

  // Il tocco avvia una scrittura SQLite: deve partire fuori dal fake clock.
  Future<void> tapSaving(WidgetTester tester, Finder target) =>
      tester.runAsync(() => tester.tap(target));

  Future<void> tapCheck(WidgetTester tester, AppTestHarness app) async {
    await tapSaving(tester, find.byType(MediaCheck));
    await app.flush(tester);
  }

  for (final fold in [false, true]) {
    testWidgets(
        fold
            ? 'abbandono non salvato: avviso e card di nuovo attiva'
            : 'voto non salvato: avviso e card di nuovo attiva',
        (tester) async {
      final app = await open(tester, MediaStatus.planToWatch);
      await tapCheck(tester, app);
      if (fold) {
        await tapSaving(tester, find.text('Ho abbandonato il gioco'));
      } else {
        await tester.tap(find.text('8'));
        await tester.pump();
        await tapSaving(tester, find.text('Conferma'));
      }
      await app.flush(tester);

      expect(find.text(failed), findsOneWidget);
      expect(check(tester).busy, isFalse);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 3));
    });
  }

  testWidgets('ritorno al backlog non salvato: avviso', (tester) async {
    final app = await open(tester, MediaStatus.dropped);
    await tester.tap(find.text('Giocati'));
    await app.flush(tester);
    await tapCheck(tester, app);

    expect(find.text(failed), findsOneWidget);
    expect(check(tester).busy, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('card sparita con il foglio aperto: nessun errore',
      (tester) async {
    final app = await open(tester, MediaStatus.planToWatch);
    await tapCheck(tester, app);
    await tester.runAsync(() => app.db.gamesDao.deleteGame(1));
    await app.flush(tester);
    expect(find.byType(MediaCheck), findsNothing);
    await tapSaving(tester, find.text('Ho abbandonato il gioco'));
    await app.flush(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('Ho abbandonato il gioco'), findsNothing);
  });

  testWidgets('libreria giochi illeggibile: nessun testo tecnico',
      (tester) async {
    final app = (await tester.runAsync(() => AppTestHarness.create(
            rawgAuth: const RawgAuthenticated('test-key'),
            overrides: [
              trackedGamesProvider.overrideWith(_BrokenGames.new),
            ])))!;
    addTearDown(() => app.dispose(tester));
    await app.pump(tester);
    await tester.tap(find.text('Giochi').last);
    await app.flush(tester);
    for (final tab in ['Backlog', 'In Uscita', 'Giocati']) {
      await tester.tap(find.text(tab));
      await app.flush(tester);
      expect(
          find.text(
              'Caricamento non riuscito. Controlla la connessione e riprova.'),
          findsOneWidget,
          reason: tab);
      expect(find.textContaining('SqliteException'), findsNothing);
    }
  });

  testWidgets('ricerca giochi fallita: nessun testo tecnico', (tester) async {
    final client = MockClient(
        (_) async => throw http.ClientException('offline: key=segreta'));
    final app = (await tester.runAsync(() => AppTestHarness.create(
        rawgAuth: const RawgAuthenticated('test-key'),
        rawgService: RawgService(client))))!;
    addTearDown(() => app.dispose(tester));
    await app.pump(tester);
    app.container.read(appRouterProvider).push('/games/search');
    await app.flush(tester);
    expect(find.byType(SearchGamesScreen), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'portal');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await app.flush(tester);
    await tester.pump(const Duration(seconds: 1));
    await app.flush(tester);

    expect(
        find.text(
            'Impossibile caricare i contenuti. Controlla la connessione e riprova.'),
        findsOneWidget);
    expect(find.textContaining('ClientException'), findsNothing);
    expect(find.textContaining('segreta'), findsNothing);
  });
}
