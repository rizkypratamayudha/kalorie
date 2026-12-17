import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/app_database.dart';
import '../../core/db/db_dates.dart';
import '../../core/db/db_providers.dart';
import '../../core/db/enums.dart';
import '../onboarding/onboarding_providers.dart';
import 'diary_activity.dart';

/// Standard adult daily dietary fiber reference (AKG Kemenkes / WHO).
const double recommendedDailyFiberG = 25.0;

/// Emits a new revision number whenever the `entries` table changes (local
/// write or sync pull).
///
/// Built on Drift's `tableUpdates()` instead of `select(...).watch()` on
/// purpose: Drift's cached query streams schedule a zero-delay timer when the
/// last listener detaches, which deadlocks widget tests that dispose the
/// provider container and `await db.close()` inside fake async. `tableUpdates`
/// is a plain broadcast stream, so cancelling it is synchronous.
///
/// The stream emits distinct integers rather than `void` because Riverpod
/// compares `AsyncData` values by equality; consecutive `AsyncData(null)`
/// values would not notify dependents.
final entryTableUpdatesProvider = StreamProvider.autoDispose<int>((ref) {
  final db = ref.watch(appDatabaseProvider);
  var revision = 0;
  return db
      .tableUpdates(
        TableUpdateQuery.onAllTables(
          <ResultSetImplementation<dynamic, dynamic>>[db.entries],
        ),
      )
      .map((_) => ++revision);
});

/// Live (not soft deleted) entries of the current user for one `yyyy-MM-dd`
/// day, oldest first. Re-queried whenever the `entries` table changes, so the
/// dashboard updates automatically after local writes and sync pulls.
final dayEntriesProvider = FutureProvider.autoDispose
    .family<List<Entry>, String>((ref, day) async {
      final userId = ref.watch(currentUserIdProvider);
      if (userId == null) return const <Entry>[];

      final db = ref.watch(appDatabaseProvider);
      ref.watch(entryTableUpdatesProvider);

      final query = db.select(db.entries)
        ..where(
          (row) =>
              row.userId.equals(userId) &
              row.loggedDate.equals(day) &
              row.deletedAt.isNull(),
        )
        ..orderBy([
          (row) => OrderingTerm.asc(row.createdAt),
          (row) => OrderingTerm.asc(row.id),
        ]);
      return query.get();
    });

/// Streak and rolling seven-day summary for the current user, relative to
/// [today]. Re-queried whenever the `entries` table changes.
///
/// One local range query covers [diaryActivityLookbackDays] calendar days
/// ending today (weekly window = last 7 of those days). The streak therefore
/// caps at 60 days; see [diaryActivityLookbackDays].
final diaryActivityProvider = FutureProvider.autoDispose
    .family<DiaryActivity, DateTime>((ref, today) async {
      final userId = ref.watch(currentUserIdProvider);
      if (userId == null) return DiaryActivity.empty;

      final db = ref.watch(appDatabaseProvider);
      ref.watch(entryTableUpdatesProvider);

      final day = dayOnly(today);
      final targetKcal = (ref.watch(profileProvider).value?.targetKcal ?? 0)
          .toDouble();
      final from = DateTime(
        day.year,
        day.month,
        day.day - (diaryActivityLookbackDays - 1),
      );
      final entries = await db.entryDao.entriesInRange(
        userId: userId,
        from: from,
        to: day,
      );
      return computeDiaryActivity(
        entries: entries,
        today: day,
        targetKcal: targetKcal,
      );
    });

/// Estimated total dietary fiber (grams) for one `yyyy-MM-dd` day, derived by
/// joining live entries against `foods_global.fiber_100g` and
/// `foods_user.fiber_100g`. Entries without a linked food or without fiber
/// data contribute 0 g.
final dayFiberProvider = FutureProvider.autoDispose.family<double, String>((
  ref,
  day,
) async {
  final entries = await ref.watch(dayEntriesProvider(day).future);
  if (entries.isEmpty) return 0.0;

  final globalIds = <String>{};
  final userIds = <String>{};
  for (final entry in entries) {
    final foodId = entry.foodId;
    if (foodId == null || entry.qtyG <= 0) continue;
    if (entry.foodType == FoodType.global) {
      globalIds.add(foodId);
    } else {
      userIds.add(foodId);
    }
  }
  if (globalIds.isEmpty && userIds.isEmpty) return 0.0;

  final db = ref.watch(appDatabaseProvider);
  final fiberByGlobal = <String, double>{};
  if (globalIds.isNotEmpty) {
    final rows = await (db.select(
      db.foodsGlobal,
    )..where((row) => row.id.isIn(globalIds.toList()))).get();
    for (final row in rows) {
      if (row.fiber_100g != null) {
        fiberByGlobal[row.id] = row.fiber_100g!;
      }
    }
  }

  final fiberByUser = <String, double>{};
  if (userIds.isNotEmpty) {
    final rows = await (db.select(
      db.foodsUser,
    )..where((row) => row.id.isIn(userIds.toList()))).get();
    for (final row in rows) {
      if (row.fiber_100g != null) {
        fiberByUser[row.id] = row.fiber_100g!;
      }
    }
  }

  var total = 0.0;
  for (final entry in entries) {
    final foodId = entry.foodId;
    if (foodId == null || entry.qtyG <= 0) continue;
    final per100 = entry.foodType == FoodType.global
        ? fiberByGlobal[foodId]
        : fiberByUser[foodId];
    if (per100 != null && per100 > 0) {
      total += per100 * entry.qtyG / 100;
    }
  }
  return total;
});
