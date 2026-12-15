import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/app_database.dart';
import '../../core/db/db_dates.dart';
import '../../core/db/db_providers.dart';
import '../../core/nutrition/nutrition.dart';
import '../onboarding/onboarding_providers.dart';
import '../weight/weight_providers.dart';

/// Emits a new revision whenever the `activities` table changes.
final activityTableUpdatesProvider = StreamProvider.autoDispose<int>((ref) {
  final db = ref.watch(appDatabaseProvider);
  var revision = 0;
  return db
      .tableUpdates(
        TableUpdateQuery.onAllTables(
          <ResultSetImplementation<dynamic, dynamic>>[db.activities],
        ),
      )
      .map((_) => ++revision);
});

/// Live activities of the current user for one `yyyy-MM-dd` day, oldest first.
final dayActivitiesProvider = FutureProvider.autoDispose
    .family<List<Activity>, String>((ref, day) async {
      final userId = ref.watch(currentUserIdProvider);
      if (userId == null) return const <Activity>[];

      final db = ref.watch(appDatabaseProvider);
      ref.watch(activityTableUpdatesProvider);

      return (db.select(db.activities)
            ..where(
              (row) =>
                  row.userId.equals(userId) &
                  row.loggedDate.equals(day) &
                  row.deletedAt.isNull(),
            )
            ..orderBy([
              (row) => OrderingTerm.asc(row.createdAt),
              (row) => OrderingTerm.asc(row.id),
            ]))
          .get();
    });

/// The latest logged body weight of the current user, or `null` when none.
final latestWeightKgProvider = FutureProvider.autoDispose<double?>((
  ref,
) async {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) return null;

  final db = ref.watch(appDatabaseProvider);
  ref.watch(weightTableUpdatesProvider);
  final latest = await db.weightDao.latestWeight(userId);
  return latest?.weightKg;
});

/// Estimated energy expenditure for one day.
class CaloriesOutSummary {
  const CaloriesOutSummary({
    this.bmr,
    this.tdee,
    required this.activityKcal,
    required this.activityCount,
  });

  static const CaloriesOutSummary empty = CaloriesOutSummary(
    activityKcal: 0,
    activityCount: 0,
  );

  /// Mifflin-St Jeor basal metabolic rate, or `null` when profile/weight is
  /// missing.
  final double? bmr;

  /// BMR × profile activity factor, or `null` when BMR is unavailable.
  final double? tdee;

  /// Sum of logged activity burn for the day.
  final double activityKcal;

  final int activityCount;

  bool get hasTdee => tdee != null;

  /// Total estimated calories out = TDEE + logged activities, or `null` when
  /// TDEE is unavailable (logged activity calories are still in
  /// [activityKcal]).
  double? get totalOutKcal => tdee == null ? null : tdee! + activityKcal;
}

/// TDEE from the profile + latest weight, plus logged activity calories for
/// [day] (a `yyyy-MM-dd` key). Re-queries when profile, weight or activities
/// change.
final caloriesOutProvider = FutureProvider.autoDispose
    .family<CaloriesOutSummary, String>((ref, day) async {
      final userId = ref.watch(currentUserIdProvider);
      if (userId == null) return CaloriesOutSummary.empty;

      final profile = ref.watch(profileProvider).value;
      final activities = ref.watch(dayActivitiesProvider(day)).value;
      ref.watch(activityTableUpdatesProvider);
      ref.watch(weightTableUpdatesProvider);

      final activityKcal = (activities ?? const <Activity>[]).fold<double>(
        0,
        (sum, activity) => sum + activity.kcalBurned,
      );
      final activityCount = activities?.length ?? 0;

      double? bmr;
      double? tdee;
      if (profile != null) {
        final db = ref.watch(appDatabaseProvider);
        final latestWeight = await db.weightDao.latestWeight(userId);
        if (latestWeight != null) {
          final age = ageFromBirthDate(
            parseDayKey(profile.birthDate),
          ).clamp(NutritionBounds.minAge, NutritionBounds.maxAge);
          bmr = bmrMifflinStJeor(
            sex: profile.sex,
            weightKg: latestWeight.weightKg,
            heightCm: profile.heightCm.toDouble(),
            age: age,
          );
          tdee = bmr * activityFactor(profile.activityLevel);
        }
      }

      return CaloriesOutSummary(
        bmr: bmr,
        tdee: tdee,
        activityKcal: activityKcal,
        activityCount: activityCount,
      );
    });
