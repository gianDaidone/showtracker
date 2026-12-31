import 'dart:io';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import '../network/api_request.dart';
import 'app_toast.dart';

class ScheduledNotifInfo {
  final int id;
  final String showTitle;
  final String body;
  final DateTime scheduledAt;

  const ScheduledNotifInfo({
    required this.id,
    required this.showTitle,
    required this.body,
    required this.scheduledAt,
  });
}

class NotificationService {
  static final _plugin = FlutterLocalNotificationsPlugin();

  // In-memory registry of scheduled notifications (survives only current session).
  static final Map<int, ScheduledNotifInfo> _registry = {};

  static const _channelId = 'episode_releases';
  static const _channelName = 'Uscite episodi';
  static const _channelDescription =
      'Avvisi il giorno in cui esce il prossimo episodio delle serie seguite.';

  /// AppColors.accent: tinge icona, nome app e azioni della notifica.
  static const _accent = Color(0xFFE68A00);

  /// Dettagli Android comuni. [bigText] attiva lo stile espanso con
  /// gerarchia: codice in grassetto, titolo episodio, disponibilità.
  static NotificationDetails _details({
    String? bigText,
    String? expandedTitle,
    String? subText,
    DateTime? when,
    AndroidBitmap<Object>? largeIcon,
  }) =>
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          icon: '@drawable/ic_notification',
          color: _accent,
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
          subText: subText,
          // Locandina a destra, come nella card della serie.
          largeIcon: largeIcon,
          when: when?.millisecondsSinceEpoch,
          showWhen: when != null,
          styleInformation: bigText == null
              ? null
              : BigTextStyleInformation(
                  bigText,
                  htmlFormatBigText: true,
                  contentTitle: expandedTitle == null
                      ? null
                      : '<b>${_escape(expandedTitle)}</b>',
                  htmlFormatContentTitle: true,
                ),
        ),
      );

  static String _escape(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  /// Non solleva mai: `main` la attende prima di `runApp`, quindi un errore
  /// delle notifiche lascerebbe l'app su uno schermo vuoto.
  static Future<void> init() async {
    tzdata.initializeTimeZones();
    try {
      final tzInfo = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(tzInfo.identifier));
    } catch (e) {
      debugPrint('Fuso orario non disponibile, uso UTC: ${e.runtimeType}');
      tz.setLocalLocation(tz.UTC);
    }
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_notification'),
        ),
      );
    } catch (e) {
      debugPrint('Notifiche non disponibili: ${e.runtimeType}');
    }
  }

  /// Il prompt non deve trattenere il primo frame dell'app.
  static Future<void> requestPermission() async {
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  /// Pianifica una notifica per l'uscita di un episodio.
  ///
  /// Per serie normali (TMDB): alle 09:00 del giorno di uscita.
  /// Per anime (AniList): all'orario preciso se [useExactTime] è true.
  static Future<void> schedule({
    required int tmdbId,
    required String showTitle,
    required int seasonNumber,
    required int episodeNumber,
    required String episodeName,
    required DateTime airDate,
    bool useExactTime = false,
    String? seasonName,
    String? posterUrl,
  }) async {
    try {
      final scheduledAt = useExactTime
          ? airDate
          : DateTime(airDate.year, airDate.month, airDate.day, 9, 0);
      if (!scheduledAt.isAfter(DateTime.now())) return;

      final body = episodeBody(
        seasonNumber: seasonNumber,
        episodeNumber: episodeNumber,
        episodeName: episodeName,
        seasonName: seasonName,
      );
      final poster = await _posterFile(posterUrl, tmdbId);

      await _plugin.zonedSchedule(
        id: tmdbId,
        title: showTitle,
        body: body,
        scheduledDate: tz.TZDateTime.from(scheduledAt, tz.local),
        notificationDetails: _details(
          bigText: expandedBody(
            seasonNumber: seasonNumber,
            episodeNumber: episodeNumber,
            episodeName: episodeName,
            seasonName: seasonName,
            exactTime: useExactTime,
          ),
          expandedTitle: showTitle,
          subText: 'Nuovo episodio',
          when: scheduledAt,
          largeIcon: poster == null ? null : FilePathAndroidBitmap(poster),
        ),
        androidScheduleMode: AndroidScheduleMode.inexact,
      );

      _registry[tmdbId] = ScheduledNotifInfo(
        id: tmdbId,
        showTitle: showTitle,
        body: body,
        scheduledAt: scheduledAt,
      );
    } catch (_) {
      AppToast.show('Impossibile pianificare la notifica per $showTitle');
    }
  }

  static final _placeholderEpisodeName =
      RegExp(r'^Episod(?:io|e)\s+\d+$', caseSensitive: false);
  static final _plainSeasonName =
      RegExp(r'^(?:Stagione|Season)\s+\d+$', caseSensitive: false);

  static String _two(int n) => n.toString().padLeft(2, '0');

  /// Riga principale, es. "S01E01 · «Episodio pilota»". Le stagioni con un
  /// nome proprio (parti degli anime, archi) lo mantengono: "Parte 2 · E05".
  /// Il titolo è omesso quando è solo il segnaposto TMDB "Episodio N".
  static String episodeBody({
    required int seasonNumber,
    required int episodeNumber,
    required String episodeName,
    String? seasonName,
  }) {
    final custom = seasonName?.trim() ?? '';
    final code = custom.isEmpty || _plainSeasonName.hasMatch(custom)
        ? 'S${_two(seasonNumber)}E${_two(episodeNumber)}'
        : '$custom · E${_two(episodeNumber)}';
    final name = episodeName.trim();
    final hasTitle = name.isNotEmpty && !_placeholderEpisodeName.hasMatch(name);
    return hasTitle ? '$code · «$name»' : code;
  }

  /// Testo espanso (HTML semplice supportato da Android): [episodeBody] in
  /// grassetto e, sotto, la disponibilità.
  static String expandedBody({
    required int seasonNumber,
    required int episodeNumber,
    required String episodeName,
    String? seasonName,
    bool exactTime = false,
  }) =>
      '<b>${_escape(episodeBody(
        seasonNumber: seasonNumber,
        episodeNumber: episodeNumber,
        episodeName: episodeName,
        seasonName: seasonName,
      ))}</b><br>${exactTime ? 'In onda ora' : 'Disponibile oggi'}';

  /// Scarica la locandina in un file stabile per serie, letto da Android
  /// quando la notifica scatta. Accanto resta l'indirizzo di origine: finché non
  /// cambia il file si riusa. Senza rete o file system resta null e la notifica
  /// esce senza immagine.
  static Future<String?> _posterFile(String? url, int tmdbId) async {
    if (url == null || url.isEmpty) return null;
    final client = http.Client();
    try {
      final dir = await getApplicationSupportDirectory();
      final file = File('${dir.path}/notification_posters/$tmdbId.jpg');
      final source = File('${file.path}.url');
      if (await file.exists() &&
          await source.exists() &&
          await source.readAsString() == url) {
        return file.path;
      }
      final response = await apiRequest(client, 'GET', Uri.parse(url),
          timeout: const Duration(seconds: 10), maxBytes: 2 * 1024 * 1024);
      if (response.statusCode != 200) return null;
      await file.parent.create(recursive: true);
      await file.writeAsBytes(response.bodyBytes, flush: true);
      // Per ultimo: una scrittura interrotta non deve sembrare completa.
      await source.writeAsString(url, flush: true);
      return file.path;
    } catch (e) {
      debugPrint('Locandina notifica non disponibile: ${e.runtimeType}');
      return null;
    } finally {
      client.close();
    }
  }

  /// Con [automatic] l'utente non ha chiesto nulla: un errore va solo nel log.
  static Future<void> cancel(int tmdbId, {bool automatic = false}) async {
    _registry.remove(tmdbId);
    try {
      await _plugin.cancel(id: tmdbId);
    } catch (e) {
      debugPrint('Cancellazione notifica fallita: ${e.runtimeType}');
      if (!automatic) {
        AppToast.show('Impossibile cancellare la notifica pianificata');
      }
    }
  }

  /// Notifica di prova con lo stesso aspetto di quelle reali e una
  /// locandina inclusa nell'app (`debug_notification_poster`).
  static NotificationDetails _testDetails() => _details(
        bigText: expandedBody(
          seasonNumber: 1,
          episodeNumber: 1,
          episodeName: testEpisodeName,
        ),
        expandedTitle: testShowTitle,
        subText: 'Nuovo episodio',
        when: DateTime.now(),
        largeIcon:
            const DrawableResourceAndroidBitmap('debug_notification_poster'),
      );

  static const testShowTitle = 'Serie di prova';
  static const testEpisodeName = 'Episodio pilota';
  static String get _testBody => episodeBody(
      seasonNumber: 1, episodeNumber: 1, episodeName: testEpisodeName);

  static Future<void> showImmediate() async {
    await _plugin.show(
      id: 0,
      title: testShowTitle,
      body: _testBody,
      notificationDetails: _testDetails(),
    );
  }

  static Future<void> scheduleInSeconds({required int seconds}) async {
    await _plugin.zonedSchedule(
      id: 99999,
      title: testShowTitle,
      body: _testBody,
      scheduledDate:
          tz.TZDateTime.now(tz.local).add(Duration(seconds: seconds)),
      notificationDetails: _testDetails(),
      androidScheduleMode: AndroidScheduleMode.inexact,
    );
  }

  static Future<void> cancelAll() async {
    _registry.clear();
    await _plugin.cancelAll();
  }

  /// Returns pending notifications combining Android's scheduler (persists
  /// across restarts) with the in-session registry (adds scheduled time).
  static Future<List<ScheduledNotifInfo>> getPendingNotifications() async {
    final pending = await _plugin.pendingNotificationRequests();
    final pendingIds = pending.map((p) => p.id).toSet();

    // Remove stale registry entries that Android already fired/cancelled.
    _registry.removeWhere((id, _) => !pendingIds.contains(id));

    return pending.map((p) {
      final reg = _registry[p.id];
      return ScheduledNotifInfo(
        id: p.id,
        showTitle: reg?.showTitle ?? p.title ?? '—',
        body: reg?.body ?? p.body ?? '—',
        scheduledAt: reg?.scheduledAt ?? DateTime(0),
      );
    }).toList()
      ..sort((a, b) => a.scheduledAt.compareTo(b.scheduledAt));
  }
}
