import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:showtracker/core/services/notification_service.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  const plugin = MethodChannel('dexterous.com/flutter/local_notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory dir;
  late List<String> downloads;
  late List<Object?> icons;
  var status = 200;

  File poster() => File('${dir.path}/notification_posters/100.jpg');

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.UTC);
    dir = await Directory.systemTemp.createTemp('showtracker_poster');
    downloads = [];
    icons = [];
    status = 200;
    messenger.setMockMethodCallHandler(paths, (_) async => dir.path);
    messenger.setMockMethodCallHandler(plugin, (call) async {
      if (call.method == 'zonedSchedule') {
        icons.add(
            ((call.arguments as Map)['platformSpecifics'] as Map)['largeIcon']);
      }
      return null;
    });
  });

  tearDown(() async {
    await NotificationService.cancelAll();
    messenger.setMockMethodCallHandler(paths, null);
    messenger.setMockMethodCallHandler(plugin, null);
    debugDefaultTargetPlatformOverride = null;
    await dir.delete(recursive: true);
  });

  Future<void> schedule(String name) => http.runWithClient(
        () => NotificationService.schedule(
          tmdbId: 100,
          showTitle: 'Serie',
          seasonNumber: 1,
          episodeNumber: 9,
          episodeName: '',
          airDate: DateTime.now().add(const Duration(days: 7)),
          posterUrl: 'https://image.tmdb.org/t/p/w342/$name.jpg',
        ),
        () => MockClient((request) async {
          downloads.add(request.url.pathSegments.last);
          return http.Response(request.url.pathSegments.last, status);
        }),
      );

  test('locandina riusata finché l’indirizzo non cambia', () async {
    await schedule('a');
    await schedule('a');
    expect(downloads, ['a.jpg']);
    expect(icons.first, isNotNull);
    expect(icons.last, icons.first);

    await schedule('b');
    expect(downloads, ['a.jpg', 'b.jpg']);
    expect(await poster().readAsString(), 'b.jpg');
  });

  test('file sparito o download fallito: si riprova', () async {
    await schedule('a');
    await poster().delete();
    await schedule('a');
    expect(downloads, ['a.jpg', 'a.jpg']);

    // La locandina vecchia non deve passare per quella nuova.
    status = 500;
    await schedule('b');
    expect(icons.last, isNull);
    status = 200;
    await schedule('b');
    expect(downloads, ['a.jpg', 'a.jpg', 'b.jpg', 'b.jpg']);
    expect(await poster().readAsString(), 'b.jpg');
  });
}
