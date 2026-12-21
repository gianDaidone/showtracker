import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

const _res = 'android/app/src/main/res';

String _read(String path) => File(path).readAsStringSync();

void main() {
  final manifest = _read('android/app/src/main/AndroidManifest.xml');
  final strings = _read('$_res/values/strings.xml');

  for (final widget in [
    (
      provider: 'MaratonaWidgetProvider',
      resource: 'maratona',
      label: 'watching',
      title: 'Da Vedere',
      width: 480,
      height: 480
    ),
    (
      provider: 'ProssimamenteWidgetProvider',
      resource: 'prossimamente',
      label: 'upcoming',
      title: 'In Uscita',
      width: 840,
      height: 420
    ),
  ]) {
    test('${widget.title}: nome e descrizione specifici nel selettore', () {
      final receiver =
          RegExp('<receiver\\s[^>]*android:name="\\.${widget.provider}"[^>]*>')
              .firstMatch(manifest)
              ?.group(0);
      expect(receiver, isNotNull);
      expect(receiver,
          contains('android:label="@string/widget_${widget.label}_name"'));
      expect(
          strings,
          contains(
              '<string name="widget_${widget.label}_name">${widget.title}</string>'));
      expect(strings, contains('name="widget_${widget.label}_description"'));
    });

    test('${widget.title}: preview dedicata senza cambiare layout attivo', () {
      final name = 'widget_${widget.resource}';
      final info = _read('$_res/xml/${name}_info.xml');
      expect(
          info, contains('android:previewImage="@drawable/${name}_preview"'));
      expect(info, contains('android:previewLayout="@layout/${name}_preview"'));
      expect(
          info,
          contains(
              'android:description="@string/widget_${widget.label}_description"'));
      expect(info, contains('android:initialLayout="@layout/$name"'));
      expect(info, isNot(contains('ic_launcher')));
      final preview = _read('$_res/layout/${name}_preview.xml');
      expect(preview, contains('@string/widget_${widget.label}_name'));
      expect(preview, contains('@string/widget_preview_first_title'));
      expect(preview, contains('@drawable/widget_preview_scene'));
      expect(RegExp('android:src="https?://').hasMatch(preview), isFalse);
    });

    test('${widget.title}: fallback PNG trasparente con proporzioni corrette',
        () {
      final bytes =
          File('$_res/drawable-nodpi/widget_${widget.resource}_preview.png')
              .readAsBytesSync();
      expect(bytes.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
      final header = ByteData.sublistView(bytes);
      expect(header.getUint32(16), widget.width);
      expect(header.getUint32(20), widget.height);
      expect(bytes.length, greaterThan(1000));
      // PNG RGBA: mantiene trasparenti gli angoli arrotondati nel launcher.
      expect(bytes[25], 6);
    });
  }

  test('i widget seguono il tema chiaro/scuro con la palette dell\'app', () {
    final light = _read('$_res/values/colors.xml');
    final dark = _read('$_res/values-night/colors.xml');
    for (final name in [
      'widget_surface',
      'widget_text_primary',
      'widget_text_secondary',
      'widget_accent_text',
      'widget_divider',
    ]) {
      expect(light, contains('name="$name"'));
      expect(dark, contains('name="$name"'));
    }
    expect(dark, contains('<color name="widget_surface">#1E1E2E</color>'));
    // Da Android 12 la palette è quella dinamica di sistema, come i widget
    // Google; sotto restano i colori di AppColors.
    final dynamicLight = _read('$_res/values-v31/colors.xml');
    final dynamicDark = _read('$_res/values-night-v31/colors.xml');
    for (final name in [
      'widget_surface',
      'widget_surface_variant',
      'widget_text_primary',
      'widget_text_secondary',
      'widget_accent_text',
      'widget_accent_tint',
      'widget_divider',
    ]) {
      expect(dynamicLight,
          matches(RegExp('name="$name">@android:color/system_[a-z0-9_]+<')));
      expect(dynamicDark,
          matches(RegExp('name="$name">@android:color/system_[a-z0-9_]+<')));
    }
    for (final name in [
      'widget_accent',
      'widget_on_accent',
      'widget_on_image_accent',
    ]) {
      expect(dynamicLight,
          matches(RegExp('name="$name">@android:color/system_[a-z0-9_]+<')));
    }
    // Niente bordo: i widget di sistema non ne hanno.
    expect(_read('$_res/drawable/widget_rounded_bg.xml'),
        isNot(contains('<stroke')));
    for (final layout in [
      'widget_prossimamente',
      'widget_upcoming_card_1',
      'widget_upcoming_card_2',
      'widget_maratona_plain',
      'widget_maratona',
      'widget_prossimamente_preview',
      'widget_maratona_preview',
    ]) {
      final xml = _read('$_res/layout/$layout.xml');
      expect(
          RegExp(r'android:(textColor|background)="#').hasMatch(xml), isFalse,
          reason: '$layout non deve avere colori scritti a mano');
      // RemoteViews non accetta View semplici: il widget non si caricherebbe.
      expect(RegExp(r'<View[\s>]').hasMatch(xml), isFalse,
          reason: '$layout usa una View non supportata');
    }
    expect(_read('$_res/layout/widget_prossimamente.xml'),
        contains('@drawable/widget_rounded_bg'));
    expect(_read('$_res/drawable/widget_rounded_bg.xml'),
        contains('@color/widget_surface'));
  });

  test('notifiche episodio: aggancio del plugin e Application registrati', () {
    final plugin = File('third_party/flutter_local_notifications/android/src/'
            'main/java/com/dexterous/flutterlocalnotifications/'
            'FlutterLocalNotificationsPlugin.java')
        .readAsStringSync();
    expect(plugin,
        contains('applyDecorator(context, notificationDetails, builder);'));
    expect(File('pubspec.yaml').readAsStringSync(),
        contains('path: third_party/flutter_local_notifications'));
    expect(File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
        contains('android:name=".ShowTrackerApplication"'));
    expect(File('android/app/src/main/res/raw/keep.xml').readAsStringSync(),
        contains('@drawable/debug_notification_poster'));
  });
}
