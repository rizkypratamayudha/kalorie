import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/enums.dart';

import 'test_database.dart';

const String _userA = 'user-a';
const String _userB = 'user-b';

void main() {
  late AppDatabase db;

  setUp(() {
    db = openTestDatabase();
  });

  tearDown(() async {
    await db.close();
  });

  FoodsGlobalCompanion globalFood(String id, String name, {double kcal = 100}) {
    return FoodsGlobalCompanion.insert(
      id: id,
      name: name,
      kcal_100g: kcal,
      source: FoodSource.tkpi,
    );
  }

  FoodsUserCompanion userFood(String id, String userId, String name) {
    return FoodsUserCompanion.insert(
      id: id,
      userId: userId,
      name: name,
      kcal_100g: 200,
    );
  }

  group('searchGlobalFoods', () {
    setUp(() async {
      await db.foodDao.upsertGlobalFoods([
        globalFood('1', 'Nasi Putih', kcal: 130),
        globalFood('2', 'Nasi Goreng', kcal: 180),
        globalFood('3', 'Tempe Orek', kcal: 190),
      ]);
    });

    test('matches anywhere in the name, ignoring case', () async {
      final results = await db.foodDao.searchGlobalFoods('NASI');
      expect(results.map((food) => food.name), ['Nasi Goreng', 'Nasi Putih']);
    });

    test('returns an empty list for a blank query', () async {
      expect(await db.foodDao.searchGlobalFoods('   '), isEmpty);
    });

    test('treats % and _ as literal characters', () async {
      expect(await db.foodDao.searchGlobalFoods('100%'), isEmpty);
      expect(await db.foodDao.searchGlobalFoods('_'), isEmpty);
    });

    test('honours the limit', () async {
      expect(
        await db.foodDao.searchGlobalFoods('nasi', limit: 1),
        hasLength(1),
      );
    });

    test('skips soft deleted catalog rows', () async {
      await (db.update(
        db.foodsGlobal,
      )..where((row) => row.id.equals('1'))).write(
        FoodsGlobalCompanion(deletedAt: Value(DateTime.now().toUtc())),
      );

      final results = await db.foodDao.searchGlobalFoods('nasi');
      expect(results.map((food) => food.id), ['2']);
    });
  });

  test('upsertGlobalFoods is idempotent', () async {
    final foods = [globalFood('1', 'Nasi Putih'), globalFood('2', 'Tempe')];

    await db.foodDao.upsertGlobalFoods(foods);
    await db.foodDao.upsertGlobalFoods([
      globalFood('1', 'Nasi Putih', kcal: 131),
      globalFood('3', 'Tahu'),
    ]);

    final rows = await db.select(db.foodsGlobal).get();
    expect(rows, hasLength(3));
    expect((await db.foodDao.globalFoodById('1'))!.kcal_100g, 131);
  });

  test('searchUserFoods only returns rows of the given user', () async {
    await db.foodDao.upsertUserFood(userFood('a1', _userA, 'Sambal Rumahan'));
    await db.foodDao.upsertUserFood(userFood('b1', _userB, 'Sambal Kantor'));

    final a = await db.foodDao.searchUserFoods(_userA, 'sambal');
    expect(a.map((food) => food.id), ['a1']);

    final b = await db.foodDao.searchUserFoods(_userB, 'sambal');
    expect(b.map((food) => food.id), ['b1']);

    expect(await db.foodDao.searchUserFoods('user-c', 'sambal'), isEmpty);
  });

  test('upsertUserFood updates the row with the same id', () async {
    await db.foodDao.upsertUserFood(userFood('a1', _userA, 'Sambal Rumahan'));

    final updated = await db.foodDao.upsertUserFood(
      FoodsUserCompanion.insert(
        id: 'a1',
        userId: _userA,
        name: 'Sambal Rumahan',
        kcal_100g: 90,
      ),
    );

    expect(updated.kcal_100g, 90);
    expect(await db.select(db.foodsUser).get(), hasLength(1));
  });

  test('softDeleteUserFood hides the food from search', () async {
    await db.foodDao.upsertUserFood(userFood('a1', _userA, 'Sambal Rumahan'));

    expect(await db.foodDao.softDeleteUserFood('a1'), isTrue);
    expect(await db.foodDao.softDeleteUserFood('a1'), isFalse);
    expect(await db.foodDao.searchUserFoods(_userA, 'sambal'), isEmpty);
    expect(await db.foodDao.userFoodById('a1'), isNotNull);
  });

  test('upsertUserFood rejects a companion without id', () async {
    await expectLater(
      db.foodDao.upsertUserFood(
        const FoodsUserCompanion(
          userId: Value(_userA),
          name: Value('Tanpa id'),
          kcal_100g: Value(10),
        ),
      ),
      throwsArgumentError,
    );
  });
}
