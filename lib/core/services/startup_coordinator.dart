import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_state.dart';
import '../riverpod_utils.dart';
import '../../features/series/providers/series_providers.dart';
import '../../features/sync/providers/metadata_recovery_provider.dart';
import '../../widgets_manager.dart';
import 'foreground_revision.dart';
import 'notification_service.dart';

/// Un solo proprietario del lavoro differibile. Il container appartiene all'app,
/// non al bootstrap: deve restare vivo per i listener dei widget Android.
class StartupCoordinator {
  StartupCoordinator(
    this.container, {
    Future<void> Function()? setupWidgets,
    Future<void> Function()? requestPermission,
    Future<void> Function()? refreshWidgets,
    Future<void> Function()? refreshMetadata,
    DateTime Function()? now,
  })  : _setupWidgets = setupWidgets ?? ShowTrackerWidgetsManager.setup,
        _requestPermission =
            requestPermission ?? NotificationService.requestPermission,
        _refreshWidgets = refreshWidgets ??
            (() =>
                ShowTrackerWidgetsManager.updateWidgets(container: container)),
        _refreshMetadata = refreshMetadata ??
            (() => container
                .read(trackedShowsProvider.notifier)
                .rescheduleAllNotifications()),
        _now = now ?? DateTime.now;

  /// Intervallo minimo tra due manutenzioni di rete nello stesso processo.
  static const maintenanceInterval = Duration(hours: 6);

  final ProviderContainer container;
  final Future<void> Function() _setupWidgets;
  final Future<void> Function() _requestPermission;
  final Future<void> Function() _refreshWidgets;
  final Future<void> Function() _refreshMetadata;
  final DateTime Function() _now;
  AppLifecycleListener? _lifecycle;
  Future<void>? _started;
  Future<void>? _maintenance;
  DateTime? _lastMaintenance;

  Future<void> start() => _started ??= _start();

  /// In produzione il coordinatore vive quanto il processo; serve ai test.
  void dispose() => _lifecycle?.dispose();

  Future<void> _start() async {
    // onShow e non onResume: un dialogo di sistema non è un ritorno nell'app.
    _lifecycle = AppLifecycleListener(onShow: _onForeground);
    // Installa i listener delle credenziali senza aspettare permessi notifiche.
    container.read(metadataRecoveryProvider);
    await Future.wait([_startWidgets(), _startMaintenance()]);
  }

  Future<void> _startWidgets() async {
    try {
      await _setupWidgets();
      await container.readFuture(authControllerProvider.future);
      container.listen(visibleWatchingShowsProvider, (_, next) {
        if (!next.isLoading && next.hasValue) _queueWidgets();
      }, fireImmediately: true);
      container.listen(upcomingEpisodesProvider, (_, next) {
        if (!next.isLoading && next.hasValue) _queueWidgets();
      }, fireImmediately: true);
      // Le prime emissioni avviano il refresh. Niente terzo passaggio esplicito.
    } catch (error) {
      debugPrint('Bootstrap widget non disponibile: ${error.runtimeType}');
    }
  }

  void _queueWidgets() {
    unawaited(_refreshWidgets().catchError((Object error) {
      debugPrint('Aggiornamento widget fallito: ${error.runtimeType}');
    }));
  }

  Future<void> _startMaintenance() async {
    try {
      await _requestPermission();
    } catch (error) {
      debugPrint('Richiesta permesso notifiche fallita: ${error.runtimeType}');
    }
    // Anche un primo login dopo onboarding deve avviare la manutenzione, ma
    // nessuna richiesta di metadata deve anticipare il ripristino credenziali.
    container.listen(authControllerProvider, (_, next) {
      if (_lastMaintenance == null && _isAuthenticated(next.value)) {
        _runMaintenance();
      }
    }, fireImmediately: true);
  }

  bool _isAuthenticated(AuthState? auth) =>
      auth != null && auth is! Unauthenticated;

  void _onForeground() {
    container.read(foregroundRevisionProvider.notifier).bump();
    // La prima manutenzione appartiene all'avvio, dopo permesso e credenziali.
    final last = _lastMaintenance;
    if (last == null || _now().difference(last) < maintenanceInterval) return;
    if (!_isAuthenticated(container.read(authControllerProvider).value)) return;
    _runMaintenance();
  }

  void _runMaintenance() {
    _lastMaintenance = _now();
    _maintenance = _scanAfter(_maintenance);
  }

  /// Android può sospendere l'app a metà scansione: quella nuova attende la
  /// vecchia, che altrimenti la assorbirebbe con dati di ore prima.
  Future<void> _scanAfter(Future<void>? previous) async {
    try {
      if (previous != null) await previous;
      await _refreshMetadata();
    } catch (error) {
      debugPrint('Manutenzione metadati fallita: ${error.runtimeType}');
    }
  }
}
