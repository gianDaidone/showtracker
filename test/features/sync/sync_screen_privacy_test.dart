import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:showtracker/core/auth/auth_state.dart';
import 'package:showtracker/core/router/app_router.dart';
import 'package:showtracker/core/database/app_database.dart';
import 'package:showtracker/features/sync/domain/models/sync_payload.dart';
import 'package:showtracker/features/sync/services/sync_service.dart';
import '../../support/app_test_harness.dart';

class _FlakyExport implements SyncService {
  int exports = 0;
  final retry = Completer<SyncPayload>();

  @override
  Future<SyncPayload> exportData() async {
    if (++exports == 1) throw StateError('guasto');
    return retry.future;
  }

  @override
  Future<int> pendingAnimeCount() async => 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('«Genera QR» mostra il caricamento durante un nuovo tentativo',
      (tester) async {
    final service = _FlakyExport();
    final app = (await tester.runAsync(() => AppTestHarness.create(
        overrides: [syncServiceProvider.overrideWithValue(service)])))!;
    addTearDown(() => app.dispose(tester));
    await app.pump(tester);
    app.container.read(appRouterProvider).go('/sync');
    await app.flush(tester);
    await tester.tap(find.text('Genera QR'));
    await tester.pump();

    // Niente pulsante: un secondo tocco avvierebbe un'altra esportazione.
    expect(find.text('Genera QR'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(service.exports, 2);

    service.retry.completeError(StateError('guasto'));
    await app.flush(tester);
    expect(find.text('Genera QR'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('mostrare il QR di export non avvia la fotocamera',
      (tester) async {
    const channel =
        MethodChannel('dev.steenbakker.mobile_scanner/scanner/method');
    final calls = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    final app = (await tester.runAsync(() => AppTestHarness.create()))!;
    addTearDown(() => app.dispose(tester));
    await app.pump(tester);
    app.container.read(appRouterProvider).go('/sync');
    await app.flush(tester);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(calls.where((name) => name == 'start'), isEmpty);
    expect(find.textContaining('ancora da recuperare'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('il QR si genera e avvisa se mancano progressi anime',
      (tester) async {
    // Senza chiave il recupero automatico non parte: scriverebbe nel DB dentro
    // il tempo simulato del test.
    final app = (await tester.runAsync(() =>
        AppTestHarness.create(auth: const AuthenticatedWithManualKey(''))))!;
    addTearDown(() => app.dispose(tester));
    await tester.runAsync(() async {
      final id = await app.db.showsDao.insertShow(TrackedShowsCompanion.insert(
          tmdbId: 10,
          title: 'Anime',
          status: MediaStatus.paused,
          addedAt: DateTime(2020)));
      final session = await app.db.into(app.db.syncSessions).insert(
          SyncSessionsCompanion.insert(
              fingerprint: 'x', createdAt: DateTime(2020)));
      await app.db.into(app.db.syncItems).insert(SyncItemsCompanion.insert(
          sessionId: session,
          domain: 'shows',
          externalId: 10,
          localId: id,
          status: const Value('failed'),
          progressData:
              const Value('{"c":"cour","st":"paused","u":1,"e":{"1":"1"}}')));
    });
    await app.pump(tester);
    app.container.read(appRouterProvider).go('/sync');
    await app.flush(tester);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.textContaining('1 anime ha progressi ancora da recuperare'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
