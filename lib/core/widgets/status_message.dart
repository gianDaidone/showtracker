import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Stato a pagina vuota comune: nessun risultato, lista vuota o errore.
class StatusMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final bool error;
  final VoidCallback? onRetry;

  /// Azione principale al posto di «Riprova», ad esempio «Cerca un gioco».
  final Widget? action;

  const StatusMessage({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.error = false,
    this.onRetry,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                  color: AppColors.surface, shape: BoxShape.circle),
              child: Icon(icon,
                  size: 30,
                  color: error ? AppColors.failure : AppColors.textSecondary),
            ),
            const SizedBox(height: 14),
            Text(title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(message!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 14,
                      height: 1.35)),
            ],
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 20),
                label: const Text('Riprova'),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 20),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}
