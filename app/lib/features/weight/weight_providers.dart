import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/db_providers.dart';
import '../onboarding/onboarding_providers.dart';
import 'weight_trend.dart';

/// Emits a new revision number whenever the `weight_logs` table changes (local
/// write or sync pull).
///
/// Same pattern as `entryTableUpdatesProvider`: Drift's `tableUpdates()` is a
/// plain broadcast stream, so detaching is synchronous and distinct integers
/// make Riverpod see every update.
final weightTableUpdatesProvider = StreamProvider.autoDispose<int>((ref) {
  final db = ref.watch(appDatabaseProvider);
  var revision = 0;
  return db
      .tableUpdates(
        TableUpdateQuery.onAllTables(
          <ResultSetImplementation<dynamic, dynamic>>[db.weightLogs],
        ),
      )
      .map((_) => ++revision);
});

/// Live weight logs of the current user as a [WeightTrend].
///
/// Re-queried whenever `weight_logs` changes, so a saved log (or a sync pull)
/// updates the latest value, delta, chart and history list automatically.
final weightTrendProvider = FutureProvider.autoDispose<WeightTrend>((ref) async {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) return WeightTrend.empty;

  ref.watch(weightTableUpdatesProvider);
  final db = ref.watch(appDatabaseProvider);
  final logs = await (db.select(db.weightLogs)
        ..where((row) => row.userId.equals(userId) & row.deletedAt.isNull())
        ..orderBy([(row) => OrderingTerm.asc(row.loggedDate)]))
      .get();
  return WeightTrend.fromLogs(logs);
});
