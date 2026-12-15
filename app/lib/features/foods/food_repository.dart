import 'package:drift/drift.dart';

import '../../core/db/app_database.dart';
import '../../core/db/enums.dart';
import 'food_groups.dart';
import 'food_models.dart';

/// Read-side queries of the food catalog, favorites and recent foods.
///
/// Everything reads from the local Drift database only; writes always go
/// through `SyncWriter` (see `core/sync/sync_writer.dart`).
class FoodRepository {
  FoodRepository(this._db);

  final AppDatabase _db;

  /// Catalog scan cap used when a group filter needs every matching row. The
  /// bundled catalog has ~1.2k rows, so scanning it in memory stays fast and
  /// fully offline.
  static const int _groupScanLimit = 5000;

  /// Maximum number of search results returned when filtering by a group.
  static const int _groupedSearchLimit = 100;

  /// Default cap for an empty-query group browse list.
  static const int defaultGroupFoodLimit = 80;

  /// Searches `foods_user` (current user) and `foods_global` by name.
  ///
  /// The user's own foods come first, then the shared catalog; both groups are
  /// sorted by name (the DAO ordering). Empty queries return an empty list.
  /// When [group] is not [FoodGroup.all], results are filtered to that group;
  /// the SQL scan is widened first so rows outside the first 20 matches are not
  /// missed before the group filter is applied.
  Future<List<FoodItem>> search({
    required String userId,
    required String query,
    int limit = 20,
    FoodGroup group = FoodGroup.all,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    final scanLimit = group.isAll ? limit : _groupScanLimit;
    final globalRows = await _db.foodDao.searchGlobalFoods(
      trimmed,
      limit: scanLimit,
    );
    final userRows = await _db.foodDao.searchUserFoods(
      userId,
      trimmed,
      limit: scanLimit,
    );

    final seen = <String>{};
    final merged = <FoodItem>[];
    bool matchesGroup(FoodItem item) =>
        group.isAll || foodGroupForFood(item) == group;

    for (final row in userRows) {
      final item = FoodItem.fromUser(row);
      if (matchesGroup(item) && seen.add(item.key)) merged.add(item);
    }
    for (final row in globalRows) {
      final item = FoodItem.fromGlobal(row);
      if (matchesGroup(item) && seen.add(item.key)) merged.add(item);
    }
    if (!group.isAll && merged.length > _groupedSearchLimit) {
      return merged.sublist(0, _groupedSearchLimit);
    }
    return merged;
  }

  /// All live foods of [userId] and the shared catalog that belong to [group],
  /// sorted alphabetically by name and capped at [limit].
  ///
  /// Used when the search query is empty and a category chip is selected. The
  /// local catalog is small enough to filter in memory; this keeps category
  /// rules and name-keyword fallbacks in one place.
  Future<List<FoodItem>> foodsInGroup({
    required String userId,
    required FoodGroup group,
    int limit = defaultGroupFoodLimit,
  }) async {
    if (group.isAll) return const [];

    final globalRows =
        await (_db.select(_db.foodsGlobal)
              ..where((row) => row.deletedAt.isNull())
              ..orderBy([(row) => OrderingTerm.asc(row.name.lower())]))
            .get();
    final userRows =
        await (_db.select(_db.foodsUser)
              ..where(
                (row) => row.userId.equals(userId) & row.deletedAt.isNull(),
              )
              ..orderBy([(row) => OrderingTerm.asc(row.name.lower())]))
            .get();

    final items = <FoodItem>[
      for (final row in userRows)
        if (foodGroupFor(name: row.name, category: null) == group)
          FoodItem.fromUser(row),
      for (final row in globalRows)
        if (foodGroupFor(name: row.name, category: row.category) == group)
          FoodItem.fromGlobal(row),
    ];

    items.sort((a, b) {
      final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      if (byName != 0) return byName;
      final byKey = a.key.compareTo(b.key);
      if (byKey != 0) return byKey;
      return a.foodId.compareTo(b.foodId);
    });

    return items.length > limit ? items.sublist(0, limit) : items;
  }

  /// Resolves a food by type/id, skipping unknown or soft deleted rows.
  Future<FoodItem?> foodById(FoodType foodType, String? foodId) async {
    if (foodId == null) return null;
    if (foodType == FoodType.user) {
      final row = await _db.foodDao.userFoodById(foodId);
      if (row == null || row.deletedAt != null) return null;
      return FoodItem.fromUser(row);
    }
    final row = await _db.foodDao.globalFoodById(foodId);
    if (row == null || row.deletedAt != null) return null;
    return FoodItem.fromGlobal(row);
  }

  /// Newest favorites of [userId] resolved against the current foods, skipping
  /// favorites whose food was deleted or no longer exists.
  Future<List<FoodItem>> favorites(String userId, {int limit = 20}) async {
    final rows =
        await (_db.select(_db.favorites)
              ..where((row) => row.userId.equals(userId))
              ..orderBy([
                (row) => OrderingTerm.desc(row.createdAt),
                (row) => OrderingTerm.asc(row.foodId),
              ]))
            .get();
    return _resolveFavorites(rows, limit: limit);
  }

  Future<List<FoodItem>> _resolveFavorites(
    List<Favorite> favorites, {
    required int limit,
  }) async {
    final items = <FoodItem>[];
    for (final favorite in favorites) {
      if (items.length >= limit) break;
      final item = await foodById(favorite.foodType, favorite.foodId);
      if (item != null) items.add(item);
    }
    return items;
  }

  /// Distinct foods from the user's latest entries, most recent first.
  Future<List<FoodItem>> recentFoods(String userId, {int limit = 10}) async {
    final entries = await _recentEntries(userId);
    return _resolveRecent(entries, limit: limit);
  }

  Future<List<Entry>> _recentEntries(String userId, {int limit = 40}) {
    final query = _db.select(_db.entries)
      ..where(
        (row) =>
            row.userId.equals(userId) &
            row.deletedAt.isNull() &
            row.foodId.isNotNull(),
      )
      ..orderBy([
        (row) => OrderingTerm.desc(row.createdAt),
        (row) => OrderingTerm.desc(row.id),
      ])
      ..limit(limit);
    return query.get();
  }

  Future<List<FoodItem>> _resolveRecent(
    List<Entry> entries, {
    required int limit,
  }) async {
    final seen = <String>{};
    final items = <FoodItem>[];
    for (final entry in entries) {
      if (items.length >= limit) break;
      final foodId = entry.foodId;
      if (foodId == null) continue;
      final key = foodKey(entry.foodType, foodId);
      if (!seen.add(key)) continue;

      final item = await foodById(entry.foodType, foodId);
      if (item != null) items.add(item);
    }
    return items;
  }

  /// Favorite keys (`global:<id>` / `user:<id>`) of [userId].
  Future<Set<String>> favoriteKeys(String userId) async {
    final rows = await (_db.select(
      _db.favorites,
    )..where((row) => row.userId.equals(userId))).get();
    return {for (final row in rows) foodKey(row.foodType, row.foodId)};
  }
}
