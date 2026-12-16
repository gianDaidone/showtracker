import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/constants.dart';
import '../../../../core/theme/app_theme.dart';

/// Fonti dei dati di Cerca: logo TMDB e marchi testuali di RAWG e AniList.
class SearchDataSources extends StatelessWidget {
  const SearchDataSources({super.key});

  static const _anilist = Color(0xFF02A9FF);

  @override
  Widget build(BuildContext context) {
    const mark = TextStyle(
        fontSize: 11, height: 1, fontWeight: FontWeight.w900, letterSpacing: 0);
    final label = [
      'TMDB',
      if (kEnableGames) 'RAWG',
      'AniList',
    ].join(', ');
    return Semantics(
      label: 'Dati da $label',
      container: true,
      // Marchi di attribuzione: crescono con il testo fino al 130%, oltre
      // toglierebbero spazio al titolo della pagina.
      child: ExcludeSemantics(
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              SvgPicture.asset('assets/images/tmdb_logo.svg', width: 82),
              const SizedBox(height: 6),
              Row(mainAxisSize: MainAxisSize.min, children: [
                if (kEnableGames) ...[
                  Text('RAWG',
                      style: mark.copyWith(
                          color: AppColors.textPrimary, letterSpacing: -.3)),
                  Container(
                      width: 3,
                      height: 3,
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: const BoxDecoration(
                          color: AppColors.textSecondary,
                          shape: BoxShape.circle)),
                ],
                Text('AniList',
                    style: mark.copyWith(
                        color: _anilist, fontWeight: FontWeight.w800)),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

/// Stato a pagina vuota di Cerca: nessun risultato, lista vuota o errore.
class SearchStatusMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final bool error;
  final VoidCallback? onRetry;

  const SearchStatusMessage({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.error = false,
    this.onRetry,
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
          ],
        ),
      ),
    );
  }
}

/// Riga di scoperta con errore o vuota: più compatta, senza cerchio.
class SearchRowMessage extends StatelessWidget {
  final String message;
  final bool error;
  final VoidCallback? onRetry;

  const SearchRowMessage(
      {super.key, required this.message, this.error = false, this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadii.image),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(error ? Icons.wifi_off_rounded : Icons.explore_outlined,
                    color: error ? AppColors.failure : AppColors.textSecondary),
                const SizedBox(height: 6),
                Text(message,
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppColors.textSecondary, fontSize: 14)),
                if (onRetry != null)
                  TextButton(onPressed: onRetry, child: const Text('Riprova')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
