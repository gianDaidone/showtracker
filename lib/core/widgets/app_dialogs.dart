import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Conferma con titolo, descrizione, annullamento e azione primaria.
/// Restituisce `true` solo quando l'utente conferma.
Future<bool> showAppConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String cancelLabel = 'Annulla',
  bool destructive = false,
  IconData? icon,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      icon: icon == null
          ? null
          : Icon(icon,
              color: destructive ? AppColors.failure : AppColors.accent,
              size: 28),
      title: Text(title),
      content: Text(message),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        DialogSecondaryAction(
            label: cancelLabel,
            onPressed: () => Navigator.pop(dialogContext, false)),
        destructive
            ? DialogDestructiveAction(
                label: confirmLabel,
                onPressed: () => Navigator.pop(dialogContext, true))
            : DialogPrimaryAction(
                label: confirmLabel,
                onPressed: () => Navigator.pop(dialogContext, true)),
      ],
    ),
  );
  return confirmed == true;
}

/// Azione secondaria dei dialoghi: testo grigio.
class DialogSecondaryAction extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  const DialogSecondaryAction(
      {super.key, required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
            foregroundColor: AppColors.textSecondary,
            disabledForegroundColor: AppColors.textSecondary.withAlpha(100)),
        child: Text(label),
      );
}

/// Azione primaria dei dialoghi: capsula arancione con testo scuro.
class DialogPrimaryAction extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final Widget? child;
  const DialogPrimaryAction(
      {super.key, required this.label, required this.onPressed, this.child});

  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
            minimumSize: const Size(48, 44),
            padding: const EdgeInsets.symmetric(horizontal: 18)),
        child: child ?? Text(label),
      );
}

/// Azione distruttiva: rossa, senza riempimento per non sembrare primaria.
class DialogDestructiveAction extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  const DialogDestructiveAction(
      {super.key, required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
            foregroundColor: AppColors.failure,
            backgroundColor: AppColors.failure.withAlpha(28)),
        child: Text(label),
      );
}

/// Maniglia dei fogli inferiori: stessa misura e colore in tutta l'app.
class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});

  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: AppColors.divider,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      );
}

/// Decorazione del contenitore dei fogli con fondo trasparente.
const sheetDecoration = BoxDecoration(
  color: AppColors.surface,
  borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.sheet)),
);
