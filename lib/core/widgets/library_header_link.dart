import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'section_header_title.dart';

/// L'icona, il titolo, il conteggio e la freccia aprono insieme la libreria.
class LibraryHeaderLink extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget subtitle;
  final String tooltip;
  final VoidCallback onTap;

  const LibraryHeaderLink({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);

    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            splashColor: AppColors.accent.withValues(alpha: 0.16),
            highlightColor: AppColors.accent.withValues(alpha: 0.08),
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: SectionHeaderTitle(
                icon: icon,
                title: title,
                subtitle: subtitle,
                titleAction: const Icon(Icons.chevron_right_rounded, size: 22),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LibrarySearchButton extends StatelessWidget {
  final VoidCallback onPressed;
  final String tooltip;

  const LibrarySearchButton({
    super.key,
    required this.onPressed,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) => IconButton.filled(
        style: IconButton.styleFrom(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.textPrimary,
          fixedSize: const Size.square(48),
          shape: const CircleBorder(side: BorderSide(color: AppColors.divider)),
        ),
        icon: const Icon(Icons.search_rounded, size: 24),
        onPressed: onPressed,
        tooltip: tooltip,
      );
}
