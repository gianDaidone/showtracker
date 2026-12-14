import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class SectionHeaderTitle extends StatelessWidget {
  final IconData icon;
  final String title;
  final Widget? subtitle;
  final Widget? titleAction;

  const SectionHeaderTitle({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.titleAction,
  });

  @override
  Widget build(BuildContext context) {
    final titleAction = this.titleAction;
    return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox.square(
              dimension: 34,
              child: Center(
                  child: icon == Icons.live_tv_outlined
                      ? const SeriesSymbol()
                      : Icon(icon, color: AppColors.accent, size: 34))),
          const SizedBox(width: 12),
          Flexible(
              child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  children: [
                Text(title, style: Theme.of(context).textTheme.headlineSmall),
                if (subtitle != null)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(child: subtitle!),
                    if (titleAction != null) titleAction
                  ]),
              ])),
        ]));
  }
}

/// Il centro ottico è il centro del display, indipendente dall'antenna.
class SeriesSymbol extends StatelessWidget {
  const SeriesSymbol(
      {super.key, this.size = 32, this.color = AppColors.accent});
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _Television(color));
}

class _Television extends CustomPainter {
  const _Television(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.save();
    canvas.scale(size.width / 32);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(2, 6.5, 28, 19), const Radius.circular(4)),
        pen);
    canvas.drawPath(
        Path()
          ..moveTo(11, 1.7)
          ..lineTo(16, 6.5)
          ..lineTo(21, 1.7),
        pen);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Television oldDelegate) => oldDelegate.color != color;
}
