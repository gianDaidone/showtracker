import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// «Chiudi» circolare sopra immagini e video: il cerchio misura [size], l'area
/// di tocco [tapSize]. Chi lo posiziona sottrae [inset] dai propri margini.
class CircleCloseButton extends StatelessWidget {
  static const tapSize = 48.0;

  /// Spazio trasparente tra il bordo dell'area di tocco e un cerchio di [size].
  static double inset(double size) => (tapSize - size) / 2;

  final VoidCallback onPressed;
  final double size;
  final double iconSize;
  final Color color;
  final Color backgroundColor;

  const CircleCloseButton({
    super.key,
    required this.onPressed,
    required this.backgroundColor,
    this.size = 36,
    this.iconSize = 20,
    this.color = AppColors.textPrimary,
  });

  @override
  Widget build(BuildContext context) => IconButton(
        style: IconButton.styleFrom(
          backgroundColor: backgroundColor,
          foregroundColor: color,
          fixedSize: Size.square(size),
          minimumSize: Size.square(size),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.padded,
        ),
        iconSize: iconSize,
        tooltip: 'Chiudi',
        icon: const Icon(Icons.close),
        onPressed: onPressed,
      );
}
