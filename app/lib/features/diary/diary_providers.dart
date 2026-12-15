import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/app_database.dart';
import '../../core/db/db_dates.dart';
import '../../core/db/db_providers.dart';
import '../onboarding/onboarding_providers.dart';
import 'diary_activity.dart';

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
