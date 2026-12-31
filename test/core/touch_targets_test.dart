import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showtracker/core/router/app_router.dart';
import 'package:showtracker/core/theme/app_theme.dart';
import 'package:showtracker/core/widgets/animated_refresh_button.dart';
import 'package:showtracker/features/games/data/models/game_trailer.dart';
import 'package:showtracker/features/games/data/models/rawg_game_detail.dart';
import 'package:showtracker/features/games/providers/games_providers.dart';
import 'package:showtracker/features/series/data/models/tmdb_episode.dart';
import 'package:showtracker/features/series/presentation/widgets/episode_detail_sheet.dart';

import '../support/app_test_harness.dart';

/// Etichetta, ruolo e area di tocco dei pulsanti disegnati a mano. Le posizioni
/// dei cerchi sono quelle di sempre: cambia solo l'area che risponde al tocco.
void main() {
  void expectButton(WidgetTester tester, String label) {
    // Android legge anche il tooltip come descrizione del pulsante.
    final tooltip = find.byTooltip(label);
    final node = tester.getSemantics(
        tooltip.evaluate().isEmpty ? find.bySemanticsLabel(label) : tooltip);
    final data = node.getSemanticsData();
    expect(data.flagsCollection.isButton, isTrue, reason: label);
    expect(data.hasAction(SemanticsAction.tap), isTrue, reason: label);
    expect(node.rect.width, greaterThanOrEqualTo(48), reason: label);
    expect(node.rect.height, greaterThanOrEqualTo(48), reason: label);
  }

  testWidgets('aggiorna: etichetta, stato e 48 dp', (tester) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    Future<void> show(RefreshState state) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          appBar: AppBar(actions: [
            AnimatedRefreshButton(state: state, onPressed: () => taps++),
          ]),
        ),
      ));
      await tester.pumpAndSettle(const Duration(milliseconds: 100),
          EnginePhase.sendSemanticsUpdate, const Duration(seconds: 1));
    }

    await show(RefreshState.idle);
    expectButton(tester, 'Aggiorna');
    final icon = tester.getCenter(find.byIcon(Icons.refresh_rounded));
    expect(icon, const Offset(800 - 28, 28));
    // Appena fuori dal cerchio da 36 dp.
    await tester.tapAt(icon + const Offset(0, 22));
    await tester.tapAt(icon - const Offset(22, 0));
    expect(taps, 2);

    await show(RefreshState.error);
    final failed =
        tester.getSemantics(find.bySemanticsLabel('Errore')).getSemanticsData();
    expect(failed.flagsCollection.isLiveRegion, isTrue);
    expect(failed.hasAction(SemanticsAction.tap), isFalse);
    semantics.dispose();
  });

  testWidgets('dettaglio episodio: chiudi', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = (await tester.runAsync(AppTestHarness.create))!;
    addTearDown(() => app.dispose(tester));
    await app.pump(tester);
    showEpisodeDetailSheet(
      tester.element(find.byType(Scaffold).first),
      showTitle: 'Serie',
      showTmdbId: 42,
      showPosterPath: null,
      season: 1,
      episodeNum: 1,
      episode: const TmdbEpisode(episodeNumber: 1, name: 'Uno'),
    );
    await app.flush(tester);
    expectButton(tester, 'Chiudi');
    final icon = tester.getCenter(find.byIcon(Icons.close));
    final header = find
        .ancestor(
            of: find.byIcon(Icons.close), matching: find.byType(ClipRRect))
        .first;
    expect(icon - tester.getTopLeft(header), const Offset(31, 31));
    await tester.tapAt(icon + const Offset(22, 0));
    await app.flush(tester);
    expect(find.byIcon(Icons.close), findsNothing);
    semantics.dispose();
  });

  testWidgets('dettaglio gioco: schermate, trailer e chiudi', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = (await tester.runAsync(() => AppTestHarness.create(overrides: [
          gameDetailProvider(1).overrideWith((ref) async =>
              RawgGameDetail.fromJson(
                  const {'id': 1, 'slug': 'portal', 'name': 'Portal'})),
          gameScreenshotsProvider(1).overrideWith((ref) async =>
              ['https://example.org/a.jpg', 'https://example.org/b.jpg']),
          gameTrailersProvider(1).overrideWith((ref) async => const [
                GameTrailer(
                    name: 'Lancio', videoUrl: 'https://example.org/v.mp4'),
              ]),
        ])))!;
    addTearDown(() => app.dispose(tester));
    await app.pump(tester);
    app.container.read(appRouterProvider).push('/games/detail/1');
    await app.flush(tester);

    Future<void> openFrom(String label) async {
      await tester.scrollUntilVisible(find.bySemanticsLabel(label), 200,
          scrollable: find.byType(Scrollable).first);
      await app.flush(tester);
      expectButton(tester, label);
      await tester.tap(find.bySemanticsLabel(label));
      await app.flush(tester);
      expectButton(tester, 'Chiudi');
      final icon = tester.getCenter(find.byIcon(Icons.close));
      expect(icon, const Offset(30, 26));
      await tester.tapAt(icon + const Offset(0, 22));
      await app.flush(tester);
      expect(find.byIcon(Icons.close), findsNothing);
    }

    await openFrom('Schermata 1 di 2, apri a schermo intero');
    await openFrom('Riproduci il trailer: Lancio');
    semantics.dispose();
  });
}
