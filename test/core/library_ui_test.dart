import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showtracker/core/theme/app_theme.dart';
import 'package:showtracker/core/widgets/library_header_link.dart';
import 'package:showtracker/core/widgets/library_media_card.dart';
import 'package:showtracker/core/widgets/library_tabs.dart';
import 'package:showtracker/core/widgets/section_header_title.dart';

void main() {
  testWidgets('Header Serie, Film e Giochi mantengono lo stesso asse visivo',
      (tester) async {
    for (final (label, icon) in [
      ('Serie', Icons.live_tv_outlined),
      ('Film', Icons.movie_outlined),
      ('Giochi', Icons.videogame_asset_outlined)
    ]) {
      var opened = 0;
      await tester.pumpWidget(MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(
              body: LibraryHeaderLink(
                  icon: icon,
                  title: label,
                  subtitle: const Text('42'),
                  tooltip: 'Libreria',
                  onTap: () => opened++))));
      final symbol =
          label == 'Serie' ? find.byType(SeriesSymbol) : find.byIcon(icon);
      expect(tester.getCenter(symbol).dy,
          closeTo(tester.getCenter(find.text(label)).dy, .5));
      await tester.tap(symbol);
      await tester.tap(find.text('42'));
      expect(opened, 2);
    }
  });

  for (final size in [320.0, 390.0, 600.0]) {
    testWidgets(
        'Le immagini mantengono le misure con metadati diversi a $size dp',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(size, 860);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      const image = ValueKey('cover');
      for (final (featured, upcoming) in [
        (true, false),
        (false, false),
        (false, true)
      ]) {
        Size? frame;
        double? baseline;
        for (final lines in [1, 2, 6]) {
          tester.platformDispatcher.textScaleFactorTestValue =
              lines == 6 ? 2 : 1;
          final info = Column(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < lines; i++) const Text('Info'),
          ]);
          await tester.pumpWidget(MaterialApp(
              theme: AppTheme.dark(),
              home: Scaffold(
                  body: SingleChildScrollView(
                      child: LibraryMediaCard(
                title: lines == 6
                    ? 'Il Signore degli Anelli: Gli Anelli del Potere'
                    : 'Titolo',
                kicker: featured ? 'DA VEDERE' : null,
                upcoming: upcoming,
                thumbnail:
                    const ColoredBox(key: image, color: AppColors.surface),
                details: featured || upcoming ? info : null,
                footer: featured || upcoming ? null : info,
                onTap: () {},
                action: upcoming
                    ? null
                    : MediaCheck(
                        featured: featured, label: 'Visto', onTap: () {}),
              )))));
          final rect = tester.getRect(find.byKey(image));
          frame ??= rect.size;
          expect(rect.size, frame);
          if (!upcoming && !featured) {
            final title =
                find.textContaining(lines == 6 ? 'Il Signore' : 'Titolo');
            expect(tester.getTopLeft(title).dy, closeTo(rect.top, .5));
            expect(tester.getRect(find.byTooltip('Visto')).bottom,
                closeTo(rect.bottom, .5));
          }
          if (!upcoming && lines < 6) {
            final y = tester.getTopLeft(find.text('Titolo')).dy;
            baseline ??= y;
            expect(y, baseline);
          }
          if (lines == 6) {
            expect(tester.getBottomLeft(find.text('Info').last).dy,
                greaterThan(rect.bottom));
          }
          expect(tester.takeException(), isNull);
        }
      }
    });

    testWidgets('Titolo lungo, selettore e azione separata a $size dp',
        (tester) async {
      var opened = 0;
      var checked = 0;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(size, 860);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      for (final scale in [1.0, 1.3, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(MaterialApp(
            theme: AppTheme.dark(),
            home: DefaultTabController(
                length: 3,
                child: Scaffold(
                    body: ListView(children: [
                  const LibraryTabs(
                      labels: ['Backlog', 'In Uscita', 'Giocati']),
                  LibraryMediaCard(
                      title: 'La leggenda della montagna nascosta',
                      kicker: 'BACKLOG',
                      thumbnail: const ColoredBox(color: AppColors.divider),
                      onTap: () => opened++,
                      action: MediaCheck(
                          featured: true,
                          label: 'Valuta',
                          onTap: () => checked++)),
                ])))));
        final check = find.byTooltip('Valuta');
        await tester.ensureVisible(check);
        await tester.pumpAndSettle();
        expect(tester.getSize(check).shortestSide, greaterThanOrEqualTo(48));
        await tester.tap(check);
        expect(opened, 0);
        expect(tester.takeException(), isNull);
      }
      expect(checked, 3);
    });
  }

  testWidgets('Le righe tengono struttura e altezza con dati mancanti',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 924);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    LibraryMediaCard card(String id,
            {bool full = true, String? section, Color? color}) =>
        LibraryMediaCard(
          key: ValueKey(id),
          title: id,
          section: section,
          sectionColor: color,
          thumbnail: const ColoredBox(color: AppColors.surface),
          subtitle: full ? const Text('Sottotitolo') : null,
          footer: full ? const Text('Dato') : null,
          badge: full ? const ['S01', 'E02'] : const [],
          onTap: () {},
          action: MediaCheck(featured: false, label: id, onTap: () {}),
        );
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
            body: ListView(children: [
          card('Prima', section: 'In visione', color: AppColors.highlight),
          card('Completa'),
          card('Vuota', full: false),
        ]))));
    Finder within(String id, Finder f) =>
        find.descendant(of: find.byKey(ValueKey(id)), matching: f);
    final full = tester.getRect(find.byKey(const ValueKey('Completa')));
    final empty = tester.getRect(find.byKey(const ValueKey('Vuota')));
    expect(full.height, 112);
    expect(empty.height, full.height);
    expect(tester.getCenter(find.byTooltip('Vuota')) - empty.topLeft,
        tester.getCenter(find.byTooltip('Completa')) - full.topLeft);
    // Titolo in alto, dato sul fondo dell'immagine, etichetta su due righe.
    expect(tester.getRect(within('Completa', find.text('Dato'))).bottom,
        closeTo(full.bottom - 10, .5));
    expect(tester.getTopLeft(within('Completa', find.text('S01'))).dy,
        lessThan(tester.getTopLeft(within('Completa', find.text('E02'))).dy));
    final stripe = within(
        'Prima',
        find.byWidgetPredicate(
            (w) => w is ColoredBox && w.color == AppColors.highlight));
    expect(tester.getTopLeft(stripe).dx, 16);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Riga completa a 320 dp e testo al 200% senza overflow',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 860);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
            body: ListView(children: [
          LibraryMediaCard(
            title: 'Il Signore degli Anelli',
            section: 'Non visti da tempo (12)',
            sectionColor: AppColors.textSecondary,
            thumbnail: const ColoredBox(color: AppColors.surface),
            subtitle: const Text('Il dono degli uomini'),
            footer: const MediaMetric(Icons.star_border, '8.8/10'),
            badge: const ['S01 P4', 'E06'],
            onTap: () {},
            action: MediaCheck(featured: false, label: 'Visto', onTap: () {}),
          ),
        ]))));
    expect(find.bySemanticsLabel(RegExp('S01 P4 E06')), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
  });
}
