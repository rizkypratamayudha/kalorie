import '../../core/db/app_database.dart';
import '../../core/db/db_dates.dart';

/// Maximum lookback window for the dashboard streak.
///
/// The provider fetches this many calendar days ending today in one local
/// range query, so the streak is capped at 60 days. A longer streak would need
/// a separate `SELECT DISTINCT logged_date` scan; 60 days covers the visible
/// habit window without adding a second query to every diary change.
const int diaryActivityLookbackDays = 60;

/// Number of calendar days in the rolling weekly summary window.
const int diaryWeeklyWindowDays = 7;

/// Rolling summary of the last seven calendar days ending today.
class WeeklySummary {
  const WeeklySummary({
    required this.daysLogged,
    required this.averageKcal,
    required this.averageTargetKcal,
    required this.totalEntries,
    required this.onTargetDays,
  });

  static const WeeklySummary empty = WeeklySummary(
    daysLogged: 0,
    averageKcal: 0,
    averageTargetKcal: 0,
    totalEntries: 0,
    onTargetDays: 0,
  );

  /// Distinct calendar days with at least one live entry in the window.
  final int daysLogged;

  /// Average kcal across [daysLogged] days (0 when [daysLogged] is 0).
  final double averageKcal;

  /// Weekly average target: the profile's daily `targetKcal`.
  final double averageTargetKcal;

  /// Live entries in the seven-day window.
  final int totalEntries;

  /// Logged days whose total kcal is at or below [averageTargetKcal].
  final int onTargetDays;

  bool get isEmpty => daysLogged == 0;

  bool get hasData => daysLogged > 0;
}

/// Streak plus weekly summary derived from the user's live entries.
class DiaryActivity {
  const DiaryActivity({
    required this.streak,
    required this.weekly,
    this.loggedDays = const <String>{},
  });

  static const DiaryActivity empty = DiaryActivity(
    streak: 0,
    weekly: WeeklySummary.empty,
  );

  /// Consecutive logged days ending today, or ending yesterday when today has
  /// no entries yet. 0 when neither today nor yesterday is logged.
  final int streak;

  final WeeklySummary weekly;

  /// `yyyy-MM-dd` keys inside the lookback window that have at least one live
  /// entry, used by the dashboard 7-day calendar strip.
  final Set<String> loggedDays;
}

/// Pure aggregation used by the diary activity provider.
///
/// [entries] should cover at least the last [diaryActivityLookbackDays] days
/// ending [today]; soft-deleted rows are ignored defensively even though the
/// range query already filters them out.
DiaryActivity computeDiaryActivity({
  required Iterable<Entry> entries,
  required DateTime today,
  required double targetKcal,
}) {
  final day = dayOnly(today);
  final todayKey = dayKey(day);
  final weekStartKey = dayKey(
    DateTime(day.year, day.month, day.day - (diaryWeeklyWindowDays - 1)),
  );

  final logged = <String>{};
  final kcalByDay = <String, double>{};
  var weeklyEntries = 0;

  for (final entry in entries) {
    if (entry.deletedAt != null) continue;
    logged.add(entry.loggedDate);
    kcalByDay.update(
      entry.loggedDate,
      (value) => value + entry.kcal,
      ifAbsent: () => entry.kcal,
    );
    if (entry.loggedDate.compareTo(weekStartKey) >= 0 &&
        entry.loggedDate.compareTo(todayKey) <= 0) {
      weeklyEntries++;
    }
  }

  var daysLogged = 0;
  var weeklyKcal = 0.0;
  var onTargetDays = 0;
  for (var offset = 0; offset < diaryWeeklyWindowDays; offset++) {
    final key = dayKey(DateTime(day.year, day.month, day.day - offset));
    if (!logged.contains(key)) continue;
    final kcal = kcalByDay[key] ?? 0;
    daysLogged++;
    weeklyKcal += kcal;
    if (targetKcal > 0 && kcal <= targetKcal) onTargetDays++;
  }

  final averageKcal = daysLogged == 0 ? 0.0 : weeklyKcal / daysLogged;

  // Do not break the streak before today is over: when today has no entries
  // yet, start counting from yesterday. A gap before that yields 0.
  var cursor = day;
  if (!logged.contains(todayKey)) {
    cursor = DateTime(day.year, day.month, day.day - 1);
  }
  var streak = 0;
  while (streak < diaryActivityLookbackDays) {
    if (!logged.contains(dayKey(cursor))) break;
    streak++;
    cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
  }

  return DiaryActivity(
    streak: streak,
    weekly: WeeklySummary(
      daysLogged: daysLogged,
      averageKcal: averageKcal,
      averageTargetKcal: targetKcal,
      totalEntries: weeklyEntries,
      onTargetDays: onTargetDays,
    ),
    loggedDays: Set<String>.unmodifiable(logged),
  );
}
