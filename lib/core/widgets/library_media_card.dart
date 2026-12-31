import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Card comune degli elenchi. Le righe hanno sempre la stessa struttura:
/// immagine, colonna con titolo, [subtitle] e [footer], colonna destra con
/// [badge] e [action]. Un dato assente lascia vuoto il proprio posto.
class LibraryMediaCard extends StatelessWidget {
  final String title;
  final String? kicker, section;
  final Widget thumbnail;
  final bool upcoming;
  final VoidCallback? onTap;

  /// Metadati della card in evidenza e delle uscite.
  final Widget? details;

  /// Riga grigia sotto il titolo e dato allineato al fondo dell'immagine.
  final Widget? subtitle, footer;

  /// Etichetta a destra, una voce per riga: `['S01', 'E02']` o `['2026']`.
  final List<String> badge;
  final Widget? action;
  final Color? sectionColor;
  final TextStyle? titleStyle;
  final EdgeInsetsGeometry margin;

  static const rowMargin = EdgeInsets.symmetric(horizontal: 16, vertical: 8);

  /// Margine della prima riga sotto un [LibrarySectionTitle].
  static const underTitleMargin = EdgeInsets.fromLTRB(16, 0, 16, 8);

  const LibraryMediaCard({
    super.key,
    required this.title,
    this.kicker,
    this.section,
    required this.thumbnail,
    this.upcoming = false,
    this.onTap,
    this.details,
    this.subtitle,
    this.footer,
    this.badge = const [],
    this.action,
    this.sectionColor,
    this.titleStyle,
    this.margin = rowMargin,
  });

  static Size thumbnailSize(BuildContext context, {bool upcoming = false}) {
    final narrow = MediaQuery.sizeOf(context).width < 360;
    if (upcoming) return Size(narrow ? 64 : 88, 60);
    return Size(narrow ? 76 : 108, 92);
  }

  // Keep the first line of metadata on the same axis across the three feeds.
  Widget _metadata() => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 58),
        child: details,
      );

  static double featuredHeight(BuildContext context) =>
      (MediaQuery.sizeOf(context).width * .58).clamp(216, 290);

  static const _shade = BoxDecoration(
      gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Colors.transparent,
      AppColors.fadeStart,
      AppColors.fadeEnd,
      AppColors.ink
    ],
    stops: [0, .28, .74, 1],
  ));

  Widget _featuredCard(BuildContext context) {
    const shadow = [Shadow(color: AppColors.shadow, blurRadius: 8)];
    final description = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(kicker!,
            style: const TextStyle(
                color: AppColors.highlight,
                fontWeight: FontWeight.w800,
                fontSize: 13,
                letterSpacing: .6,
                shadows: shadow)),
        const SizedBox(height: 3),
        Text(title,
            style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 30,
                fontWeight: FontWeight.w900,
                height: 1.08,
                letterSpacing: -.85,
                shadows: shadow)),
        const SizedBox(height: 8),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: _metadata()),
          if (action != null) ...[const SizedBox(width: 8), action!],
        ]),
      ],
    );
    return Padding(
      padding: margin,
      child: Material(
        color: AppColors.ink,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          onTap: onTap,
          child: Stack(children: [
            // Long titles can extend onto the solid base without stretching the image.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: featuredHeight(context),
              child: Stack(fit: StackFit.expand, children: [
                ExcludeSemantics(child: thumbnail),
                const DecoratedBox(decoration: _shade),
              ]),
            ),
            Container(
              constraints: BoxConstraints(minHeight: featuredHeight(context)),
              padding: const EdgeInsets.fromLTRB(18, 16, 12, 16),
              alignment: Alignment.bottomLeft,
              child: description,
            ),
          ]),
        ),
      ),
    );
  }

  Widget _title() => Text(
        title,
        style: const TextStyle(
          color: AppColors.textPrimary,
          fontWeight: FontWeight.bold,
          fontSize: 17,
          height: 1.22,
        ).merge(titleStyle),
      );

  List<Widget> _upcomingContent() => [
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title(),
              if (details != null) ...[const SizedBox(height: 5), details!],
            ],
          ),
        ),
        if (action != null) ...[const SizedBox(width: 8), action!],
      ];

  List<Widget> _rowContent(double height) => [
        Expanded(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: height),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _title(),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: DefaultTextStyle.merge(
                          style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              height: 1.4),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          child: subtitle!,
                        ),
                      ),
                  ],
                ),
                if (footer != null)
                  Padding(
                      padding: const EdgeInsets.only(top: 4), child: footer),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 56, maxWidth: 104),
          child: Column(children: [
            if (badge.isEmpty)
              const SizedBox(height: 40)
            else
              _StackedBadge(badge),
            if (action != null) ...[const SizedBox(height: 4), action!],
          ]),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final size = thumbnailSize(context, upcoming: upcoming);
    final radius = BorderRadius.circular(14);
    if (kicker != null) return _featuredCard(context);
    final row = Card(
      margin: section == null ? margin : underTitleMargin,
      color: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: radius),
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            crossAxisAlignment:
                upcoming ? CrossAxisAlignment.center : CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox.fromSize(size: size, child: thumbnail),
              ),
              const SizedBox(width: 10),
              ...upcoming ? _upcomingContent() : _rowContent(size.height),
            ],
          ),
        ),
      ),
    );
    if (section == null) return row;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      LibrarySectionTitle(section!, color: sectionColor),
      row,
    ]);
  }
}

/// Titolo di una sezione, con la striscia colorata dello stato se presente.
class LibrarySectionTitle extends StatelessWidget {
  const LibrarySectionTitle(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
        child: Semantics(
          header: true,
          child: LibrarySectionLabel(
              color: color,
              child: Text(text, style: Theme.of(context).textTheme.titleLarge)),
        ),
      );
}

/// Striscia di stato accanto a un titolo, usata anche nelle librerie.
class LibrarySectionLabel extends StatelessWidget {
  const LibrarySectionLabel({super.key, required this.child, this.color});
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(children: [
        if (color != null) ...[
          SizedBox(width: 4, height: 22, child: ColoredBox(color: color!)),
          const SizedBox(width: 8),
        ],
        Expanded(child: child),
      ]);
}

/// Dato con icona nella riga in basso: data, voto o durata.
class MediaMetric extends StatelessWidget {
  const MediaMetric(this.icon, this.label,
      {super.key, this.color = AppColors.textSecondary, this.semanticsLabel});
  final IconData icon;
  final String label;
  final Color color;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: 4),
          Flexible(
            child: Text(label,
                semanticsLabel: semanticsLabel,
                style: TextStyle(
                    color: color,
                    fontSize: 14,
                    fontWeight: color == AppColors.textSecondary
                        ? null
                        : FontWeight.w600)),
          ),
        ],
      );
}

class _StackedBadge extends StatelessWidget {
  const _StackedBadge(this.lines);
  final List<String> lines;

  @override
  Widget build(BuildContext context) => Semantics(
        label: lines.join(' '),
        excludeSemantics: true,
        child: Container(
          constraints: const BoxConstraints(minWidth: 56, minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.divider.withAlpha(80),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final line in lines)
                Text(line,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: MediaBadge.textStyle.copyWith(height: 1.3)),
            ],
          ),
        ),
      );
}

class MediaBadge extends StatelessWidget {
  const MediaBadge(this.label, {super.key});
  final String label;

  static const textStyle = TextStyle(
    color: AppColors.muted,
    fontWeight: FontWeight.w600,
    fontSize: 13,
    letterSpacing: 0.3,
  );

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.divider.withAlpha(80),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(label, style: textStyle),
      );
}

class MediaCheck extends StatelessWidget {
  const MediaCheck(
      {super.key,
      required this.onTap,
      required this.label,
      required this.featured,
      this.busy = false,
      this.done = false,
      this.dropped = false,
      this.checked});
  final VoidCallback? onTap;
  final String label;
  final bool featured, busy, done, dropped;

  /// Casella reversibile dell'episodio, annunciata come selezionata o no.
  final bool? checked;

  @override
  Widget build(BuildContext context) {
    final accent = featured || checked == true;
    final filled = accent || done || dropped;
    final button = IconButton(
        tooltip: label,
        onPressed: busy ? null : onTap,
        style: IconButton.styleFrom(
            padding: EdgeInsets.zero, minimumSize: const Size.square(48)),
        icon: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: featured ? 42 : 30,
            height: featured ? 42 : 30,
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: dropped
                    ? AppColors.failure
                    : done
                        ? AppColors.success
                        : accent
                            ? AppColors.accent
                            : Colors.transparent,
                border: filled
                    ? null
                    : Border.all(color: AppColors.muted, width: 1.5)),
            child: Center(
                child: busy
                    ? const SizedBox.square(
                        dimension: 17,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(dropped ? Icons.flag : Icons.check,
                        color: filled ? AppColors.ink : AppColors.textPrimary,
                        size: featured ? 24 : 18))));
    return checked == null
        ? button
        : Semantics(checked: checked, child: button);
  }
}
