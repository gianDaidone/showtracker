import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:showtracker/core/router/app_router.dart';
import 'package:showtracker/core/widgets/animated_refresh_button.dart';
import 'package:showtracker/features/games/data/rawg_service.dart';
import 'package:showtracker/features/series/data/tmdb_service.dart';

import '../support/app_test_harness.dart';

/// Il pulsante «aggiorna» dei dettagli film e giochi, con provider e servizi
/// reali e il solo trasporto simulato.
void main() {
  for (final domain in ['movies', 'games']) {
    group(domain, () {
      late Future<http.Response> Function() respond;

      http.Response detail(String title) => http.Response(
          jsonEncode({'id': 42, 'slug': 'x', 'title': title, 'name': title}),
          200);

      Future<AppTestHarness> open(WidgetTester tester) async {
        final client = MockClient((request) {
          // Schermate e negozi del gioco: vuoti, non riguardano il pulsante.
          if (RegExp(r'/games/42/').hasMatch(request.url.path)) {
            return Future.value(http.Response('{"results":[]}', 200));
          }
          return respond();
        });
        final app = (await tester.runAsync(() => AppTestHarness.create(
              tmdbService: TmdbService(client),
              rawgService: RawgService(client),
            )))!;
        addTearDown(() => app.dispose(tester));
        respond = () async => detail('Prima versione');
        await app.pump(tester);
        app.container.read(appRouterProvider).push('/$domain/detail/42');
        await app.flush(tester);
        expect(find.text('Prima versione'), findsWidgets);
        return app;
      }

      RefreshState state(WidgetTester tester) => tester
          .widget<AnimatedRefreshButton>(find.byType(AnimatedRefreshButton))
          .state;

      testWidgets('rete lenta: conferma solo a risposta arrivata',
          (tester) async {
        final app = await open(tester);
        final pending = Completer<http.Response>();
        respond = () => pending.future;

        await tester.tap(find.byType(AnimatedRefreshButton));
        await app.flush(tester);
        await tester.pump(const Duration(seconds: 2));
        await app.flush(tester);
        expect(state(tester), RefreshState.refreshing);
        expect(find.text('Prima versione'), findsWidgets);

        pending.complete(detail('Seconda versione'));
        await app.flush(tester);
        expect(state(tester), RefreshState.success);
        expect(find.text('Seconda versione'), findsWidgets);

        await tester.pump(const Duration(seconds: 2));
        expect(state(tester), RefreshState.idle);
      });

      testWidgets('senza rete: errore sul pulsante, dati ancora visibili',
          (tester) async {
        final app = await open(tester);
        respond = () async => throw http.ClientException('offline');

        await tester.tap(find.byType(AnimatedRefreshButton));
        await app.flush(tester);
        await tester.pump(const Duration(seconds: 1));
        await app.flush(tester);
        expect(find.text('Prima versione'), findsWidgets);
        expect(state(tester), RefreshState.error);

        await tester.pump(const Duration(seconds: 2));
        expect(state(tester), RefreshState.idle);
        expect(find.text('Prima versione'), findsWidgets);

        // Tornata la rete, lo stesso pulsante funziona di nuovo.
        respond = () async => detail('Seconda versione');
        await tester.tap(find.byType(AnimatedRefreshButton));
        await app.flush(tester);
        await tester.pump(const Duration(seconds: 1));
        await app.flush(tester);
        expect(state(tester), RefreshState.success);
        expect(find.text('Seconda versione'), findsWidgets);
        await tester.pump(const Duration(seconds: 2));
      });

      testWidgets('uscire durante l’aggiornamento non produce errori',
          (tester) async {
        final app = await open(tester);
        final pending = Completer<http.Response>();
        respond = () => pending.future;
        await tester.tap(find.byType(AnimatedRefreshButton));
        await app.flush(tester);
        app.container.read(appRouterProvider).pop();
        await app.flush(tester);
        expect(find.byType(AnimatedRefreshButton), findsNothing);
        pending.complete(detail('Seconda versione'));
        await app.flush(tester);
        await tester.pump(const Duration(seconds: 4));
        expect(tester.takeException(), isNull);
      });
    });
  }
}
