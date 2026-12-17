import 'package:drift/drift.dart';

import '../../core/db/app_database.dart';
import '../../core/db/enums.dart';
import 'food_groups.dart';
import 'food_models.dart';
import 'food_search_matcher.dart';

/// Read-side queries of the food catalog, favorites and recent foods.
///
/// Everything reads from the local Drift database only; writes always go
/// through `SyncWriter` (see `core/sync/sync_writer.dart`).
class FoodRepository {
  FoodRepository(this._db);

  final AppDatabase _db;

  /// Maximum number of search results returned when filtering by a group.
  static const int _groupedSearchLimit = 100;

  /// Default cap for an empty-query group browse list.
  static const int defaultGroupFoodLimit = 80;

  /// Searches `foods_user` (current user) and `foods_global` by name.
  ///
  /// Uses [FoodSearchMatcher] over the local catalog so Indonesian synonyms
  /// (`telor` -> `telur`, `mi` -> `mie`, `nasi putih` -> `nasi`), unordered
  /// multi-word queries (`ayam daging`), and small typos all find relevant
  /// results offline, ranked by relevance (exact -> prefix -> substring ->
  /// multi-token -> synonym -> typo), with user foods prioritised on ties.
  Future<List<FoodItem>> search({
    required String userId,
    required String query,
    int limit = 20,
    FoodGroup group = FoodGroup.all,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    final globalRows = await (_db.select(
      _db.foodsGlobal,
    )..where((row) => row.deletedAt.isNull())).get();
    final userRows = await (_db.select(
      _db.foodsUser,
    )..where((row) => row.userId.equals(userId) & row.deletedAt.isNull())).get();

    bool matchesGroup(FoodItem item) =>
        group.isAll || foodGroupForFood(item) == group;

    final scored = <({FoodItem item, int score, bool isUser})>[];
    final seen = <String>{};

    for (final row in userRows) {
      final item = FoodItem.fromUser(row);
      if (!matchesGroup(item)) continue;
      final score = FoodSearchMatcher.score(trimmed, item.name);
      if (score > 0 && seen.add(item.key)) {
        scored.add((item: item, score: score, isUser: true));
      }
    }
    for (final row in globalRows) {
      final item = FoodItem.fromGlobal(row);
      if (!matchesGroup(item)) continue;
      final score = FoodSearchMatcher.score(trimmed, item.name);
      if (score > 0 && seen.add(item.key)) {
        scored.add((item: item, score: score, isUser: false));
      }
    }

    scored.sort((a, b) {
      // Preserve user-created foods first when both match strongly, otherwise
      // rank strictly by match relevance score, then alphabetically.
      final aTier = a.score ~/ 100;
      final bTier = b.score ~/ 100;
      if (a.isUser != b.isUser && (aTier >= 7 && bTier >= 7)) {
        return a.isUser ? -1 : 1;
      }
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      if (a.isUser != b.isUser) return a.isUser ? -1 : 1;
      return a.item.name.toLowerCase().compareTo(b.item.name.toLowerCase());
    });

    final cap = group.isAll ? limit : _groupedSearchLimit;
    final items = [for (final entry in scored.take(cap)) entry.item];
    return items;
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
