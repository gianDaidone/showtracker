import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

enum RefreshState { idle, refreshing, success, error }

class AnimatedRefreshButton extends StatelessWidget {
  final RefreshState state;
  final VoidCallback? onPressed;
  final Color idleBackgroundColor;

  /// Il default è pensato per le `actions` di un'AppBar: il cerchio (36 px)
  /// ha il centro a 28 px dal bordo destro, come la freccia indietro nello
  /// slot `leading` (56 px) dal bordo sinistro. Verticalmente l'AppBar
  /// Material 3 centra già le actions. Passa [EdgeInsets.zero] quando il
  /// pulsante è posizionato a mano.
  final EdgeInsetsGeometry margin;

  const AnimatedRefreshButton({
    super.key,
    required this.state,
    this.onPressed,
    this.idleBackgroundColor = AppColors.scrim,
    this.margin = const EdgeInsets.only(left: 8, right: 10),
  });

  @override
  Widget build(BuildContext context) {
    final bool isExpanded = state != RefreshState.idle;

    Widget iconWidget;
    Color borderColor;

    switch (state) {
      case RefreshState.idle:
        iconWidget = const Icon(
          Icons.refresh_rounded,
          color: AppColors.textPrimary,
          size: 20,
          key: ValueKey('idle'),
        );
        borderColor = Colors.transparent;
        break;
      case RefreshState.refreshing:
        iconWidget = const SizedBox(
          key: ValueKey('refreshing'),
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppColors.accent,
          ),
        );
        borderColor = AppColors.accent;
        break;
      case RefreshState.success:
        iconWidget = const Icon(
          Icons.check_circle_outline,
          color: AppColors.accent,
          size: 20,
          key: ValueKey('success'),
        );
        borderColor = AppColors.accent;
        break;
      case RefreshState.error:
        iconWidget = const Icon(
          Icons.error_outline,
          color: AppColors.failure,
          size: 20,
          key: ValueKey('error'),
        );
        borderColor = AppColors.failure;
        break;
    }

    String label = '';
    switch (state) {
      case RefreshState.idle:
        label = '';
        break;
      case RefreshState.refreshing:
        label = 'Aggiornamento';
        break;
      case RefreshState.success:
        label = 'Completato';
        break;
      case RefreshState.error:
        label = 'Errore';
        break;
    }

    final onTap = state == RefreshState.idle ? onPressed : null;
    final button = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      margin: margin,
      padding: isExpanded
          ? const EdgeInsets.symmetric(horizontal: 12, vertical: 6)
          : const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: isExpanded ? AppColors.surface : idleBackgroundColor,
        borderRadius: BorderRadius.circular(28),
        border: isExpanded
            ? Border(left: BorderSide(color: borderColor, width: 3))
            : null,
        boxShadow: isExpanded
            ? [
                BoxShadow(
                  color: AppColors.shadow.withAlpha(50),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                )
              ]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Icona animata fissa a sinistra
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: SizedBox(
              key: ValueKey(state),
              width: 20,
              height: 20,
              child: Center(child: iconWidget),
            ),
          ),
          // Testo animato in larghezza
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            alignment: Alignment.centerLeft,
            child: isExpanded
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(width: 8),
                      Stack(
                        alignment: Alignment.centerLeft,
                        children: [
                          // Usiamo il testo più lungo nascosto per mantenere fissa la larghezza
                          const Opacity(
                            opacity: 0.0,
                            child: Text(
                              'Aggiornamento',
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.2,
                              ),
                            ),
                          ),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            layoutBuilder: (currentChild, previousChildren) {
                              return Stack(
                                alignment: Alignment.centerLeft,
                                children: [
                                  ...previousChildren,
                                  if (currentChild != null) currentChild,
                                ],
                              );
                            },
                            child: Text(
                              label,
                              key: ValueKey(label),
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 13,
                                height: 1.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );

    // Il cerchio misura 36 dp: tocco e TalkBack usano almeno 48, margini inclusi.
    return Semantics(
      button: true,
      enabled: onTap != null,
      liveRegion: isExpanded,
      label: isExpanded ? label : 'Aggiorna',
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Align(widthFactor: 1, heightFactor: 1, child: button),
        ),
      ),
    );
  }
}

/// Pulsante «aggiorna» dei dettagli film e giochi: attende [onRefresh] e ne
/// mostra l'esito. Se fallisce, i dati già visibili restano alla schermata.
class DetailRefreshButton extends StatefulWidget {
  final Future<void> Function() onRefresh;
  const DetailRefreshButton({super.key, required this.onRefresh});

  @override
  State<DetailRefreshButton> createState() => _DetailRefreshButtonState();
}

class _DetailRefreshButtonState extends State<DetailRefreshButton> {
  RefreshState _state = RefreshState.idle;

  Future<void> _refresh() async {
    if (_state != RefreshState.idle) return;
    setState(() => _state = RefreshState.refreshing);

    var ok = true;
    try {
      // La durata minima evita un lampo quando la risposta è immediata.
      await Future.wait([
        widget.onRefresh(),
        Future<void>.delayed(const Duration(milliseconds: 1500)),
      ]);
    } catch (_) {
      ok = false;
    }

    if (!mounted) return;
    setState(() => _state = ok ? RefreshState.success : RefreshState.error);
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    if (mounted) setState(() => _state = RefreshState.idle);
  }

  @override
  Widget build(BuildContext context) =>
      AnimatedRefreshButton(state: _state, onPressed: _refresh);
}
