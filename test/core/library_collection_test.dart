import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showtracker/core/database/tables/enums.dart';
import 'package:showtracker/core/theme/app_theme.dart';
import 'package:showtracker/core/widgets/library_collection.dart';
import 'package:showtracker/core/widgets/status_message.dart';

typedef _Item = ({int id, String title, MediaStatus status});

const _items = <_Item>[
  (id: 1, title: 'Shōgun', status: MediaStatus.watching),
  (id: 2, title: 'Severance', status: MediaStatus.watching),
  (id: 3, title: 'The Bear', status: MediaStatus.planToWatch),
  (id: 4, title: 'Dark', status: MediaStatus.completed),
];

/// Come Android 14+: i caratteri grandi crescono meno di quelli piccoli.
class _NonLinearScaler extends TextScaler {
  const _NonLinearScaler();
  @override
  double scale(double fontSize) =>
      fontSize <= 16 ? fontSize * 1.5 : 24 + (fontSize - 16) * .9;
  @override
  double get textScaleFactor => 1.5;
}

Widget _screen(AsyncValue<List<_Item>> items,
        {double scale = 1, TextScaler? scaler}) =>
    MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: scaler ?? TextScaler.linear(scale)),
          child: child!),
      home: LibraryCollectionScreen<_Item>(
        icon: Icons.live_tv_outlined,
        title: 'Le mie serie',
        searchHint: 'Filtra le tue serie…',
        allLabel: 'Tutte',
        allNoun: 'tutte le serie',
        statuses: const [
          (status: MediaStatus.watching, label: 'In visione'),
          (status: MediaStatus.planToWatch, label: 'Da vedere'),
          (status: MediaStatus.completed, label: 'Completate'),
          (status: MediaStatus.paused, label: 'In pausa'),
          (status: MediaStatus.dropped, label: 'Abbandonate'),
        ],
        items: items,
        statusOf: (i) => i.status,
        titleOf: (i) => i.title,
        keyOf: (i) => i.id,
        fallbackRoute: '/series',
        posterBuilder: (_, i, size) => LibraryPosterCard(
          size: size,
          title: i.title,
          subtitle: 'poster',
          onTap: () {},
          thumbnail: const ColoredBox(color: Colors.black),
        ),
        rowBuilder: (_, i) => LibraryListRow(
          title: i.title,
          subtitle: 'riga',
          onTap: () {},
          thumbnail: const ColoredBox(color: Colors.black),
        ),
        empty: const StatusMessage(
            icon: Icons.tv_off_rounded, title: 'Nessuna serie aggiunta'),
      ),
    );

/// Schermo alto: le righe di «Tutte» sono lazy e fuori vista non esistono.
void _tallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(400, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('Tutte mostra righe per stato, lo stato apre la lista verticale',
      (tester) async {
    _tallView(tester);
    await tester.pumpWidget(_screen(const AsyncValue.data(_items)));
    expect(find.text('In visione  2'), findsOneWidget);
    expect(find.text('Da vedere  1'), findsOneWidget);
    // Stati vuoti: niente riga in «Tutte», ma il filtro resta.
    expect(find.text('In pausa  0'), findsNothing);
    expect(find.bySemanticsLabel('In pausa, 0'), findsOneWidget);
    expect(find.byType(LibraryPosterCard), findsNWidgets(4));
    expect(find.byType(LibraryListRow), findsNothing);

    await tester.tap(find.byTooltip('Vedi tutti: In visione'));
    await tester.pump();
    expect(find.byType(LibraryListRow), findsNWidgets(2));
    expect(find.byType(LibraryPosterCard), findsNothing);
    expect(find.text('The Bear'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Tutte, 4'));
    await tester.pump();
    expect(find.byType(LibraryPosterCard), findsNWidgets(4));
    expect(tester.takeException(), isNull);
  });

  testWidgets('la ricerca senza risultati propone di mostrare tutte',
      (tester) async {
    _tallView(tester);
    await tester.pumpWidget(_screen(const AsyncValue.data(_items)));
    await tester.tap(find.text('Vedi tutti').first);
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'dune');
    await tester.pump();
    expect(find.text('Nessun risultato in «In visione» per «dune»'),
        findsOneWidget);
    expect(find.bySemanticsLabel('In visione, 0'), findsOneWidget);
    await tester.tap(find.text('Mostra tutte'));
    await tester.pump();
    expect(find.byType(LibraryPosterCard), findsNWidgets(4));
    expect(find.text('dune'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('libreria vuota, caricamento ed errore', (tester) async {
    await tester.pumpWidget(_screen(const AsyncValue.data([])));
    expect(find.text('Nessuna serie aggiunta'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.pumpWidget(_screen(const AsyncValue.loading()));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pumpWidget(
        _screen(AsyncValue.error(Exception('x'), StackTrace.empty)));
    expect(find.text('Caricamento non riuscito'), findsOneWidget);
    expect(find.textContaining('Exception'), findsNothing);
  });

  testWidgets('schermo stretto e testo al 200% senza overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_screen(const AsyncValue.data(_items), scale: 2));
    expect(tester.takeException(), isNull);
    // I filtri scorrono in orizzontale invece di ridurre il testo.
    final chip = find.bySemanticsLabel('In visione, 2');
    await tester.ensureVisible(chip);
    await tester.pump();
    await tester.tap(chip);
    await tester.pump();
    expect(find.byType(LibraryListRow), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  test('date brevi e voti in italiano', () {
    final now = DateTime(2026, 12, 18);
    expect(formatLibraryReleaseDate(DateTime(2026, 3, 6), now: now), '6 mar');
    expect(
        formatLibraryReleaseDate(DateTime(2027, 3, 6), now: now), '6 mar 2027');
    expect(formatLibraryRating(9), '9,0');
  });

  testWidgets('copertine senza overflow con la scala non lineare di Android',
      (tester) async {
    await tester.pumpWidget(_screen(const AsyncValue.data(_items),
        scaler: const _NonLinearScaler()));
    await tester.pumpAndSettle();
    expect(find.text('poster'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
