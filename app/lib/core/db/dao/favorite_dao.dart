import 'package:drift/drift.dart';

import '../app_database.dart';
import '../enums.dart';
import '../tables.dart';

part 'favorite_dao.g.dart';

/// Favorites are a set: adding twice is a no-op and removing an unknown row is
/// fine too, which is what makes them idempotent to sync (`tech-stack.md`
/// §7.4).
@DriftAccessor(tables: [Favorites])
class FavoriteDao extends DatabaseAccessor<AppDatabase>
    with _$FavoriteDaoMixin {
  FavoriteDao(super.db);

  Future<bool> isFavorite({
    required String userId,
    required FoodType foodType,
    required String foodId,
  }) async {
    final query = select(favorites)
      ..where(
        (row) =>
            row.userId.equals(userId) &
            row.foodType.equalsValue(foodType) &
            row.foodId.equals(foodId),
      );
    final row = await query.getSingleOrNull();
    return row != null;
  }

  /// Adds the favorite if it isn't there yet.
  Future<void> addFavorite({
    required String userId,
    required FoodType foodType,
    required String foodId,
  }) async {
    await into(favorites).insert(
      FavoritesCompanion.insert(
        userId: userId,
        foodType: foodType,
        foodId: foodId,
      ),
      mode: InsertMode.insertOrIgnore,
    );
  }

  /// Removes the favorite if it is there.
  Future<void> removeFavorite({
    required String userId,
    required FoodType foodType,
    required String foodId,
  }) async {
    final query = delete(favorites)
      ..where(
        (row) =>
            row.userId.equals(userId) &
            row.foodType.equalsValue(foodType) &
            row.foodId.equals(foodId),
      );
    await query.go();
  }

  /// Flips the favorite state and returns the new state.
  Future<bool> toggleFavorite({
    required String userId,
    required FoodType foodType,
    required String foodId,
  }) {
    return transaction(() async {
      final exists = await isFavorite(
        userId: userId,
        foodType: foodType,
        foodId: foodId,
      );

      if (exists) {
        await removeFavorite(
          userId: userId,
          foodType: foodType,
          foodId: foodId,
        );
        return false;
      }

      await addFavorite(userId: userId, foodType: foodType, foodId: foodId);
      return true;
    });
  }

  /// Newest favorites first.
  Future<List<Favorite>> listFavorites(String userId, {int? limit}) {
    final query = select(favorites)
      ..where((row) => row.userId.equals(userId))
      ..orderBy([
        (row) => OrderingTerm.desc(row.createdAt),
        (row) => OrderingTerm.asc(row.foodId),
      ]);

    if (limit != null) {
      query.limit(limit);
    }

    return query.get();
  }
}
