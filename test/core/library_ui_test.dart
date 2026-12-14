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
                details: Column(mainAxisSize: MainAxisSize.min, children: [
                  for (var i = 0; i < lines; i++) const Text('Info'),
                ]),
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
            expect(tester.getCenter(find.byTooltip('Visto')).dy,
                closeTo(rect.center.dy, .5));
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
}
