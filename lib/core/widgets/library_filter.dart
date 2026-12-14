import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class LibraryFilter extends StatelessWidget {
  const LibraryFilter(
      {super.key,
      required this.label,
      required this.isSelected,
      required this.onTap});
  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
      selected: isSelected,
      child: TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
              foregroundColor:
                  isSelected ? AppColors.highlight : AppColors.muted,
              backgroundColor:
                  isSelected ? AppColors.selected : AppColors.surface,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              minimumSize: const Size(48, 48),
              textStyle:
                  const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          child: Text(label)));
}
