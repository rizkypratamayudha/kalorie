import 'dart:convert';

import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../db/db_dates.dart';
import '../db/enums.dart';
import 'remote_mappers.dart';
import 'sync_tables.dart';

/// The write path of the app: every user mutation goes through this class so
/// the local row and its outbox entry are committed in the same Drift
/// transaction (`tech-stack.md` §7.1).
///
/// Outbox payloads are the full writable remote row (snake_case, UTC ISO
/// timestamps), so a PostgREST upsert always satisfies the remote `NOT NULL`
/// constraints on the insert path. `updated_at` is deliberately omitted: the
/// server owns it via the column default on INSERT and the `set_updated_at`
/// trigger on UPDATE, which keeps pull cursors immune to client clock skew.
/// Pending writes for the same row are coalesced: a second edit replaces the
/// queued payload and op instead of stacking duplicates.
///
/// All methods are safe to call while offline; none of them touches the
/// network.
class SyncWriter {
  SyncWriter(this._db);

  final AppDatabase _db;

  // -------------------------------------------------------------------------
  // Profile
  // -------------------------------------------------------------------------

  /// Inserts or replaces the profile row and queues it for sync.
  Future<Profile> saveProfile(ProfilesCompanion profile) {
    if (!profile.id.present) {
      throw ArgumentError.value(profile, 'profile', 'id is required');
    }
    final id = profile.id.value;

    return _db.transaction(() async {
      final existing = await _findProfile(id);
      final row = await _db.profileDao.upsertProfile(profile);
      await _enqueueRow(
        SyncTables.profiles,
        row.id,
        existing == null ? OutboxOp.insert : OutboxOp.update,
        profileToRemoteJson(row),
      );
      return row;
    });
  }

  // -------------------------------------------------------------------------
  // User foods
  // -------------------------------------------------------------------------

  /// Inserts or updates a custom food and queues it for sync.
  Future<FoodUser> saveUserFood(FoodsUserCompanion food) {
    if (!food.id.present) {
      throw ArgumentError.value(food, 'food', 'id is required');
    }
    final id = food.id.value;

    return _db.transaction(() async {
      final existing = await _db.foodDao.userFoodById(id);
      final row = await _db.foodDao.upsertUserFood(food);
      await _enqueueRow(
        SyncTables.foodsUser,
        row.id,
        existing == null ? OutboxOp.insert : OutboxOp.update,
        foodUserToRemoteJson(row),
      );
      return row;
    });
  }

  /// Soft deletes a custom food and queues the tombstone, as one transaction.
  ///
  /// Returns `false` when nothing changed (unknown or already deleted).
  Future<bool> softDeleteUserFood(String id) {
    return _db.transaction(() async {
      final changed = await _db.foodDao.softDeleteUserFood(id);
      if (!changed) return false;

      final row = await _db.foodDao.userFoodById(id);
      if (row != null) {
        await _enqueueRow(
          SyncTables.foodsUser,
          row.id,
          OutboxOp.delete,
          foodUserToRemoteJson(row),
        );
      }
      return true;
    });
  }

  // -------------------------------------------------------------------------
  // Diary entries
  // -------------------------------------------------------------------------

  /// Logs [qtyG] grams of a food with its nutrition snapshot and queues the new
  /// entry for sync. Mirrors `EntryDao.addEntry` and keeps the same defaults.
  Future<Entry> addEntry({
    required String userId,
    required String name,
    required double kcal100g,
    required double qtyG,
    required Meal meal,
    required DateTime loggedDate,
    double protein100g = 0,
    double carb100g = 0,
    double fat100g = 0,
    FoodType foodType = FoodType.global,
    String? foodId,
    String? portionLabel,
    EntrySource source = EntrySource.manual,
    double? aiConfidence,
    String? id,
    DateTime? clientCreatedAt,
  }) {
    return _db.transaction(() async {
      final row = await _db.entryDao.addEntry(
        userId: userId,
        name: name,
        kcal100g: kcal100g,
        qtyG: qtyG,
        meal: meal,
        loggedDate: loggedDate,
        protein100g: protein100g,
        carb100g: carb100g,
        fat100g: fat100g,
        foodType: foodType,
        foodId: foodId,
        portionLabel: portionLabel,
        source: source,
        aiConfidence: aiConfidence,
        id: id,
        clientCreatedAt: clientCreatedAt,
      );
      await _enqueueRow(
        SyncTables.entries,
        row.id,
        OutboxOp.insert,
        entryToRemoteJson(row),
      );
      return row;
    });
  }

  /// Inserts or updates a complete entry row and queues it for sync.
  ///
  /// For an edit, start from the stored row so the nutrition snapshot and the
  /// audit columns stay intact:
  ///
  /// ```dart
  /// await writer.upsertEntry(
  ///   entry.toCompanion(false).copyWith(qtyG: Value(newQtyG)),
  /// );
  /// ```
  ///
  /// The insert path requires a complete companion (all non-default columns);
  /// the update path only writes the columns present in [entry].
  Future<Entry> upsertEntry(EntriesCompanion entry) {
    if (!entry.id.present) {
      throw ArgumentError.value(entry, 'entry', 'id is required');
    }
    final id = entry.id.value;

    return _db.transaction(() async {
      final existing = await _findEntry(id);
      final now = DateTime.now().toUtc();

      if (existing == null) {
        await _db
            .into(_db.entries)
            .insert(
              entry.copyWith(
                createdAt: entry.createdAt.present
                    ? entry.createdAt
                    : Value(now),
                updatedAt: Value(now),
              ),
            );
      } else {
        await (_db.update(
          _db.entries,
        )..where((row) => row.id.equals(id))).write(
          entry.copyWith(
            createdAt: Value(existing.createdAt),
            updatedAt: Value(now),
          ),
        );
      }

      final row = await _findEntry(id);
      if (row == null) {
        throw StateError('Entry $id disappeared while it was being saved.');
      }

      final OutboxOp op;
      if (existing == null) {
        op = OutboxOp.insert;
      } else if (row.deletedAt != null) {
        op = OutboxOp.delete;
      } else {
        op = OutboxOp.update;
      }

      await _enqueueRow(SyncTables.entries, row.id, op, entryToRemoteJson(row));
      return row;
    });
  }

  /// Restores a soft-deleted entry (used by Undo after swipe-to-delete).
  Future<Entry?> restoreEntry(String id) async {
    final existing = await _findEntry(id);
    if (existing == null || existing.deletedAt == null) return existing;
    return upsertEntry(
      existing.toCompanion(false).copyWith(deletedAt: const Value(null)),
    );
  }

  /// Soft deletes an entry (keeping its snapshot) and queues the tombstone.
  ///
  /// Returns `false` when nothing changed (unknown or already deleted).
  Future<bool> softDeleteEntry(String id) {
    return _db.transaction(() async {
      final changed = await _db.entryDao.softDeleteEntry(id);
      if (!changed) return false;

      final row = await _findEntry(id);
      if (row != null) {
        await _enqueueRow(
          SyncTables.entries,
          row.id,
          OutboxOp.delete,
          entryToRemoteJson(row),
        );
      }
      return true;
    });
  }

  // -------------------------------------------------------------------------
  // Weight logs
  // -------------------------------------------------------------------------

  /// Stores [weightKg] for the day of [loggedDate] and queues it for sync.
  ///
  /// The row keeps its id when the day already exists (same behaviour as
  /// `WeightDao.upsertWeight`), so the update maps to one remote row.
  Future<WeightLog> upsertWeight({
    required String userId,
    required DateTime loggedDate,
    required double weightKg,
  }) {
    final key = dayKey(loggedDate);

    return _db.transaction(() async {
      final existing = await _weightByDate(userId, key);
      final row = await _db.weightDao.upsertWeight(
        userId: userId,
        loggedDate: loggedDate,
        weightKg: weightKg,
      );
      await _enqueueRow(
        SyncTables.weightLogs,
        row.id,
        existing == null ? OutboxOp.insert : OutboxOp.update,
        weightLogToRemoteJson(row),
      );
      return row;
    });
  }

  /// Soft deletes the weight log of the day of [loggedDate] and queues the
  /// tombstone. Returns `false` when nothing changed.
  Future<bool> softDeleteWeight({
    required String userId,
    required DateTime loggedDate,
  }) {
    final key = dayKey(loggedDate);

    return _db.transaction(() async {
      final changed = await _db.weightDao.softDeleteWeight(
        userId: userId,
        loggedDate: loggedDate,
      );
      if (!changed) return false;

      final row = await _weightByDate(userId, key);
      if (row != null) {
        await _enqueueRow(
          SyncTables.weightLogs,
          row.id,
          OutboxOp.delete,
          weightLogToRemoteJson(row),
        );
      }
      return true;
    });
  }

  // -------------------------------------------------------------------------
  // Activities
  // -------------------------------------------------------------------------

  /// Logs an activity and queues it for sync. Calories are computed from the
  /// MET value, body weight and duration.
  Future<Activity> addActivity({
    required String userId,
    required String activityName,
    required double met,
    required int durationMin,
    required double weightKg,
    required DateTime loggedDate,
  }) {
    return _db.transaction(() async {
      final row = await _db.activityDao.addActivity(
        userId: userId,
        activityName: activityName,
        met: met,
        durationMin: durationMin,
        weightKg: weightKg,
        loggedDate: loggedDate,
      );
      await _enqueueRow(
        SyncTables.activities,
        row.id,
        OutboxOp.insert,
        activityToRemoteJson(row),
      );
      return row;
    });
  }

  /// Soft deletes an activity and queues the tombstone.
  Future<bool> softDeleteActivity(String id) {
    return _db.transaction(() async {
      final changed = await _db.activityDao.softDeleteActivity(id);
      if (!changed) return false;

      final row = await _db.activityDao.activityById(id);
      await _enqueueRow(
        SyncTables.activities,
        row.id,
        OutboxOp.delete,
        activityToRemoteJson(row),
      );
      return true;
    });
  }

  /// Restores a soft-deleted activity (Undo after swipe-to-delete).
  Future<Activity?> restoreActivity(String id) {
    return _db.transaction(() async {
      final existing = await _db.activityDao.activityByIdOrNull(id);
      if (existing == null || existing.deletedAt == null) return existing;

      final now = DateTime.now().toUtc();
      await (_db.update(
        _db.activities,
      )..where((row) => row.id.equals(id))).write(
        ActivitiesCompanion(deletedAt: const Value(null), updatedAt: Value(now)),
      );
      final row = await _db.activityDao.activityById(id);
      await _enqueueRow(
        SyncTables.activities,
        row.id,
        OutboxOp.update,
        activityToRemoteJson(row),
      );
      return row;
    });
  }

  // -------------------------------------------------------------------------
  // Favorites (set semantics, hard delete remotely)
  // -------------------------------------------------------------------------

  /// Adds a favorite if it isn't there yet and queues the insert.
  ///
  /// Returns `true` when the local set changed, `false` when it was already a
  /// favorite (nothing to enqueue).
  Future<bool> addFavorite({
    required String userId,
    required FoodType foodType,
    required String foodId,
  }) {
    return _db.transaction(() => _addFavorite(userId, foodType, foodId));
  }

  /// Removes a favorite if it is there and queues the hard delete.
  ///
  /// Returns `true` when the local set changed, `false` when it wasn't a
  /// favorite.
  Future<bool> removeFavorite({
    required String userId,
    required FoodType foodType,
    required String foodId,
  }) {
    return _db.transaction(() => _removeFavorite(userId, foodType, foodId));
  }

  /// Flips the favorite state and returns the new state, queueing the matching
  /// insert or delete in the same transaction.
  Future<bool> toggleFavorite({
    required String userId,
    required FoodType foodType,
    required String foodId,
  }) {
    return _db.transaction(() async {
      final exists = await _db.favoriteDao.isFavorite(
        userId: userId,
        foodType: foodType,
        foodId: foodId,
      );
      if (exists) {
        await _removeFavorite(userId, foodType, foodId);
        return false;
      }
      await _addFavorite(userId, foodType, foodId);
      return true;
    });
  }

  // -------------------------------------------------------------------------
  // Internals
  // -------------------------------------------------------------------------

  Future<bool> _addFavorite(
    String userId,
    FoodType foodType,
    String foodId,
  ) async {
    final exists = await _db.favoriteDao.isFavorite(
      userId: userId,
      foodType: foodType,
      foodId: foodId,
    );
    if (exists) return false;

    await _db.favoriteDao.addFavorite(
      userId: userId,
      foodType: foodType,
      foodId: foodId,
    );
    final row = await _findFavorite(userId, foodType, foodId);
    if (row != null) {
      await _enqueueRow(
        SyncTables.favorites,
        favoriteRowId(userId: userId, foodType: foodType, foodId: foodId),
        OutboxOp.insert,
        favoriteToRemoteJson(row),
      );
    }
    return true;
  }

  Future<bool> _removeFavorite(
    String userId,
    FoodType foodType,
    String foodId,
  ) async {
    final exists = await _db.favoriteDao.isFavorite(
      userId: userId,
      foodType: foodType,
      foodId: foodId,
    );
    if (!exists) return false;

    await _db.favoriteDao.removeFavorite(
      userId: userId,
      foodType: foodType,
      foodId: foodId,
    );
    await _enqueueRow(
      SyncTables.favorites,
      favoriteRowId(userId: userId, foodType: foodType, foodId: foodId),
      OutboxOp.delete,
      favoriteKeyToRemoteJson(
        userId: userId,
        foodType: foodType,
        foodId: foodId,
      ),
    );
    return true;
  }

  /// Replaces any pending outbox row for the same table/row with the newest
  /// full-row payload. Must be called inside a transaction together with the
  /// local write.
  Future<void> _enqueueRow(
    String table,
    String rowId,
    OutboxOp op,
    Map<String, dynamic> payload,
  ) async {
    await (_db.delete(_db.outbox)..where(
          (row) => row.table_name.equals(table) & row.rowId.equals(rowId),
        ))
        .go();
    await _db.syncDao.enqueueOutbox(
      tableName: table,
      rowId: rowId,
      op: op,
      payload: jsonEncode(payload),
    );
  }

  Future<Profile?> _findProfile(String id) {
    return (_db.select(
      _db.profiles,
    )..where((row) => row.id.equals(id))).getSingleOrNull();
  }

  Future<Entry?> _findEntry(String id) {
    return (_db.select(
      _db.entries,
    )..where((row) => row.id.equals(id))).getSingleOrNull();
  }

  Future<WeightLog?> _weightByDate(String userId, String day) {
    return (_db.select(_db.weightLogs)..where(
          (row) => row.userId.equals(userId) & row.loggedDate.equals(day),
        ))
        .getSingleOrNull();
  }

  Future<Favorite?> _findFavorite(
    String userId,
    FoodType foodType,
    String foodId,
  ) {
    return (_db.select(_db.favorites)..where(
          (row) =>
              row.userId.equals(userId) &
              row.foodType.equalsValue(foodType) &
              row.foodId.equals(foodId),
        ))
        .getSingleOrNull();
  }
}
