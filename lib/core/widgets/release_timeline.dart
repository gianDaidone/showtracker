import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class ReleaseTimeline<T extends Object> extends StatelessWidget {
  final List<T> items;
  final DateTime? Function(T item) dateFor;
  final Key Function(T item) keyFor;
  final Widget Function(BuildContext context, T item) cardBuilder;
  final DateTime now;

  const ReleaseTimeline({
    super.key,
    required this.items,
    required this.now,
    required this.dateFor,
    required this.keyFor,
    required this.cardBuilder,
  });

  static const _weekdays = [
    'Lunedì',
    'Martedì',
    'Mercoledì',
    'Giovedì',
    'Venerdì',
    'Sabato',
    'Domenica',
  ];
  static const _months = [
    'Gen',
    'Feb',
    'Mar',
    'Apr',
    'Mag',
    'Giu',
    'Lug',
    'Ago',
    'Set',
    'Ott',
    'Nov',
    'Dic',
  ];

  (String, String?) _dayLabel(DateTime day) {
    final today = DateUtils.dateOnly(now);
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final weekday = day == today
        ? 'Oggi'
        : day == tomorrow
            ? 'Domani'
            : _weekdays[day.weekday - 1];
    final year = day.year == now.year ? '' : ' ${day.year}';
    return (weekday, '${day.day} ${_months[day.month - 1]}$year');
  }

  @override
  Widget build(BuildContext context) {
    final byDay = <DateTime?, List<T>>{};
    for (final item in items) {
      final date = dateFor(item);
      final day = date == null ? null : DateUtils.dateOnly(date.toLocal());
      (byDay[day] ??= []).add(item);
    }

    final rows = <({Key key, (String, String?)? label, T? item})>[];
    final days = byDay.keys.whereType<DateTime>().toList()..sort();
    for (final day in [...days, if (byDay.containsKey(null)) null]) {
      rows.add((
        key: ValueKey(day),
        label: day == null ? ('Data da annunciare', null) : _dayLabel(day),
        item: null,
      ));
      for (final item in byDay[day]!) {
        rows.add((key: keyFor(item), label: null, item: item));
      }
    }
    final rowIndices = {
      for (final (index, row) in rows.indexed) row.key: index
    };

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final row = rows[index];
                final item = row.item;
                if (item == null) {
                  final (label, date) = row.label!;
                  return Padding(
                      key: row.key,
                      padding: const EdgeInsets.only(top: 10, bottom: 12),
                      child: Semantics(
                          header: true,
                          container: true,
                          excludeSemantics: true,
                          label: date == null ? label : '$label · $date',
                          child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(label,
                                    style:
                                        Theme.of(context).textTheme.titleLarge),
                                if (date != null)
                                  Text(date,
                                      style: const TextStyle(
                                          color: AppColors.muted,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 15))
                              ])));
                }
                final last =
                    index == rows.length - 1 || rows[index + 1].item == null;
                return Stack(key: row.key, children: [
                  Positioned(
                      left: 5,
                      top: 0,
                      bottom: last ? null : 0,
                      height: last ? 36 : null,
                      width: 2,
                      child: const ColoredBox(color: AppColors.accent)),
                  Positioned(
                      left: 1,
                      top: 31,
                      child: Container(
                          width: 10,
                          height: 10,
                          decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.accent))),
                  Padding(
                      padding: const EdgeInsets.only(left: 20, bottom: 12),
                      child: cardBuilder(context, item)),
                ]);
              },
              childCount: rows.length,
              findChildIndexCallback: (key) => rowIndices[key],
            ),
          ),
        ),
      ],
    );
  }
}
