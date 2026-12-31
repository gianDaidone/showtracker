import '../../../core/widgets/library_tabs.dart';
import 'sync_status_action.dart';
import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/services/app_toast.dart';
import '../services/sync_service.dart';
import '../providers/sync_controller.dart';
import '../services/local_sync_server.dart';
import '../utils/sync_compressor.dart';
import '../domain/models/sync_payload.dart';

class SyncScreen extends ConsumerStatefulWidget {
  const SyncScreen({super.key});

  @override
  ConsumerState<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends ConsumerState<SyncScreen>
    with TickerProviderStateMixin {
  late final LocalSyncServer _localServer;

  bool _isLoading = true;
  String? _qrData;
  bool _isLocalServerActive = false;
  int _pendingAnime = 0;

  // Scanning state
  bool _isProcessingScan = false;

  late final MobileScannerController _scannerController;
  late final AnimationController _scanAnimController;
  late final TabController _tabs;
  late final AppLifecycleListener _lifecycle;
  Future<void> _cameraOperation = Future.value();
  bool _foreground = true;

  void _updateCamera() {
    _cameraOperation = _cameraOperation.then((_) async {
      if (!mounted) return;
      try {
        if (_tabs.index == 1 && _foreground && !_isProcessingScan) {
          await _scannerController.start();
        } else {
          await _scannerController.stop();
        }
      } catch (_) {/* Il widget scanner mostra il rifiuto/errore. */}
    });
  }

  @override
  void initState() {
    super.initState();
    _localServer = LocalSyncServer(onExpired: () {
      if (!mounted) return;
      setState(() {
        _qrData = null;
        _isLocalServerActive = false;
      });
      AppToast.show('QR scaduto. Genera un nuovo codice per continuare.');
    });
    _scannerController = MobileScannerController(
      autoStart: false,
      formats: const [BarcodeFormat.qrCode],
      detectionSpeed: DetectionSpeed.noDuplicates,
      facing: CameraFacing.back,
    );
    _tabs = TabController(length: 2, vsync: this)..addListener(_updateCamera);
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _foreground = true;
        _updateCamera();
      },
      onInactive: () {
        _foreground = false;
        _updateCamera();
      },
    );
    _scanAnimController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _prepareExportData();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _tabs.removeListener(_updateCamera);
    _tabs.dispose();
    _scanAnimController.dispose();
    _scannerController.dispose();
    _localServer.stop();
    super.dispose();
  }

  void _retryExport() {
    setState(() => _isLoading = true);
    _prepareExportData();
  }

  Future<void> _prepareExportData() async {
    if (!mounted) return;
    try {
      final subscription = ref.listenManual(syncServiceProvider, (_, __) {});
      final SyncPayload payload;
      final int pendingAnime;
      try {
        payload = await subscription.read().exportData();
        pendingAnime = await subscription.read().pendingAnimeCount();
      } finally {
        subscription.close();
      }
      if (!mounted) return;
      _pendingAnime = pendingAnime;
      final base64String = SyncCompressor.compressPayload(payload.toJson());

      if (base64String.length > 2000) {
        final uri = await _localServer.start(base64String);
        if (!mounted) {
          await _localServer.stop();
          return;
        }
        if (uri != null) {
          setState(() {
            _qrData = uri;
            _isLocalServerActive = true;
            _isLoading = false;
          });
          return;
        }
        throw const FormatException(
            'Per questa libreria serve una rete Wi-Fi privata disponibile. Controlla la connessione e riprova.');
      }

      setState(() {
        _qrData = base64String;
        _isLocalServerActive = false;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        AppToast.show(
            e is FormatException
                ? e.message.toString()
                : 'Esportazione non riuscita. Riprova.',
            type: ToastType.error);
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _processScannedData(String data) async {
    if (!mounted || _isProcessingScan) return;
    setState(() => _isProcessingScan = true);
    final controller = ref.read(syncControllerProvider.notifier);
    // Il coordinatore acquisisce il lock prima del pop e possiede tutti gli await.
    unawaited(controller.receive(data));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          actions: const [SyncStatusAction()],
          backgroundColor: AppColors.background,
          title: const Text('Trasferimento',
              style: TextStyle(fontWeight: FontWeight.w600)),
          centerTitle: false,
          bottom: PreferredSize(
              preferredSize: Size.fromHeight(
                  MediaQuery.textScalerOf(context).scale(15).clamp(24, 60) +
                      40),
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: LibraryTabs(
                      controller: _tabs,
                      labels: const ['Mostra QR', 'Scansiona QR']))),
        ),
        body: TabBarView(
          controller: _tabs,
          children: [
            _buildExportTab(),
            _buildImportTab(),
          ],
        ),
      ),
    );
  }

  Widget _buildExportTab() {
    if (_isLoading) {
      return const Center(
          child: CircularProgressIndicator(color: AppColors.accent));
    }

    if (_qrData == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline_rounded,
                size: 64,
                color: AppColors.textSecondary.withValues(alpha: 0.5)),
            const SizedBox(height: 16),
            const Text(
              'Impossibile generare il codice.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
            TextButton(
                onPressed: _retryExport, child: const Text('Genera QR')),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 32.0),
      child: Column(
        children: [
          const Text(
            'Inquadra questo codice dal tuo\nsecondo dispositivo.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 22,
              fontWeight: FontWeight.w600,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Trasferisci stati, progressi e voti di serie, film e giochi. Le note personali non sono incluse. La LAN è cifrata: aggiorna entrambi i dispositivi e condividi il QR solo con il destinatario fidato.',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: AppColors.textSecondary, fontSize: 14, height: 1.5),
          ),
          if (_pendingAnime > 0) ...[
            const SizedBox(height: 12),
            Text(
              '${_pendingAnime == 1 ? '1 anime ha' : '$_pendingAnime anime hanno'} progressi ancora da recuperare: quelli mancanti non sono in questo QR.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: AppColors.accent, fontSize: 14, height: 1.5),
            ),
          ],
          const SizedBox(height: 48),

          // QR Code Card con Glow
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.textPrimary,
              borderRadius: BorderRadius.circular(32),
              boxShadow: [
                BoxShadow(
                  color: AppColors.accent.withValues(alpha: 0.2),
                  blurRadius: 40,
                  spreadRadius: -10,
                  offset: const Offset(0, 10),
                ),
                BoxShadow(
                  color: AppColors.shadow.withValues(alpha: 0.5),
                  blurRadius: 20,
                  spreadRadius: 0,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: QrImageView(
              data: _qrData!,
              version: QrVersions.auto,
              size: 220.0,
              backgroundColor: AppColors.textPrimary,
              eyeStyle: const QrEyeStyle(
                eyeShape: QrEyeShape.square,
                color: AppColors.background,
              ),
              dataModuleStyle: const QrDataModuleStyle(
                dataModuleShape: QrDataModuleShape.square,
                color: AppColors.background,
              ),
            ),
          ),

          const SizedBox(height: 48),

          if (_isLocalServerActive)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                    color: AppColors.accent.withValues(alpha: 0.3), width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.accent.withValues(alpha: 0.05),
                    blurRadius: 20,
                  ),
                ],
              ),
              child: const Row(
                children: [
                  Icon(Icons.wifi_rounded, color: AppColors.accent, size: 28),
                  SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Connessione Locale P2P',
                          style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.bold),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'I dati sono voluminosi. Assicurati che entrambi i dispositivi siano sulla stessa rete Wi-Fi.',
                          style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                              height: 1.4),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildImportTab() {
    return Stack(
      children: [
        MobileScanner(
          controller: _scannerController,
          errorBuilder: (_, error) => Center(
              child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text(
                  'Fotocamera non disponibile. Controlla il permesso nelle impostazioni Android.'),
              TextButton(
                  onPressed: _updateCamera, child: const Text('Riprova')),
            ]),
          )),
          onDetect: (capture) {
            final List<Barcode> barcodes = capture.barcodes;
            for (final barcode in barcodes) {
              if (barcode.rawValue != null) {
                _scannerController.stop();
                _processScannedData(barcode.rawValue!);
                break;
              }
            }
          },
        ),
        Positioned.fill(
          child: CustomPaint(
            painter: _ScannerOverlayPainter(),
          ),
        ),
        Center(
          child: SizedBox(
            width: 260,
            height: 260,
            child: AnimatedBuilder(
              animation: _scanAnimController,
              builder: (context, child) {
                return CustomPaint(
                  painter: _ScannerFramePainter(
                    progress: _scanAnimController.value,
                    color: AppColors.accent,
                  ),
                );
              },
            ),
          ),
        ),
        const Positioned(
          bottom: 80,
          left: 40,
          right: 40,
          child: Text(
            'Allinea il QR Code all\'interno della cornice.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w500,
              shadows: [Shadow(color: AppColors.scrim, blurRadius: 8)],
            ),
          ),
        ),
        if (_isProcessingScan)
          Positioned.fill(
            child: ClipRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: Container(
                  color: AppColors.background.withValues(alpha: 0.7),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.all(32),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: AppColors.divider),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.shadow.withValues(alpha: 0.3),
                            blurRadius: 30,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(
                              color: AppColors.accent, strokeWidth: 3),
                          SizedBox(height: 24),
                          Text(
                            'Sincronizzazione...',
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Puoi continuare a usare l’app',
                            style: TextStyle(
                                color: AppColors.textSecondary, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ScannerOverlayPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.background.withValues(alpha: 0.85)
      ..style = PaintingStyle.fill;

    final scanArea = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: 260,
      height: 260,
    );

    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addRRect(RRect.fromRectAndRadius(scanArea, const Radius.circular(24)));

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ScannerFramePainter extends CustomPainter {
  final double progress;
  final Color color;

  _ScannerFramePainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;

    const length = 40.0;
    const r = 24.0;

    // Top-Left
    canvas.drawPath(
      Path()
        ..moveTo(0, length)
        ..lineTo(0, r)
        ..quadraticBezierTo(0, 0, r, 0)
        ..lineTo(length, 0),
      paint,
    );

    // Top-Right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - length, 0)
        ..lineTo(size.width - r, 0)
        ..quadraticBezierTo(size.width, 0, size.width, r)
        ..lineTo(size.width, length),
      paint,
    );

    // Bottom-Left
    canvas.drawPath(
      Path()
        ..moveTo(0, size.height - length)
        ..lineTo(0, size.height - r)
        ..quadraticBezierTo(0, size.height, r, size.height)
        ..lineTo(length, size.height),
      paint,
    );

    // Bottom-Right
    canvas.drawPath(
      Path()
        ..moveTo(size.width - length, size.height)
        ..lineTo(size.width - r, size.height)
        ..quadraticBezierTo(
            size.width, size.height, size.width, size.height - r)
        ..lineTo(size.width, size.height - length),
      paint,
    );

    // Scanning Line
    final linePaint = Paint()
      ..color = color.withValues(alpha: 0.7)
      ..style = PaintingStyle.fill;

    final scanY = size.height * progress;
    canvas.drawRect(
      Rect.fromLTWH(10, scanY, size.width - 20, 2),
      linePaint,
    );

    canvas.drawRect(
      Rect.fromLTWH(10, scanY - 5, size.width - 20, 12),
      Paint()
        ..color = color.withValues(alpha: 0.2)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
  }

  @override
  bool shouldRepaint(covariant _ScannerFramePainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}
