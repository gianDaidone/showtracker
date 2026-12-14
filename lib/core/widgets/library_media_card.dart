import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class LibraryMediaCard extends StatelessWidget {
  final String title;
  final String? kicker, section;
  final Widget thumbnail;
  final bool upcoming;
  final VoidCallback onTap;
  final Widget? details;
  final Widget? action;
  final EdgeInsetsGeometry margin;

  const LibraryMediaCard({
    super.key,
    required this.title,
    this.kicker,
    this.section,
    required this.thumbnail,
    this.upcoming = false,
    required this.onTap,
    this.details,
    this.action,
    this.margin = const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
  });

  static Size thumbnailSize(BuildContext context, {bool upcoming = false}) {
    final narrow = MediaQuery.sizeOf(context).width < 360;
    if (upcoming) return Size(narrow ? 64 : 88, 60);
    return Size(narrow ? 76 : 108, 92);
  }

  // Keep the first line of metadata on the same axis across the three feeds.
  Widget _metadata() => ConstrainedBox(
        constraints: BoxConstraints(minHeight: upcoming ? 0 : 58),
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

  @override
  Widget build(BuildContext context) {
    final action = this.action;
    final size = thumbnailSize(context, upcoming: upcoming);
    final radius = BorderRadius.circular(14);
    if (kicker != null) return _featuredCard(context);
    final row = Card(
      margin: margin,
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
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 17,
                        height: 1.22,
                      ),
                    ),
                    if (details != null) ...[
                      const SizedBox(height: 5),
                      _metadata(),
                    ],
                  ],
                ),
              ),
              if (action != null) ...[
                const SizedBox(width: 8),
                SizedBox(
                    height: size.height,
                    child: Center(widthFactor: 1, child: action)),
              ],
            ],
          ),
        ),
      ),
    );
    if (section == null) return row;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Semantics(
              header: true,
              child: Text(section!,
                  style: Theme.of(context).textTheme.titleLarge))),
      row
    ]);
  }
}

class MediaBadge extends StatelessWidget {
  const MediaBadge(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: AppColors.divider.withAlpha(80),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(label,
            style: const TextStyle(
              color: AppColors.muted,
              fontWeight: FontWeight.w600,
              fontSize: 13,
              letterSpacing: 0.3,
            )),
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
      this.dropped = false});
  final VoidCallback? onTap;
  final String label;
  final bool featured, busy, done, dropped;
  @override
  Widget build(BuildContext context) {
    final filled = featured || done || dropped;
    return IconButton(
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
                        : featured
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
  }
}
