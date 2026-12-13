import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/firdaws_user_provider.dart';
import '../services/activity_stats_store.dart';
import '../widgets/calm_ui.dart';

/// إحصائيات سجل الصلاة: آخر 7 أيام وآخر 30 يومًا.
class PrayerStatsScreen extends StatelessWidget {
  const PrayerStatsScreen({super.key});

  static const Map<String, String> _names = {
    'fajr': 'الفجر',
    'dhuhr': 'الظهر',
    'asr': 'العصر',
    'maghrib': 'المغرب',
    'isha': 'العشاء',
  };

  @override
  Widget build(BuildContext context) {
    final user = context.watch<FirdawsUserProvider>();
    final today = DateTime.now();
    final days = List<DateTime>.generate(
      30,
      (i) => DateTime(today.year, today.month, today.day - i),
    );
    final week = days.take(7).toList();

    int completedFor(List<DateTime> range) => range.fold<int>(
        0, (sum, d) => sum + user.recordForDate(d).completedObligatoryCount);

    final weekDone = completedFor(week);
    final monthDone = completedFor(days);
    final weekRate = (weekDone / (week.length * 5) * 100).round();
    final monthRate = (monthDone / (days.length * 5) * 100).round();

    // نسبة الالتزام بكل صلاة خلال آخر 30 يومًا.
    final perPrayer = <String, int>{
      for (final key in FirdawsUserProvider.obligatoryPrayerKeys)
        key: days
            .where((d) => user.recordForDate(d).statusFor(key).isCompleted)
            .length,
    };

    final theme = Theme.of(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: CalmPage(
        title: 'إحصائيات الصلاة',
        subtitle: 'متابعة التزامك خلال الأسبوع وآخر 30 يومًا',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ResponsiveStatGrid(
              stats: [
                CalmStat(value: '$weekRate٪', label: 'التزام آخر 7 أيام'),
                CalmStat(value: '$monthRate٪', label: 'التزام آخر 30 يومًا'),
                CalmStat(
                    value: '${user.currentPrayerStreak}',
                    label: 'أيام متتالية حاليًا'),
                CalmStat(
                    value: '${user.bestPrayerStreak}', label: 'أفضل سلسلة'),
              ],
            ),
            const SizedBox(height: 22),
            const CalmSectionTitle('آخر 7 أيام'),
            const SizedBox(height: 10),
            CalmCard(
              child: Column(
                children: [
                  for (final d in week.reversed)
                    _DayBar(
                      label: _dayLabel(d, today),
                      count: user.recordForDate(d).completedObligatoryCount,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            const CalmSectionTitle('آخر 30 يومًا'),
            const SizedBox(height: 10),
            CalmCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'كل مربع يمثل يومًا واحدًا. كلما ازداد امتلاء اللون زاد عدد الصلوات المسجّلة.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      _HeatmapLegendItem(
                        color: theme.colorScheme.primary.withOpacity(.08),
                        label: 'لا تسجيل',
                      ),
                      _HeatmapLegendItem(
                        color: theme.colorScheme.primary.withOpacity(.4),
                        label: 'تسجيل جزئي',
                      ),
                      _HeatmapLegendItem(
                        color: theme.colorScheme.primary,
                        label: 'الصلوات الخمس',
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final d in days.reversed)
                        _MonthCell(
                          date: d,
                          count: user.recordForDate(d).completedObligatoryCount,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            const CalmSectionTitle('التسبيح'),
            const SizedBox(height: 10),
            FutureBuilder<Map<String, int>>(
              future: TasbihDailyStore.load(),
              builder: (context, snapshot) {
                final data = snapshot.data ?? const <String, int>{};
                return _ResponsiveStatGrid(
                  stats: [
                    CalmStat(
                        value: '${TasbihDailyStore.sumLastDays(data, 1)}',
                        label: 'تسبيح اليوم'),
                    CalmStat(
                        value: '${TasbihDailyStore.sumLastDays(data, 7)}',
                        label: 'آخر 7 أيام'),
                    CalmStat(
                        value: '${TasbihDailyStore.sumLastDays(data, 30)}',
                        label: 'آخر 30 يومًا'),
                  ],
                );
              },
            ),
            const SizedBox(height: 22),
            const CalmSectionTitle('كل صلاة خلال 30 يومًا'),
            const SizedBox(height: 10),
            CalmCard(
              child: Column(
                children: [
                  for (final entry in _names.entries)
                    _PrayerRow(
                      name: entry.value,
                      done: perPrayer[entry.key] ?? 0,
                      total: days.length,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'تعتمد الأرقام على ما سجّلته في سجل الصلاة على هذا الجهاز.',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }

  static String _dayLabel(DateTime d, DateTime today) {
    if (d.year == today.year && d.month == today.month && d.day == today.day) {
      return 'اليوم';
    }
    const weekdays = [
      'الاثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
    ];
    return weekdays[d.weekday - 1];
  }
}

class _ResponsiveStatGrid extends StatelessWidget {
  final List<Widget> stats;

  const _ResponsiveStatGrid({required this.stats});

  @override
  Widget build(BuildContext context) {
    const gap = 14.0;
    final textScaler = MediaQuery.textScalerOf(context);
    final textScale = textScaler.scale(16) / 16;

    return LayoutBuilder(
      builder: (context, constraints) {
        // A larger text scale needs a wider slot for Arabic labels. The grid
        // therefore naturally moves from three columns to two or one instead
        // of squeezing or clipping the same CalmStat content.
        final minimumItemWidth = 142 * textScale;
        var columns =
            ((constraints.maxWidth + gap) / (minimumItemWidth + gap)).floor();
        columns = columns.clamp(1, 3).toInt();
        final itemWidth =
            (constraints.maxWidth - (columns - 1) * gap) / columns;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final stat in stats) SizedBox(width: itemWidth, child: stat),
          ],
        );
      },
    );
  }
}

class _DayBar extends StatelessWidget {
  final String label;
  final int count;
  const _DayBar({required this.label, required this.count});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(width: 72, child: Text(label)),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: count / 5,
                minHeight: 12,
                backgroundColor: scheme.primary.withOpacity(.12),
                color: scheme.primary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(width: 32, child: Text('$count/5')),
        ],
      ),
    );
  }
}

class _PrayerRow extends StatelessWidget {
  final String name;
  final int done;
  final int total;
  const _PrayerRow(
      {required this.name, required this.done, required this.total});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(width: 72, child: Text(name)),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: total == 0 ? 0 : done / total,
                minHeight: 12,
                backgroundColor: scheme.primary.withOpacity(.12),
                color: scheme.primary,
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(width: 48, child: Text('$done/$total')),
        ],
      ),
    );
  }
}

class _HeatmapLegendItem extends StatelessWidget {
  final Color color;
  final String label;

  const _HeatmapLegendItem({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: theme.colorScheme.outlineVariant),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _MonthCell extends StatelessWidget {
  final DateTime date;
  final int count;
  const _MonthCell({required this.date, required this.count});

  static String _formatFullDate(DateTime date) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day/$month/${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final opacity = count == 0 ? .08 : .2 + (count / 5) * .8;
    return Tooltip(
      message: 'التاريخ: ${_formatFullDate(date)}\nالمكتمل: $count من 5 صلوات',
      child: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: scheme.primary.withOpacity(opacity),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text('${date.day}',
            style: TextStyle(
                fontSize: 12,
                color: count >= 3 ? scheme.onPrimary : scheme.onSurface)),
      ),
    );
  }
}
