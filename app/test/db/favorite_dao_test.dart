import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/enums.dart';

import 'test_database.dart';

const String _userId = 'user-1';

void main() {
  late AppDatabase db;

  setUp(() {
    db = openTestDatabase();
  });

  tearDown(() async {
    await db.close();
  });

  test('addFavorite stores one row per food', () async {
    await db.favoriteDao.addFavorite(
      userId: _userId,
      foodType: FoodType.global,
      foodId: 'food-1',
    );

    expect(
      await db.favoriteDao.isFavorite(
        userId: _userId,
        foodType: FoodType.global,
        foodId: 'food-1',
      ),
      isTrue,
    );
    expect(await db.favoriteDao.listFavorites(_userId), hasLength(1));
  });

  test('addFavorite is idempotent', () async {
    for (var i = 0; i < 3; i++) {
      await db.favoriteDao.addFavorite(
        userId: _userId,
        foodType: FoodType.global,
        foodId: 'food-1',
      );
    }

    expect(await db.favoriteDao.listFavorites(_userId), hasLength(1));
  });

  test('removeFavorite is idempotent', () async {
    await db.favoriteDao.addFavorite(
      userId: _userId,
      foodType: FoodType.global,
      foodId: 'food-1',
    );

    await db.favoriteDao.removeFavorite(
      userId: _userId,
      foodType: FoodType.global,
      foodId: 'food-1',
    );
    await db.favoriteDao.removeFavorite(
      userId: _userId,
      foodType: FoodType.global,
      foodId: 'food-1',
    );

    expect(await db.favoriteDao.listFavorites(_userId), isEmpty);
    expect(
      await db.favoriteDao.isFavorite(
        userId: _userId,
        foodType: FoodType.global,
        foodId: 'food-1',
      ),
      isFalse,
    );
  });

  test('toggleFavorite flips the state', () async {
    expect(
      await db.favoriteDao.toggleFavorite(
        userId: _userId,
        foodType: FoodType.user,
        foodId: 'food-2',
      ),
      isTrue,
    );
    expect(
      await db.favoriteDao.toggleFavorite(
        userId: _userId,
        foodType: FoodType.user,
        foodId: 'food-2',
      ),
      isFalse,
    );

    expect(await db.favoriteDao.listFavorites(_userId), isEmpty);
  });

  test('the same id in another food_type is another favorite', () async {
    await db.favoriteDao.addFavorite(
      userId: _userId,
      foodType: FoodType.global,
      foodId: 'same-id',
    );
    await db.favoriteDao.addFavorite(
      userId: _userId,
      foodType: FoodType.user,
      foodId: 'same-id',
    );

    expect(await db.favoriteDao.listFavorites(_userId), hasLength(2));
  });

  test('favorites stay per user', () async {
    await db.favoriteDao.addFavorite(
      userId: _userId,
      foodType: FoodType.global,
      foodId: 'food-1',
    );

    expect(await db.favoriteDao.listFavorites('user-2'), isEmpty);
    expect(
      await db.favoriteDao.isFavorite(
        userId: 'user-2',
        foodType: FoodType.global,
        foodId: 'food-1',
      ),
      isFalse,
    );
  });
}
