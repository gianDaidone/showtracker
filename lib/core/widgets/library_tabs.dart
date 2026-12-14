import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class LibraryTabs extends StatelessWidget {
  const LibraryTabs({super.key, required this.labels, this.controller});
  final List<String> labels;
  final TabController? controller;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        const style = TextStyle(
            fontFamily: 'Geist',
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: 0);
        final scale = MediaQuery.textScalerOf(context);
        final compact = labels.any((label) {
          final p = TextPainter(
              text: TextSpan(text: label, style: style),
              textScaler: scale,
              textDirection: Directionality.of(context))
            ..layout();
          final over = p.width + 16 > (box.maxWidth - 8) / labels.length;
          p.dispose();
          return over;
        });
        return DecoratedBox(
            decoration: BoxDecoration(
                color: AppColors.surface,
                border: Border.all(color: AppColors.divider),
                borderRadius: BorderRadius.circular(40)),
            child: TabBar(
                controller: controller,
                isScrollable: compact,
                tabAlignment: compact ? TabAlignment.start : TabAlignment.fill,
                labelPadding:
                    EdgeInsets.symmetric(horizontal: compact ? 14 : 4),
                padding: const EdgeInsets.all(3),
                labelStyle: style,
                unselectedLabelStyle: style,
                labelColor: AppColors.highlight,
                unselectedLabelColor: AppColors.muted,
                dividerHeight: 0,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: const ShapeDecoration(
                    shape: StadiumBorder(), color: AppColors.selected),
                tabs: [
                  for (final label in labels)
                    Tab(height: scale.scale(15).clamp(24, 60) + 24, text: label)
                ]));
      });
}
