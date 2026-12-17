import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/app_database.dart';
import '../../core/db/db_providers.dart';
import '../onboarding/onboarding_providers.dart';

/// Standard cup/glass volume in milliliters.
const int waterGlassMl = 250;

/// Default daily hydration target (8 glasses = 2.000 ml).
const int defaultWaterTargetMl = 2000;

/// Valid bounds for a user's custom daily hydration target.
const int minWaterTargetMl = 500;
const int maxWaterTargetMl = 6000;

/// Upper bound for logged water per day to keep numbers sensible.
const int maxWaterIntakeMl = 10000;

/// Meta key prefix for user-scoped preferences/logs cleared on sign-out.
String waterIntakeMetaKey(String userId, String day) =>
    'user:$userId:water:$day';

String waterTargetMetaKey(String userId) => 'user:$userId:water_target_ml';

/// Daily hydration snapshot for one user and calendar day.
class WaterDayState {
  const WaterDayState({
    required this.intakeMl,
    required this.targetMl,
  });

  static const WaterDayState empty = WaterDayState(
    intakeMl: 0,
    targetMl: defaultWaterTargetMl,
  );

  final int intakeMl;
  final int targetMl;

  double get fraction =>
      targetMl <= 0 ? 0.0 : (intakeMl / targetMl).clamp(0.0, 1.0).toDouble();

  double get glasses => intakeMl / waterGlassMl;

  double get targetGlasses => targetMl / waterGlassMl;

  bool get isGoalMet => targetMl > 0 && intakeMl >= targetMl;
}

/// Broadcasts a new revision whenever the local `meta` table changes.
///
/// Uses `db.tableUpdates` (same deadlock-free pattern as
/// `entryTableUpdatesProvider`) so widget tests dispose cleanly.
final metaTableUpdatesProvider = StreamProvider.autoDispose<int>((ref) {
  final db = ref.watch(appDatabaseProvider);
  var revision = 0;
  return db
      .tableUpdates(
        TableUpdateQuery.onAllTables(
          <ResultSetImplementation<dynamic, dynamic>>[db.meta],
        ),
      )
      .map((_) => ++revision);
});

/// Reactive daily water intake + target for one `yyyy-MM-dd` day.
final waterDayProvider = FutureProvider.autoDispose
    .family<WaterDayState, String>((ref, day) async {
      final userId = ref.watch(currentUserIdProvider);
      if (userId == null) return WaterDayState.empty;

      ref.watch(metaTableUpdatesProvider);
      final db = ref.watch(appDatabaseProvider);
      final rawIntake = await db.syncDao.getMeta(
        waterIntakeMetaKey(userId, day),
      );
      final rawTarget = await db.syncDao.getMeta(waterTargetMetaKey(userId));

      final intake = (int.tryParse(rawIntake ?? '') ?? 0).clamp(
        0,
        maxWaterIntakeMl,
      );
      final parsedTarget = int.tryParse(rawTarget ?? '');
      final target =
          (parsedTarget != null &&
              parsedTarget >= minWaterTargetMl &&
              parsedTarget <= maxWaterTargetMl)
          ? parsedTarget
          : defaultWaterTargetMl;

      return WaterDayState(intakeMl: intake, targetMl: target);
    });

/// Local persistence actions for water tracking.
class WaterRepository {
  const WaterRepository(this._db);

  final AppDatabase _db;

  Future<int> adjustIntake({
    required String userId,
    required String day,
    required int deltaMl,
  }) async {
    final key = waterIntakeMetaKey(userId, day);
    final raw = await _db.syncDao.getMeta(key);
    final current = int.tryParse(raw ?? '') ?? 0;
    final next = (current + deltaMl).clamp(0, maxWaterIntakeMl);
    await _db.syncDao.setMeta(key, '$next');
    return next;
  }

  Future<int> setIntakeMl({
    required String userId,
    required String day,
    required int intakeMl,
  }) async {
    final clamped = intakeMl.clamp(0, maxWaterIntakeMl);
    await _db.syncDao.setMeta(waterIntakeMetaKey(userId, day), '$clamped');
    return clamped;
  }

  Future<int> setTargetMl({
    required String userId,
    required int targetMl,
  }) async {
    final clamped = targetMl.clamp(minWaterTargetMl, maxWaterTargetMl);
    await _db.syncDao.setMeta(waterTargetMetaKey(userId), '$clamped');
    return clamped;
  }
}

final waterRepositoryProvider = Provider<WaterRepository>((ref) {
  return WaterRepository(ref.watch(appDatabaseProvider));
});
