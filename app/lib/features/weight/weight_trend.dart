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

  /// Projects progress and estimated arrival date toward [goalKg].
  ///
  /// Returns `null` when there are no weight logs yet. When at least two logs
  /// span ≥ 3 days within the last 30 days, the actual weekly rate is used;
  /// otherwise [plannedRateKgPerWeek] (a positive magnitude from the user's
  /// profile) is used as a fallback estimate.
  WeightGoalProjection? projectGoal({
    required double goalKg,
    double? plannedRateKgPerWeek,
  }) {
    final current = latest;
    final start = oldest;
    if (current == null || start == null) return null;

    final remainingKg = goalKg - current.weightKg;
    final isReached = remainingKg.abs() < 0.2;

    double progress;
    if (isReached) {
      progress = 1.0;
    } else {
      final totalSpan = goalKg - start.weightKg;
      if (totalSpan.abs() < 0.2) {
        progress = 0.0;
      } else {
        final covered = current.weightKg - start.weightKg;
        progress = (covered / totalSpan).clamp(0.0, 1.0).toDouble();
      }
    }

    // Actual weekly rate from the 30-day window (requires >= 3 days span so
    // same-day / 1-day water fluctuations don't produce wild projections).
    double? actualWeeklyRate;
    if (points.length >= 2) {
      final windowStart = DateTime(
        current.date.year,
        current.date.month,
        current.date.day - 30,
      );
      WeightPoint? baseline;
      for (final point in points) {
        if (!point.date.isBefore(windowStart)) {
          baseline = point;
          break;
        }
      }
      if (baseline != null && !identical(baseline, current)) {
        final days = DateTime.utc(
          current.date.year,
          current.date.month,
          current.date.day,
        ).difference(
          DateTime.utc(
            baseline.date.year,
            baseline.date.month,
            baseline.date.day,
          ),
        ).inDays;
        if (days >= 3) {
          actualWeeklyRate = (current.weightKg - baseline.weightKg) / days * 7;
        }
      }
    }

    double? effectiveRate;
    var isActualRate = false;
    if (actualWeeklyRate != null) {
      effectiveRate = actualWeeklyRate;
      isActualRate = true;
    } else if (plannedRateKgPerWeek != null && plannedRateKgPerWeek > 0) {
      effectiveRate = remainingKg < 0
          ? -plannedRateKgPerWeek.abs()
          : plannedRateKgPerWeek.abs();
    }

    DateTime? estimatedDate;
    int? estimatedWeeks;
    if (!isReached && effectiveRate != null) {
      final movingTowardGoal = remainingKg * effectiveRate > 0;
      if (movingTowardGoal && effectiveRate.abs() >= 0.05) {
        final weeks = remainingKg.abs() / effectiveRate.abs();
        final days = (weeks * 7).ceil();
        if (days > 0 && days <= 730) {
          estimatedDate = DateTime(
            current.date.year,
            current.date.month,
            current.date.day + days,
          );
          estimatedWeeks = (days / 7).ceil();
        }
      }
    }

    return WeightGoalProjection(
      goalKg: goalKg,
      currentKg: current.weightKg,
      startKg: start.weightKg,
      remainingKg: remainingKg,
      progress: progress,
      isReached: isReached,
      weeklyRateKg: effectiveRate,
      isActualRate: isActualRate,
      estimatedDate: estimatedDate,
      estimatedWeeks: estimatedWeeks,
    );
  }
}

/// Progress and projected arrival date toward a user's target weight.
class WeightGoalProjection {
  const WeightGoalProjection({
    required this.goalKg,
    required this.currentKg,
    required this.startKg,
    required this.remainingKg,
    required this.progress,
    required this.isReached,
    required this.weeklyRateKg,
    required this.isActualRate,
    required this.estimatedDate,
    required this.estimatedWeeks,
  });

  final double goalKg;
  final double currentKg;
  final double startKg;

  /// `goalKg - currentKg` (negative = still need to lose, positive = gain).
  final double remainingKg;

  /// Completion fraction between `startKg` and `goalKg` in `[0, 1]`.
  final double progress;

  final bool isReached;

  /// Signed kg/week rate used for projection, or `null` when unavailable.
  final double? weeklyRateKg;

  /// `true` when [weeklyRateKg] comes from logged weights, `false` when it
  /// falls back to the profile's planned rate.
  final bool isActualRate;

  /// Estimated calendar date to reach [goalKg], or `null` when trend is flat,
  /// moving away, or beyond 2 years.
  final DateTime? estimatedDate;

  /// Whole weeks until [estimatedDate], or `null` when [estimatedDate] is null.
  final int? estimatedWeeks;
}
