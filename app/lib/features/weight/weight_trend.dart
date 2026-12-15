import '../../core/db/app_database.dart';
import '../../core/db/db_dates.dart';

/// One weight log enriched with its trailing 7-day moving average.
class WeightPoint {
  const WeightPoint({
    required this.date,
    required this.weightKg,
    required this.movingAverageKg,
  });

  /// Local midnight of the logged day.
  final DateTime date;

  /// Logged weight in kilograms.
  final double weightKg;

  /// Mean of the logs in the 7 calendar days ending on [date] (inclusive).
  final double movingAverageKg;
}

/// Weight history ordered oldest → newest, plus the 30-day change.
class WeightTrend {
  const WeightTrend._({required this.points, required this.delta30Days});

  static const WeightTrend empty = WeightTrend._(
    points: <WeightPoint>[],
    delta30Days: null,
  );

  /// Builds the trend from [logs].
  ///
  /// Soft deleted rows are ignored, rows are sorted by `logged_date` and
  /// duplicate days collapse to the last row (the schema already forbids
  /// duplicates, this is only defensive).
  ///
  /// The moving average of a day is the mean of the logged weights in the
  /// 7 calendar days ending on that day (the day itself plus the 6 before).
  /// Only days that have a log contribute; missing days are not zero-filled.
  ///
  /// [delta30Days] compares the latest log with the earliest log inside the
  /// 30 calendar days ending on the latest log's date. It is `null` when there
  /// are fewer than two logs in that window (a change over 30 days cannot be
  /// stated honestly).
  factory WeightTrend.fromLogs(Iterable<WeightLog> logs) {
    final byDay = <String, WeightLog>{};
    for (final log in logs) {
      if (log.deletedAt != null) continue;
      byDay[log.loggedDate] = log;
    }
    final ordered = byDay.values.toList()
      ..sort((a, b) => a.loggedDate.compareTo(b.loggedDate));

    final dates = <DateTime>[];
    final weights = <double>[];
    for (final log in ordered) {
      final DateTime date;
      try {
        date = parseDayKey(log.loggedDate);
      } on FormatException {
        continue;
      }
      dates.add(date);
      weights.add(log.weightKg);
    }

    final points = <WeightPoint>[];
    for (var i = 0; i < dates.length; i++) {
      final date = dates[i];
      final windowStart = DateTime(date.year, date.month, date.day - 6);
      var sum = 0.0;
      var count = 0;
      for (var j = i; j >= 0; j--) {
        if (dates[j].isBefore(windowStart)) break;
        sum += weights[j];
        count++;
      }
      points.add(
        WeightPoint(
          date: date,
          weightKg: weights[i],
          movingAverageKg: sum / count,
        ),
      );
    }

    double? delta30Days;
    if (points.length >= 2) {
      final latest = points.last;
      final windowStart = DateTime(
        latest.date.year,
        latest.date.month,
        latest.date.day - 30,
      );
      WeightPoint? baseline;
      for (final point in points) {
        if (!point.date.isBefore(windowStart)) {
          baseline = point;
          break;
        }
      }
      if (baseline != null && !identical(baseline, latest)) {
        delta30Days = latest.weightKg - baseline.weightKg;
      }
    }

    return WeightTrend._(
      points: List<WeightPoint>.unmodifiable(points),
      delta30Days: delta30Days,
    );
  }

  /// Logged points, oldest first.
  final List<WeightPoint> points;

  /// Change in kilograms between the latest log and the earliest log of the
  /// last 30 days (negative = weight went down), or `null` when unknown.
  final double? delta30Days;

  bool get isEmpty => points.isEmpty;

  bool get isNotEmpty => points.isNotEmpty;

  /// Most recent log, or `null` when there is none.
  WeightPoint? get latest => points.isEmpty ? null : points.last;

  /// Oldest log, or `null` when there is none.
  WeightPoint? get oldest => points.isEmpty ? null : points.first;

  /// The log of the calendar day of [day], or `null` when that day has none.
  WeightPoint? pointForDate(DateTime day) {
    final key = dayKey(day);
    for (final point in points) {
      if (dayKey(point.date) == key) return point;
    }
    return null;
  }
}
