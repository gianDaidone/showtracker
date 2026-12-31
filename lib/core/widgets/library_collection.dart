import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../database/tables/enums.dart';
import '../theme/app_theme.dart';
import 'app_search_field.dart';
import 'library_media_card.dart';
import 'media_image.dart';
import 'section_header_title.dart';
import 'status_message.dart';

/// Uno stato della libreria con l'etichetta del dominio («Visti», «Giocati»…).
typedef LibraryStatusSpec = ({MediaStatus status, String label});

/// Icona e colore di uno stato; `null` è «Tutti».
(IconData, Color) libraryStatusLook(MediaStatus? status) => switch (status) {
      null => (Icons.format_list_bulleted_rounded, AppColors.accent),
      MediaStatus.watching => (Icons.play_arrow_rounded, AppColors.highlight),
      MediaStatus.planToWatch => (
          Icons.bookmark_border_rounded,
          AppColors.muted
        ),
      MediaStatus.completed => (
          Icons.check_circle_outline_rounded,
          AppColors.success
        ),
      MediaStatus.paused => (Icons.pause_rounded, AppColors.textSecondary),
      MediaStatus.dropped => (Icons.flag_outlined, AppColors.failure),
    };

/// Voto con la virgola decimale: «9,5».
String formatLibraryRating(double rating) =>
    rating.toStringAsFixed(1).replaceAll('.', ',');

/// Data breve per le uscite future: «6 mar», con l'anno se diverso.
String formatLibraryReleaseDate(DateTime date, {DateTime? now}) {
  const months = [
    'gen',
    'feb',
    'mar',
    'apr',
    'mag',
    'giu',
    'lug',
    'ago',
    'set',
    'ott',
    'nov',
    'dic',
  ];
  final local = date.toLocal();
  final year =
      local.year == (now ?? DateTime.now()).year ? '' : ' ${local.year}';
  return '${local.day} ${months[local.month - 1]}$year';
}

/// Pagina libreria comune a Serie, Film e Giochi.
///
/// Con «Tutti» ogni stato è una riga orizzontale di copertine, come la
/// pagina Tutti di Cerca; con uno stato scelto la lista scorre in verticale.
class LibraryCollectionScreen<T> extends StatefulWidget {
  const LibraryCollectionScreen({
    super.key,
    required this.icon,
    required this.title,
    required this.searchHint,
    required this.allLabel,
    required this.statuses,
    required this.items,
    required this.statusOf,
    required this.titleOf,
    required this.keyOf,
    required this.posterBuilder,
    required this.rowBuilder,
    required this.fallbackRoute,
    required this.empty,
    required this.allNoun,
    this.headerAction,
    this.labelOf,
  });

  final IconData icon;
  final String title;
  final String searchHint;
  final String allLabel;
  final List<LibraryStatusSpec> statuses;
  final AsyncValue<List<T>> items;
  final MediaStatus Function(T) statusOf;
  final String Function(T) titleOf;
  final Object Function(T) keyOf;

  /// Copertina della riga «Tutti», già dimensionata.
  final Widget Function(BuildContext, T, LibraryPosterSize) posterBuilder;

  /// Riga della lista verticale di uno stato.
  final Widget Function(BuildContext, T) rowBuilder;

  /// Destinazione della freccia indietro senza pagina precedente.
  final String fallbackRoute;

  /// Libreria vuota: messaggio e azione.
  final StatusMessage empty;

  /// «tutte le serie», «tutti i film»: usato nei messaggi senza risultati.
  final String allNoun;
  final Widget? headerAction;

  /// Etichetta degli stati fuori da [statuses]; predefinita `status.label`.
  final String Function(MediaStatus)? labelOf;

  @override
  State<LibraryCollectionScreen<T>> createState() =>
      _LibraryCollectionScreenState<T>();
}

class _LibraryCollectionScreenState<T>
    extends State<LibraryCollectionScreen<T>> {
  final _controller = TextEditingController();
  String _query = '';
  MediaStatus? _status;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(widget.fallbackRoute);
    }
  }

  void _clearQuery() {
    _controller.clear();
    setState(() => _query = '');
  }

  void _showAll() {
    _controller.clear();
    setState(() {
      _query = '';
      _status = null;
    });
  }

  /// Gli stati del dominio, più quelli fuori elenco che hanno titoli.
  List<LibraryStatusSpec> _statusesFor(List<T> items) {
    final known = {for (final s in widget.statuses) s.status};
    return [
      ...widget.statuses,
      for (final status in MediaStatus.values)
        if (!known.contains(status) &&
            items.any((i) => widget.statusOf(i) == status))
          (status: status, label: (widget.labelOf ?? (s) => s.label)(status)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.items;
    final all = snapshot.value ?? const [];
    final total = snapshot.hasValue ? all.length : null;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 16, 4),
              child: Row(children: [
                IconButton(
                  tooltip: 'Indietro',
                  icon: const Icon(Icons.arrow_back_rounded,
                      color: AppColors.textPrimary),
                  onPressed: _back,
                ),
                const SizedBox(width: 2),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: SectionHeaderTitle(
                      icon: widget.icon,
                      title: widget.title,
                      subtitle: total == null
                          ? null
                          : Text('$total',
                              semanticsLabel: '$total titoli in libreria',
                              style: const TextStyle(
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 17)),
                    ),
                  ),
                ),
                if (widget.headerAction != null) widget.headerAction!,
              ]),
            ),
            Expanded(child: _body(snapshot, all)),
          ],
        ),
      ),
    );
  }

  Widget _body(AsyncValue<List<T>> snapshot, List<T> all) {
    if (snapshot.hasError && !snapshot.hasValue) {
      return const StatusMessage(
        icon: Icons.wifi_off_rounded,
        title: 'Caricamento non riuscito',
        message: 'Controlla la connessione e riprova.',
        error: true,
      );
    }
    if (!snapshot.hasValue) {
      return const Center(child: CircularProgressIndicator());
    }
    if (all.isEmpty) return widget.empty;

    final needle = _query.toLowerCase();
    final matching = needle.isEmpty
        ? all
        : all
            .where((i) => widget.titleOf(i).toLowerCase().contains(needle))
            .toList();
    final statuses = _statusesFor(all);
    final byStatus = {
      for (final s in statuses)
        s.status: [
          for (final i in matching)
            if (widget.statusOf(i) == s.status) i
        ],
    };
    // Lo stato scelto può sparire dopo una modifica ai titoli.
    final selected = statuses.any((s) => s.status == _status) ? _status : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: AppSearchField(
            controller: _controller,
            autofocus: false,
            hint: widget.searchHint,
            onChanged: (v) => setState(() => _query = v.trim()),
            onClear: _clearQuery,
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(children: [
            LibraryStatusChip(
              status: null,
              label: widget.allLabel,
              count: matching.length,
              selected: selected == null,
              onTap: () => setState(() => _status = null),
            ),
            for (final s in statuses)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: LibraryStatusChip(
                  status: s.status,
                  label: s.label,
                  count: byStatus[s.status]!.length,
                  selected: selected == s.status,
                  onTap: () => setState(() => _status = s.status),
                ),
              ),
          ]),
        ),
        Expanded(
          child: selected == null
              ? _allView(statuses, byStatus)
              : _statusView(statuses.firstWhere((s) => s.status == selected),
                  byStatus[selected]!),
        ),
      ],
    );
  }

  Widget _noResults(String title) => StatusMessage(
        icon: Icons.search_off_rounded,
        title: title,
        message: _query.isEmpty
            ? null
            : 'Prova un altro titolo o mostra ${widget.allNoun}.',
        action: OutlinedButton(
            onPressed: _showAll,
            child: Text('Mostra ${widget.allLabel.toLowerCase()}')),
      );

  Widget _allView(
      List<LibraryStatusSpec> statuses, Map<MediaStatus, List<T>> byStatus) {
    final sections = [
      for (final s in statuses)
        if (byStatus[s.status]!.isNotEmpty) s
    ];
    if (sections.isEmpty) {
      return _noResults('Nessun risultato per «$_query»');
    }
    final size = LibraryPosterSize.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ListView.builder(
      padding: EdgeInsets.only(top: 4, bottom: 24 + bottom),
      itemCount: sections.length,
      itemBuilder: (context, index) {
        final s = sections[index];
        final items = byStatus[s.status]!;
        return LibraryPosterRow(
          key: ValueKey(s.status),
          title: s.label,
          count: items.length,
          color: libraryStatusLook(s.status).$2,
          size: size,
          onSeeAll: () => setState(() => _status = s.status),
          children: [
            for (final item in items.take(_rowCap))
              KeyedSubtree(
                key: ValueKey(widget.keyOf(item)),
                child: widget.posterBuilder(context, item, size),
              ),
          ],
        );
      },
    );
  }

  Widget _statusView(LibraryStatusSpec spec, List<T> items) {
    if (items.isEmpty) {
      return _noResults(_query.isEmpty
          ? 'Nessun titolo in «${spec.label}»'
          : 'Nessun risultato in «${spec.label}» per «$_query»');
    }
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ListView.builder(
      key: PageStorageKey(spec.status),
      padding: EdgeInsets.only(top: 4, bottom: 24 + bottom),
      itemCount: items.length,
      findChildIndexCallback: (key) {
        final value = (key as ValueKey).value;
        final i = items.indexWhere((e) => widget.keyOf(e) == value);
        return i < 0 ? null : i;
      },
      itemBuilder: (context, i) => KeyedSubtree(
        key: ValueKey(widget.keyOf(items[i])),
        child: widget.rowBuilder(context, items[i]),
      ),
    );
  }
}

/// Copertine per riga in «Tutti»: le altre si raggiungono con «Vedi tutti».
const _rowCap = 20;

/// Misure delle copertine di «Tutti», le stesse delle righe e di Cerca.
class LibraryPosterSize {
  const LibraryPosterSize(this.width, this.height, this.textHeight);
  final double width, height, textHeight;

  static LibraryPosterSize of(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context);
    return LibraryPosterSize(
        108, 92, scale.scale(15) * 1.25 + scale.scale(13) * 1.4 + 12);
  }
}

/// Filtro di stato: icona colorata, etichetta e conteggio in una pill.
class LibraryStatusChip extends StatelessWidget {
  const LibraryStatusChip({
    super.key,
    required this.status,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final MediaStatus? status;
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = libraryStatusLook(status);
    return Semantics(
      selected: selected,
      button: true,
      label: '$label, $count',
      excludeSemantics: true,
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: selected ? AppColors.highlight : AppColors.muted,
          backgroundColor: selected ? AppColors.selected : AppColors.surface,
          padding: const EdgeInsets.fromLTRB(12, 0, 10, 0),
          minimumSize: const Size(48, 48),
          shape: StadiumBorder(
              side: BorderSide(
                  color: selected ? AppColors.selected : AppColors.divider)),
          textStyle: const TextStyle(
              fontFamily: 'Geist', fontWeight: FontWeight.w700, fontSize: 14),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 7),
          Text(label),
          const SizedBox(width: 7),
          Container(
            constraints: const BoxConstraints(minWidth: 22),
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: .18),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text('$count',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    height: 1.35)),
          ),
        ]),
      ),
    );
  }
}

/// Sezione di «Tutti»: titolo con conteggio e ›, copertine e «Vedi tutti».
class LibraryPosterRow extends StatelessWidget {
  const LibraryPosterRow({
    super.key,
    required this.title,
    required this.count,
    required this.size,
    required this.onSeeAll,
    required this.children,
    this.color,
  });

  /// Colore dello stato nella striscia accanto al titolo.
  final Color? color;

  final String title;
  final int count;
  final LibraryPosterSize size;
  final VoidCallback onSeeAll;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
            child: Row(children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: LibrarySectionLabel(
                      color: color,
                      child: Text.rich(
                        TextSpan(text: title, children: [
                          TextSpan(
                              text: '  $count',
                              style: const TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0)),
                        ]),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge,
                      )),
                ),
              ),
              IconButton(
                  tooltip: 'Vedi tutti: $title',
                  color: AppColors.textSecondary,
                  onPressed: onSeeAll,
                  icon: const Icon(Icons.chevron_right_rounded)),
            ]),
          ),
          SizedBox(
            height: size.height + size.textHeight,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: children.length + 1,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) => i == children.length
                  ? _SeeAllCard(size: size, onTap: onSeeAll)
                  : children[i],
            ),
          ),
        ],
      ),
    );
  }
}

class _SeeAllCard extends StatelessWidget {
  const _SeeAllCard({required this.size, required this.onTap});
  final LibraryPosterSize size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadii.image),
              side: const BorderSide(color: AppColors.divider)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: size.width,
              height: size.height,
              // Con testo grande icona e scritta si riducono insieme.
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 17,
                        backgroundColor: AppColors.divider,
                        child: Icon(Icons.chevron_right_rounded,
                            color: AppColors.accent),
                      ),
                      SizedBox(height: 6),
                      Text('Vedi tutti',
                          style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}

/// Immagine di una copertina con icona di riserva, badge e avanzamento.
class LibraryThumbnail extends StatelessWidget {
  const LibraryThumbnail({
    super.key,
    required this.url,
    required this.source,
    required this.fallbackIcon,
    this.badge,
    this.progress,
  });

  final String? url;
  final MediaImageSource source;
  final IconData fallbackIcon;
  final String? badge;

  /// Avanzamento 0–1 sul bordo inferiore; verde quando completo.
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: AppColors.divider,
      child: Center(
          child: Icon(fallbackIcon, color: AppColors.textSecondary, size: 28)),
    );
    final progress = this.progress;
    return Stack(fit: StackFit.expand, children: [
      url == null
          ? fallback
          : MediaImage(
              source: source,
              imageUrl: url!,
              fit: BoxFit.cover,
              placeholder: (_, __) =>
                  const ColoredBox(color: AppColors.divider),
              errorWidget: (_, __, ___) => fallback,
            ),
      if (badge != null)
        Positioned(
          top: 6,
          left: 6,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(AppRadii.chip)),
            child: Text(badge!,
                style: const TextStyle(
                    color: AppColors.ink,
                    fontSize: 11,
                    fontWeight: FontWeight.w800)),
          ),
        ),
      if (progress != null)
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: LibraryProgressBar(value: progress, overlay: true),
        ),
    ]);
  }
}

/// Barra sottile di avanzamento: arancione, verde quando completa.
class LibraryProgressBar extends StatelessWidget {
  const LibraryProgressBar(
      {super.key, required this.value, this.overlay = false});
  final double value;
  final bool overlay;

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(0.0, 1.0);
    final bar = LinearProgressIndicator(
      value: v,
      minHeight: 4,
      backgroundColor:
          overlay ? AppColors.ink.withAlpha(190) : AppColors.divider,
      valueColor:
          AlwaysStoppedAnimation(v >= 1 ? AppColors.success : AppColors.accent),
    );
    return ExcludeSemantics(
        child: overlay
            ? bar
            : ClipRRect(borderRadius: BorderRadius.circular(2), child: bar));
  }
}

/// Copertina con titolo e una riga di informazioni sotto.
class LibraryPosterCard extends StatelessWidget {
  const LibraryPosterCard({
    super.key,
    required this.size,
    required this.thumbnail,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.subtitleSemantics,
  });

  final LibraryPosterSize size;
  final Widget thumbnail;
  final String title;
  final String? subtitle;

  /// Testo da leggere al posto di [subtitle] quando contiene sigle.
  final String? subtitleSemantics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: [title, if (subtitle != null) subtitleSemantics ?? subtitle]
          .join(', '),
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.image),
        child: SizedBox(
          width: size.width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.image),
                child: SizedBox(
                    width: size.width, height: size.height, child: thumbnail),
              ),
              const SizedBox(height: 8),
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.25)),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                        height: 1.4)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Riga della lista verticale: miniatura, titolo intero e informazioni.
class LibraryListRow extends StatelessWidget {
  const LibraryListRow({
    super.key,
    required this.thumbnail,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.subtitleSemantics,
    this.progress,
    this.footer,
  });

  final Widget thumbnail;
  final String title;
  final String? subtitle;

  /// Testo da leggere al posto di [subtitle] quando contiene sigle.
  final String? subtitleSemantics;
  final double? progress;

  /// Dato aggiuntivo sotto il sottotitolo, ad esempio il voto personale.
  final Widget? footer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    final progress = this.progress;
    final footer = this.footer;
    return LibraryMediaCard(
      title: title,
      thumbnail: thumbnail,
      onTap: onTap,
      subtitle: subtitle == null
          ? null
          : Text(subtitle, semanticsLabel: subtitleSemantics),
      footer: progress == null && footer == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (progress != null) LibraryProgressBar(value: progress),
                if (progress != null && footer != null)
                  const SizedBox(height: 6),
                if (footer != null) footer,
              ],
            ),
    );
  }
}
