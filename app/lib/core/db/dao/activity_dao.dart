import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../app_database.dart';
import '../db_dates.dart';
import '../tables.dart';
import '../../../features/activity/activity_met.dart';

part 'activity_dao.g.dart';

/// Physical activity logs (`public.activities`).
@DriftAccessor(tables: [Activities])
class ActivityDao extends DatabaseAccessor<AppDatabase>
    with _$ActivityDaoMixin {
  ActivityDao(super.db);

  static const Uuid _uuid = Uuid();

  /// Logs an activity and stores its estimated burned calories.
  Future<Activity> addActivity({
    required String userId,
    required String activityName,
    required double met,
    required int durationMin,
    required double weightKg,
    required DateTime loggedDate,
    String? id,
  }) async {
    final now = DateTime.now().toUtc();
    final rowId = id ?? _uuid.v7();
    final kcal = roundCaloriesBurned(
      met: met,
      weightKg: weightKg,
      durationMin: durationMin,
    );
    await into(activities).insert(
      ActivitiesCompanion.insert(
        id: rowId,
        userId: userId,
        activityName: activityName,
        met: met,
        durationMin: durationMin,
        weightKg: weightKg,
        kcalBurned: kcal,
        loggedDate: dayKey(loggedDate),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
    return activityById(rowId);
  }

  Future<Activity> activityById(String id) {
    return (select(activities)..where((row) => row.id.equals(id))).getSingle();
  }

  Future<Activity?> activityByIdOrNull(String id) {
    return (select(
      activities,
    )..where((row) => row.id.equals(id))).getSingleOrNull();
  }

  /// Live activities of [userId] on [loggedDate], oldest first.
  Future<List<Activity>> activitiesForDate(
    String userId,
    DateTime loggedDate,
  ) {
    return (select(activities)
          ..where(
            (row) =>
                row.userId.equals(userId) &
                row.loggedDate.equals(dayKey(loggedDate)) &
                row.deletedAt.isNull(),
          )
          ..orderBy([
            (row) => OrderingTerm.asc(row.createdAt),
            (row) => OrderingTerm.asc(row.id),
          ]))
        .get();
  }

  /// Soft deletes [id]. Returns `false` when already deleted or unknown.
  Future<bool> softDeleteActivity(String id) async {
    final now = DateTime.now().toUtc();
    final affected =
        await (update(
          activities,
        )..where((row) => row.id.equals(id) & row.deletedAt.isNull())).write(
          ActivitiesCompanion(deletedAt: Value(now), updatedAt: Value(now)),
        );
    return affected > 0;
  }
}
