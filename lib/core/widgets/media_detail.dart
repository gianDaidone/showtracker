import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_theme.dart';
import 'app_dialogs.dart';
import 'media_image.dart';

/// Componenti comuni ai dettagli di serie, film e giochi. Il modello visivo è
/// il dettaglio serie: fondale sfumato, titolo grande, metadati, azione
/// primaria, trama espandibile, pannello informazioni e rimozione in fondo.

/// Torna indietro o, se il dettaglio è stato aperto da link o widget, alla
/// sezione indicata.
void leaveDetail(BuildContext context, String fallbackRoute) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go(fallbackRoute);
  }
}

/// Altezza del fondale: proporzionata alla larghezza, entro limiti fissi.
double detailBackdropHeight(BuildContext context) =>
    (MediaQuery.sizeOf(context).width * .8).clamp(240, 390);

class DetailBackdropAppBar extends StatelessWidget {
  final String? imageUrl;
  final MediaImageSource source;
  final String fallbackRoute;
  final List<Widget> actions;

  const DetailBackdropAppBar({
    super.key,
    required this.imageUrl,
    required this.fallbackRoute,
    this.source = MediaImageSource.tmdbBackdrop,
    this.actions = const [],
  });

  static const _fade = DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          AppColors.ink,
          Colors.transparent,
          Colors.transparent,
          AppColors.background
        ],
        stops: [0, .24, .55, 1],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final url = imageUrl;
    return SliverAppBar(
      expandedHeight:
          url == null ? kToolbarHeight : detailBackdropHeight(context),
      pinned: true,
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      leading: DetailBackButton(fallbackRoute: fallbackRoute),
      actions: actions,
      flexibleSpace: FlexibleSpaceBar(
        background: url != null
            ? MediaImage(
                source: source,
                imageUrl: url,
                fit: BoxFit.cover,
                placeholder: (_, __) =>
                    const ColoredBox(color: AppColors.surface),
                errorWidget: (_, __, ___) =>
                    const ColoredBox(color: AppColors.surface),
                imageBuilder: (_, img) => DecoratedBox(
                  decoration: BoxDecoration(
                    image: DecorationImage(image: img, fit: BoxFit.cover),
                  ),
                  child: _fade,
                ),
              )
            : const ColoredBox(color: AppColors.background),
      ),
    );
  }
}

class DetailBackButton extends StatelessWidget {
  final String fallbackRoute;
  const DetailBackButton({super.key, required this.fallbackRoute});

  @override
  Widget build(BuildContext context) => Center(
        // Cerchio da 36 dp come il pulsante aggiorna, area di tocco da 48.
        child: IconButton(
          style: IconButton.styleFrom(
            backgroundColor: AppColors.scrim,
            foregroundColor: AppColors.textPrimary,
            fixedSize: const Size.square(36),
            minimumSize: const Size.square(36),
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
          iconSize: 20,
          tooltip: 'Indietro',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => leaveDetail(context, fallbackRoute),
        ),
      );
}

/// Titolo, voto, anno, etichette e generi. Il poster laterale compare solo
/// quando manca il fondale.
class DetailHeader extends StatelessWidget {
  final String title;
  final String? posterUrl;
  final MediaImageSource posterSource;
  final double? rating;
  final String? ratingSemantics;
  final List<String> metadata;
  final List<Widget> badges;
  final List<String> genres;

  const DetailHeader({
    super.key,
    required this.title,
    this.posterUrl,
    this.posterSource = MediaImageSource.tmdbPoster,
    this.rating,
    this.ratingSemantics,
    this.metadata = const [],
    this.badges = const [],
    this.genres = const [],
  });

  @override
  Widget build(BuildContext context) {
    final rating = this.rating;
    final hasRating = rating != null && rating > 0;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (posterUrl != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.image),
            child: SizedBox(
              width: 90,
              height: 135,
              child: MediaImage(
                source: posterSource,
                imageUrl: posterUrl!,
                fit: BoxFit.cover,
                placeholder: (_, __) =>
                    const ColoredBox(color: AppColors.divider),
              ),
            ),
          ),
          const SizedBox(width: 14),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 32,
                    letterSpacing: -1,
                    height: 1.05,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (hasRating || metadata.isNotEmpty || badges.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (hasRating)
                      Semantics(
                        label: ratingSemantics ??
                            'Voto ${rating.toStringAsFixed(1)}',
                        excludeSemantics: true,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star_rounded,
                                color: AppColors.accent, size: 17),
                            const SizedBox(width: 3),
                            Text(
                              rating.toStringAsFixed(1),
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                    for (final (i, item) in metadata.indexed) ...[
                      if (hasRating || i > 0) const _Dot(),
                      Text(
                        item,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 14,
                        ),
                      ),
                    ],
                    ...badges,
                  ],
                ),
              ],
              if (genres.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final g in genres) DetailTag(g)],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot();
  @override
  Widget build(BuildContext context) => const ExcludeSemantics(
        child: Text('·',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 14)),
      );
}

/// Genere o tag: capsula tenue con testo secondario.
class DetailTag extends StatelessWidget {
  final String label;
  const DetailTag(this.label, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.divider.withAlpha(110),
          borderRadius: BorderRadius.circular(AppRadii.chip),
        ),
        child: Text(
          label,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
}

/// Etichetta accentata (es. ANIME) accanto ai metadati.
class DetailAccentBadge extends StatelessWidget {
  final String label;
  final Color color;
  const DetailAccentBadge(this.label,
      {super.key, this.color = AppColors.accent});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: color.withAlpha(30),
          border: Border.all(color: color.withAlpha(150)),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
          ),
        ),
      );
}

class DetailSectionTitle extends StatelessWidget {
  final String text;
  final Key? textKey;
  const DetailSectionTitle(this.text, {super.key, this.textKey});

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        child: Text(text,
            key: textKey, style: Theme.of(context).textTheme.titleLarge),
      );
}

/// Trama comprimibile: tre righe, poi «Mostra tutto».
class DetailOverview extends StatefulWidget {
  final String text;
  final int collapsedLines;
  const DetailOverview(this.text, {super.key, this.collapsedLines = 3});

  @override
  State<DetailOverview> createState() => _DetailOverviewState();
}

class _DetailOverviewState extends State<DetailOverview> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadii.chip),
      onTap: () => setState(() => _expanded = !_expanded),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.text,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 14,
              height: 1.5,
            ),
            maxLines: _expanded ? null : widget.collapsedLines,
            overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            _expanded ? 'Mostra meno' : 'Mostra tutto',
            style: const TextStyle(
              color: AppColors.accent,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class DetailInfo {
  final String label;
  final String value;
  final Color? color;
  const DetailInfo(this.label, this.value, {this.color});
}

/// Pannello informazioni: cifre brevi centrate in una riga; valori lunghi
/// (sviluppatori, piattaforme) in righe etichetta/valore.
class DetailInfoPanel extends StatelessWidget {
  final List<DetailInfo> stats;
  final List<DetailInfo> rows;
  const DetailInfoPanel(
      {super.key, this.stats = const [], this.rows = const []});

  @override
  Widget build(BuildContext context) {
    if (stats.isEmpty && rows.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.panel),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (stats.isNotEmpty)
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceAround,
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final s in stats)
                    Column(
                      children: [
                        Text(s.label,
                            style: const TextStyle(
                                color: AppColors.textSecondary, fontSize: 12)),
                        const SizedBox(height: 4),
                        Text(
                          s.value,
                          style: TextStyle(
                            color: s.color ?? AppColors.textPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: s.color == null ? 16 : 14,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          for (final (i, r) in rows.indexed) ...[
            if (i > 0 || stats.isNotEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Divider(height: 1),
              ),
            Text(r.label,
                style: const TextStyle(
                    color: AppColors.textSecondary, fontSize: 12)),
            const SizedBox(height: 4),
            Text(
              r.value,
              style: TextStyle(
                color: r.color ?? AppColors.textPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 14,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Avviso vicino al contenuto (offline, dati incompleti).
class DetailWarningBanner extends StatelessWidget {
  final String message;
  final IconData icon;
  const DetailWarningBanner(
      {super.key, required this.message, this.icon = Icons.cloud_off_rounded});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.accent.withAlpha(20),
        borderRadius: BorderRadius.circular(AppRadii.row),
        border: Border.all(color: AppColors.accent.withAlpha(90)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.accent, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Azione primaria arancione a tutta larghezza.
class DetailPrimaryButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool loading;
  final VoidCallback? onPressed;

  const DetailPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = Icons.add,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: loading ? null : onPressed,
        icon: loading
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: AppColors.textSecondary),
              )
            : Icon(icon),
        label: Text(label),
        style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14)),
      ),
    );
  }
}

/// Rimozione secondaria in fondo al dettaglio.
class DetailRemoveButton extends StatelessWidget {
  final bool loading;
  final VoidCallback onPressed;
  const DetailRemoveButton(
      {super.key, required this.onPressed, this.loading = false});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: TextButton.icon(
        onPressed: loading ? null : onPressed,
        icon: const Icon(Icons.delete_outline, size: 18),
        label: const Text('Rimuovi dalla libreria'),
        style: TextButton.styleFrom(
          foregroundColor: AppColors.failure,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

Future<bool> confirmDetailRemoval(BuildContext context,
        {required String title, required String message}) =>
    showAppConfirmDialog(context,
        title: title,
        message: message,
        confirmLabel: 'Rimuovi',
        destructive: true);

/// Vista d'errore: sempre con uscita, «Riprova» e azioni aggiuntive.
class DetailErrorView extends StatelessWidget {
  final String fallbackRoute;
  final String? title;
  final String message;
  final IconData icon;
  final VoidCallback? onRetry;
  final List<Widget> extra;

  const DetailErrorView({
    super.key,
    required this.fallbackRoute,
    required this.message,
    this.title,
    this.icon = Icons.error_outline,
    this.onRetry,
    this.extra = const [],
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(4),
            child: DetailBackButton(fallbackRoute: fallbackRoute),
          ),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: AppColors.failure.withAlpha(28),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, size: 36, color: AppColors.failure),
                    ),
                    if (title != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        title!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                    if (onRetry != null) ...[
                      const SizedBox(height: 16),
                      TextButton.icon(
                        onPressed: onRetry,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('Riprova'),
                      ),
                    ],
                    ...extra,
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
