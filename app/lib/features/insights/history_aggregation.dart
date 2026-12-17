import 'dart:math' as math;

import '../../core/db/app_database.dart';
import '../../core/db/dao/entry_dao.dart';
import '../../core/db/db_dates.dart';

/// Time ranges offered on the Riwayat screen.
enum InsightsRange {
  week(days: 7, label: '7 hari'),
  month(days: 30, label: '30 hari');

  const InsightsRange({required this.days, required this.label});

  /// Number of local calendar days in the range, including today.
  final int days;

  /// Indonesian label shown on the range selector.
  final String label;
}

/// Aggregated intake of one local calendar day inside a history range.
class DayIntake {
  const DayIntake({required this.date, required this.totals});

  /// Local midnight of the day.
  final DateTime date;

  /// Totals of the live entries logged on [date].
  final DailyTotals totals;

  /// Whether at least one entry was logged on [date].
  ///
  /// Days without data are kept in [HistorySummary.days] as empty slots so the
  /// chart leaves a gap instead of plotting a misleading zero.
  bool get hasData => totals.entryCount > 0;
}

/// Scale of the calorie bar chart: the y-axis maximum and grid interval.
class HistoryChartScale {
  const HistoryChartScale({required this.maxY, required this.interval});

  final double maxY;
  final double interval;
}

/// Y-axis scale for the calorie chart.
///
/// [maxY] is always at least [highest] (the largest daily value or the
/// target) and is rounded up to a "nice" number whose half is also clean, so
/// the halfway grid label reads well. Never zero or negative.
HistoryChartScale historyChartScale(double highest) {
  if (highest <= 0) {
    return const HistoryChartScale(maxY: 1000, interval: 500);
  }

  const factors = <double>[1, 1.2, 1.6, 2, 2.4, 3, 4, 5, 6, 8, 10];
  final padded = highest * 1.05;
  final magnitude = math
      .pow(10, (math.log(padded) / math.ln10).floor())
      .toDouble();
  final normalized = padded / magnitude;

  var nice = factors.last;
  for (final factor in factors) {
    if (normalized <= factor) {
      nice = factor;
      break;
    }
  }

  final maxY = nice * magnitude;
  return HistoryChartScale(maxY: maxY, interval: maxY / 2);
}

/// Aggregated contribution of one food name across a [HistorySummary] range.
class TopFoodContributor {
  const TopFoodContributor({
    required this.name,
    required this.count,
    required this.totalKcal,
    required this.totalProtein,
  });

  final String name;
  final int count;
  final double totalKcal;
  final double totalProtein;
}

/// Aggregation of the diary entries of one [InsightsRange], ending on today.
///
/// Days without entries are kept in [days] with empty totals and
/// [DayIntake.hasData] `false` so the chart can leave a slot empty. Averages
/// and totals only consider days that actually have data: an unlogged day
/// never drags the average towards zero.
class HistorySummary {
  const HistorySummary({
    required this.range,
    required this.days,
    required this.targetKcal,
    required this.targetProtein,
    required this.targetCarb,
    required this.targetFat,
    this.topByKcal = const <TopFoodContributor>[],
    this.topByProtein = const <TopFoodContributor>[],
  });

  final InsightsRange range;

  /// One entry per day of the range, oldest first, ending with today.
  final List<DayIntake> days;

  final double targetKcal;
  final double targetProtein;
  final double targetCarb;
  final double targetFat;

  /// Up to five foods contributing the most calories in the range.
  final List<TopFoodContributor> topByKcal;

  /// Up to five foods contributing the most protein in the range.
  final List<TopFoodContributor> topByProtein;

  /// Number of logged days within 105% of [targetKcal] (or all logged days
  /// when no calorie target is set).
  int get onTargetDayCount {
    if (targetKcal <= 0) return loggedDayCount;
    var count = 0;
    for (final day in days) {
      if (day.hasData && day.totals.kcal <= targetKcal * 1.05) {
        count++;
      }
    }
    return count;
  }

  /// Days that have at least one logged entry, oldest first.
  List<DayIntake> get loggedDays => <DayIntake>[
    for (final day in days)
      if (day.hasData) day,
  ];

  /// Number of days with at least one entry.
  int get loggedDayCount => loggedDays.length;

  bool get hasData => loggedDayCount > 0;

  bool get isEmpty => !hasData;

  double get totalKcal => _sum((totals) => totals.kcal);
  double get totalProtein => _sum((totals) => totals.protein);
  double get totalCarb => _sum((totals) => totals.carb);
  double get totalFat => _sum((totals) => totals.fat);

  /// Average daily calories over the days that have data.
  double get averageKcal => hasData ? totalKcal / loggedDayCount : 0;

  /// Average daily protein (g) over the days that have data.
  double get averageProtein => hasData ? totalProtein / loggedDayCount : 0;

  /// Average daily carbs (g) over the days that have data.
  double get averageCarb => hasData ? totalCarb / loggedDayCount : 0;

  /// Average daily fat (g) over the days that have data.
  double get averageFat => hasData ? totalFat / loggedDayCount : 0;

  /// Largest single-day calorie total inside the range (0 when empty).
  double get maxDayKcal {
    var highest = 0.0;
    for (final day in days) {
      if (day.hasData && day.totals.kcal > highest) {
        highest = day.totals.kcal;
      }
    }
    return highest;
  }

  /// Highest value the y-axis must show: the biggest day or the target line.
  double get highestKcal => math.max(maxDayKcal, targetKcal);

  /// Y-axis scale for the calorie chart, always large enough for the target.
  HistoryChartScale get chartScale => historyChartScale(highestKcal);

  double _sum(double Function(DailyTotals totals) pick) {
    var sum = 0.0;
    for (final day in days) {
      if (day.hasData) {
        sum += pick(day.totals);
      }
    }
    return sum;
  }
}

/// Aggregates [entries] into a [HistorySummary] for [range], ending on the
/// local calendar day of [today].
///
/// Only live (not soft deleted) entries whose `logged_date` falls inside the
/// range are counted; everything else is ignored. Multiple entries of the same
/// day are summed together.
HistorySummary aggregateHistory({
  required Iterable<Entry> entries,
  required DateTime today,
  required InsightsRange range,
  double targetKcal = 0,
  double targetProtein = 0,
  double targetCarb = 0,
  double targetFat = 0,
}) {
  final end = dayOnly(today);
  final start = DateTime(end.year, end.month, end.day - (range.days - 1));

  final indexByDay = <String, int>{};
  final dates = <DateTime>[];
  for (var i = 0; i < range.days; i++) {
    final date = DateTime(start.year, start.month, start.day + i);
    dates.add(date);
    indexByDay[dayKey(date)] = i;
  }

  final kcal = List<double>.filled(range.days, 0);
  final protein = List<double>.filled(range.days, 0);
  final carb = List<double>.filled(range.days, 0);
  final fat = List<double>.filled(range.days, 0);
  final counts = List<int>.filled(range.days, 0);
  final foodAgg = <String, _FoodAccum>{};

  for (final entry in entries) {
    if (entry.deletedAt != null) continue;
    final index = indexByDay[entry.loggedDate];
    if (index == null) continue;
    kcal[index] += entry.kcal;
    protein[index] += entry.protein;
    carb[index] += entry.carb;
    fat[index] += entry.fat;
    counts[index] += 1;

    final displayName = entry.nameSnapshot.trim();
    if (displayName.isNotEmpty) {
      final norm = displayName.toLowerCase();
      final acc = foodAgg.putIfAbsent(norm, () => _FoodAccum(displayName));
      acc.count += 1;
      acc.kcal += entry.kcal;
      acc.protein += entry.protein;
    }
  }

  final contributors = <TopFoodContributor>[
    for (final acc in foodAgg.values)
      TopFoodContributor(
        name: acc.name,
        count: acc.count,
        totalKcal: acc.kcal,
        totalProtein: acc.protein,
      ),
  ];

  final byKcal = <TopFoodContributor>[
    for (final item in contributors)
      if (item.totalKcal > 0) item,
  ]..sort((a, b) {
      final cmp = b.totalKcal.compareTo(a.totalKcal);
      return cmp != 0 ? cmp : a.name.compareTo(b.name);
    });

  final byProtein = <TopFoodContributor>[
    for (final item in contributors)
      if (item.totalProtein > 0) item,
  ]..sort((a, b) {
      final cmp = b.totalProtein.compareTo(a.totalProtein);
      return cmp != 0 ? cmp : a.name.compareTo(b.name);
    });

  return HistorySummary(
    range: range,
    days: <DayIntake>[
      for (var i = 0; i < range.days; i++)
        DayIntake(
          date: dates[i],
          totals: DailyTotals(
            kcal: kcal[i],
            protein: protein[i],
            carb: carb[i],
            fat: fat[i],
            entryCount: counts[i],
          ),
        ),
    ],
    targetKcal: targetKcal,
    targetProtein: targetProtein,
    targetCarb: targetCarb,
    targetFat: targetFat,
    topByKcal: List<TopFoodContributor>.unmodifiable(byKcal.take(5)),
    topByProtein: List<TopFoodContributor>.unmodifiable(byProtein.take(5)),
  );
}

class _FoodAccum {
  _FoodAccum(this.name);

  final String name;
  int count = 0;
  double kcal = 0;
  double protein = 0;
}
