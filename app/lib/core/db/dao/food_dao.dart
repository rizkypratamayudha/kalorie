import 'package:drift/drift.dart';

import '../app_database.dart';
import '../tables.dart';

part 'food_dao.g.dart';

/// Reads the bundled catalog and the user's own foods.
///
/// Searching is a plain `LIKE '%query%'` on `lower(name)`. The catalog is small
/// (a few thousand rows at most) and `name` is indexed, so this stays well under
/// the 100 ms budget of T2.2 without pulling in FTS5.
@DriftAccessor(tables: [FoodsGlobal, FoodsUser])
class FoodDao extends DatabaseAccessor<AppDatabase> with _$FoodDaoMixin {
  FoodDao(super.db);

  /// Foods from the shared catalog whose name contains [query].
  ///
  /// Soft deleted rows and empty queries are not returned.
  Future<List<FoodGlobal>> searchGlobalFoods(String query, {int limit = 20}) {
    final pattern = _containsPattern(query);
    if (pattern == null) {
      return Future.value(const []);
    }

    return (select(foodsGlobal)
          ..where(
            (row) =>
                row.deletedAt.isNull() &
                row.name.lower().like(pattern, escapeChar: r'\'),
          )
          ..orderBy([(row) => OrderingTerm.asc(row.name.lower())])
          ..limit(limit))
        .get();
  }

  /// The foods of [userId] whose name contains [query].
  Future<List<FoodUser>> searchUserFoods(
    String userId,
    String query, {
    int limit = 20,
  }) {
    final pattern = _containsPattern(query);
    if (pattern == null) {
      return Future.value(const []);
    }

    return (select(foodsUser)
          ..where(
            (row) =>
                row.userId.equals(userId) &
                row.deletedAt.isNull() &
                row.name.lower().like(pattern, escapeChar: r'\'),
          )
          ..orderBy([(row) => OrderingTerm.asc(row.name.lower())])
          ..limit(limit))
        .get();
  }

  Future<FoodGlobal?> globalFoodById(String id) async {
    final query = select(foodsGlobal)..where((row) => row.id.equals(id));
    return query.getSingleOrNull();
  }

  Future<FoodUser?> userFoodById(String id) async {
    final query = select(foodsUser)..where((row) => row.id.equals(id));
    return query.getSingleOrNull();
  }

  /// Inserts or replaces a custom food owned by the current user.
  Future<FoodUser> upsertUserFood(FoodsUserCompanion food) async {
    if (!food.id.present) {
      throw ArgumentError.value(food, 'food', 'id is required');
    }
    final id = food.id.value;

    final row = food.copyWith(
      updatedAt: food.updatedAt.present
          ? food.updatedAt
          : Value(DateTime.now().toUtc()),
      deletedAt: food.deletedAt.present ? food.deletedAt : const Value(null),
    );

    await into(foodsUser).insertOnConflictUpdate(row);

    final query = select(foodsUser)..where((row) => row.id.equals(id));
    return query.getSingle();
  }

  /// Idempotent bulk upsert of catalog rows, used by the TKPI seed and the
  /// catalog delta pull.
  Future<void> upsertGlobalFoods(Iterable<FoodsGlobalCompanion> foods) async {
    final rows = foods.toList();
    await batch((batch) {
      batch.insertAllOnConflictUpdate(foodsGlobal, rows);
    });
  }

  /// Soft deletes a custom food. Returns `false` when nothing changed (already
  /// deleted or unknown id).
  Future<bool> softDeleteUserFood(String id) async {
    final now = DateTime.now().toUtc();
    final query = update(foodsUser)
      ..where((row) => row.id.equals(id) & row.deletedAt.isNull());

    final affected = await query.write(
      FoodsUserCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
    return affected > 0;
  }
}

/// Builds a `%contains%` pattern, escaping the wildcards a user may type.
///
/// Returns `null` for a blank query so callers can skip the round trip and show
/// an empty state instead of the whole catalog.
String? _containsPattern(String query) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) {
    return null;
  }

  final escaped = needle.replaceAllMapped(
    RegExp(r'[\\%_]'),
    (match) => '\\${match[0]}',
  );
  return '%$escaped%';
}
