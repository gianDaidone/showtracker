import 'package:flutter_test/flutter_test.dart';
import 'package:showtracker/core/services/notification_service.dart';

void main() {
  String body(int s, int e, String name, [String? season]) =>
      NotificationService.episodeBody(
          seasonNumber: s,
          episodeNumber: e,
          episodeName: name,
          seasonName: season);

  test('codice compatto e titolo tra virgolette', () {
    expect(body(1, 1, 'Episodio pilota', 'Stagione 1'),
        'S01E01 · «Episodio pilota»');
    expect(body(12, 105, 'Finale', 'Season 12'), 'S12E105 · «Finale»');
  });

  test('il titolo segnaposto di TMDB viene omesso', () {
    for (final placeholder in [
      'Episodio 1',
      'Episode 1',
      '  ePiSoDiO 1 ',
      ''
    ]) {
      expect(body(2, 1, placeholder, 'Stagione 2'), 'S02E01');
    }
    expect(body(2, 4, '  Episode 4: Il ritorno  '),
        'S02E04 · «Episode 4: Il ritorno»');
  });

  test('stagioni con nome proprio e parti degli anime lo mantengono', () {
    expect(body(4, 5, '', 'Stagione 1 Parte 2'), 'Stagione 1 Parte 2 · E05');
    expect(
        body(2, 4, 'Addio', '  Arco finale  '), 'Arco finale · E04 · «Addio»');
    expect(body(3, 12, '', '  '), 'S03E12');
  });

  group('testo espanso', () {
    test('riga in grassetto e disponibilità', () {
      expect(
        NotificationService.expandedBody(
          seasonNumber: 1,
          episodeNumber: 1,
          episodeName: 'Episodio pilota',
        ),
        '<b>S01E01 · «Episodio pilota»</b><br>Disponibile oggi',
      );
    });

    test('anime con orario esatto e HTML protetto', () {
      expect(
        NotificationService.expandedBody(
          seasonNumber: 1,
          episodeNumber: 3,
          episodeName: 'Episodio 3',
          seasonName: 'Parte <2> & finale',
          exactTime: true,
        ),
        '<b>Parte &lt;2&gt; &amp; finale · E03</b><br>In onda ora',
      );
    });
  });
}
