import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/app_database.dart';
import '../../core/db/db_dates.dart';
import '../../core/db/db_providers.dart';
import '../onboarding/onboarding_providers.dart';
import 'history_aggregation.dart';

/// Emits a new revision number whenever the `entries` table changes (local
/// write or sync pull).
///
/// Uses Drift's `tableUpdates()` (a plain broadcast stream) instead of cached
/// `select(...).watch()` streams for the same reason as
/// `entryTableUpdatesProvider` in `diary_providers.dart`: detaching the last
/// listener is synchronous and never deadlocks tests that close the database
/// inside fake async. Distinct integers make Riverpod see every update.
final insightsTableUpdatesProvider = StreamProvider.autoDispose<int>((ref) {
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

/// Calorie and macro aggregation for [range], ending on today's local date.
///
/// Reads the current user's entries with a single range query
/// (`entriesInRange`) and aggregates them in Dart ([aggregateHistory]).
/// Re-runs whenever the entries table changes, so local writes and sync pulls
/// both refresh the screen. Targets come from the current profile, and the
/// averages ignore days without entries.
final historySummaryProvider = FutureProvider.autoDispose
    .family<HistorySummary, InsightsRange>((ref, range) async {
      final userId = ref.watch(currentUserIdProvider);
      final today = dayOnly(DateTime.now());
      if (userId == null) {
        return aggregateHistory(
          entries: const <Entry>[],
          today: today,
          range: range,
        );
      }

      // Watched before any await so the subscription is tied to this build.
      ref.watch(insightsTableUpdatesProvider);
      final db = ref.watch(appDatabaseProvider);
      final profile = await ref.watch(profileProvider.future);

      final from = DateTime(
        today.year,
        today.month,
        today.day - (range.days - 1),
      );
      final entries = await db.entryDao.entriesInRange(
        userId: userId,
        from: from,
        to: today,
      );

      return aggregateHistory(
        entries: entries,
        today: today,
        range: range,
        targetKcal: (profile?.targetKcal ?? 0).toDouble(),
        targetProtein: (profile?.proteinG ?? 0).toDouble(),
        targetCarb: (profile?.carbG ?? 0).toDouble(),
        targetFat: (profile?.fatG ?? 0).toDouble(),
      );
    });
