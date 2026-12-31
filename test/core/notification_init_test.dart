import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showtracker/core/services/notification_service.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const timezone = MethodChannel('flutter_timezone');
  const plugin = MethodChannel('dexterous.com/flutter/local_notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<String> calls;

  void mock({bool timezoneFails = false, bool pluginFails = false}) {
    messenger.setMockMethodCallHandler(timezone, (_) async {
      if (timezoneFails) throw PlatformException(code: 'timezone');
      return 'Europe/Rome';
    });
    messenger.setMockMethodCallHandler(plugin, (call) async {
      calls.add(call.method);
      if (pluginFails) throw PlatformException(code: 'invalid_icon');
      return true;
    });
  }

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    calls = [];
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(timezone, null);
    messenger.setMockMethodCallHandler(plugin, null);
    debugDefaultTargetPlatformOverride = null;
  });

  // main attende init prima di runApp: un errore qui lascerebbe lo schermo vuoto.
  test('fuso orario illeggibile: usa UTC e inizializza comunque il plugin',
      () async {
    mock();
    await NotificationService.init();
    expect(tz.local.name, 'Europe/Rome');
    calls.clear();

    mock(timezoneFails: true);
    await NotificationService.init();
    expect(tz.local.name, 'UTC');
    expect(calls, ['initialize']);
  });

  test('errore del plugin non blocca l’avvio', () async {
    mock(pluginFails: true);
    await NotificationService.init();
    expect(calls, ['initialize']);
  });
}
