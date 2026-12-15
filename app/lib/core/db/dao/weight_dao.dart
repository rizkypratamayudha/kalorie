import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../app_database.dart';
import '../db_dates.dart';
import '../tables.dart';

part 'weight_dao.g.dart';

/// Body weight logs: at most one row per user and day (`UNIQUE(user_id,
/// logged_date)`).
@DriftAccessor(tables: [WeightLogs])
class WeightDao extends DatabaseAccessor<AppDatabase> with _$WeightDaoMixin {
  WeightDao(super.db);

  static const Uuid _uuid = Uuid();

  /// Stores [weightKg] for the day of [loggedDate], replacing an existing value.
  ///
  /// The row keeps its id when the day already exists, so the update maps to a
  /// single remote row instead of a new one.
  Future<WeightLog> upsertWeight({
    required String userId,
    required DateTime loggedDate,
    required double weightKg,
  }) {
    final key = dayKey(loggedDate);
    final now = DateTime.now().toUtc();

    return transaction(() async {
      final existingQuery = select(
        weightLogs,
      )..where((row) => row.userId.equals(userId) & row.loggedDate.equals(key));
      final existing = await existingQuery.getSingleOrNull();

      if (existing == null) {
        final id = _uuid.v7();
        await into(weightLogs).insert(
          WeightLogsCompanion.insert(
            id: id,
            userId: userId,
            weightKg: weightKg,
            loggedDate: key,
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
        return _byId(id);
      }

      final updateQuery = update(weightLogs)
        ..where((row) => row.id.equals(existing.id));
      await updateQuery.write(
        WeightLogsCompanion(
          weightKg: Value(weightKg),
          updatedAt: Value(now),
          deletedAt: const Value(null),
        ),
      );
      return _byId(existing.id);
    });
  }

  Future<WeightLog?> weightForDate(String userId, DateTime loggedDate) async {
    final query = select(weightLogs)
      ..where(
        (row) =>
            row.userId.equals(userId) &
            row.loggedDate.equals(dayKey(loggedDate)) &
            row.deletedAt.isNull(),
      );
    return query.getSingleOrNull();
  }

  /// Most recent live weight log of [userId] by logged day, or `null` when
  /// the user has never logged a weight.
  Future<WeightLog?> latestWeight(String userId) {
    return (select(weightLogs)
          ..where((row) => row.userId.equals(userId) & row.deletedAt.isNull())
          ..orderBy([
            (row) => OrderingTerm.desc(row.loggedDate),
            (row) => OrderingTerm.desc(row.createdAt),
            (row) => OrderingTerm.desc(row.id),
          ])
          ..limit(1))
        .getSingleOrNull();
  }

  /// Live logs between [from] and [to] (both inclusive), oldest first.
  Future<List<WeightLog>> weightRange({
    required String userId,
    required DateTime from,
    required DateTime to,
  }) {
    return (select(weightLogs)
          ..where(
            (row) =>
                row.userId.equals(userId) &
                row.loggedDate.isBetweenValues(dayKey(from), dayKey(to)) &
                row.deletedAt.isNull(),
          )
          ..orderBy([(row) => OrderingTerm.asc(row.loggedDate)]))
        .get();
  }

  /// Soft deletes the log of the day of [loggedDate].
  Future<bool> softDeleteWeight({
    required String userId,
    required DateTime loggedDate,
  }) async {
    final now = DateTime.now().toUtc();
    final query = update(weightLogs)
      ..where(
        (row) =>
            row.userId.equals(userId) &
            row.loggedDate.equals(dayKey(loggedDate)) &
            row.deletedAt.isNull(),
      );

    final affected = await query.write(
      WeightLogsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
    return affected > 0;
  }

  Future<WeightLog> _byId(String id) {
    final query = select(weightLogs)..where((row) => row.id.equals(id));
    return query.getSingle();
  }
}
