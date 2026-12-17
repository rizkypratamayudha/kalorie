import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/app_database.dart';
import '../../core/db/db_providers.dart';
import '../onboarding/onboarding_providers.dart';
import '../water/water_providers.dart';
import 'weight_trend.dart';

/// User-scoped meta key storing the user's target weight in kg (cleared on
/// sign-out via the `user:` prefix in `clearLocalUserData`).
String weightGoalMetaKey(String userId) => 'user:$userId:weight_goal_kg';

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

/// Target weight (kg) saved locally for the signed-in user, or `null` if unset.
final weightGoalProvider = FutureProvider.autoDispose<double?>((ref) async {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) return null;

  ref.watch(metaTableUpdatesProvider);
  final db = ref.watch(appDatabaseProvider);
  final raw = await db.syncDao.getMeta(weightGoalMetaKey(userId));
  if (raw == null) return null;
  final parsed = double.tryParse(raw);
  if (parsed == null || !parsed.isFinite || parsed < 20 || parsed > 400) {
    return null;
  }
  return parsed;
});

/// Local persistence for the user's target body weight.
class WeightGoalRepository {
  const WeightGoalRepository(this._db);

  final AppDatabase _db;

  Future<void> setGoalKg({required String userId, required double kg}) {
    return _db.syncDao.setMeta(
      weightGoalMetaKey(userId),
      kg.toStringAsFixed(1),
    );
  }

  Future<void> clearGoal({required String userId}) {
    return _db.syncDao.removeMeta(weightGoalMetaKey(userId));
  }
}

final weightGoalRepositoryProvider = Provider<WeightGoalRepository>((ref) {
  return WeightGoalRepository(ref.watch(appDatabaseProvider));
});
