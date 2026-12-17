import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/features/foods/food_repository.dart';
import 'package:kalori/features/foods/food_search_matcher.dart';

import 'foods_test_support.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('FoodSearchMatcher', () {
    test('ranks exact and prefix matches above substring matches', () {
      final exact = FoodSearchMatcher.score('nasi', 'Nasi');
      final prefix = FoodSearchMatcher.score('nasi', 'Nasi goreng');
      final substring = FoodSearchMatcher.score('nasi', 'Bubur nasi ayam');

      expect(exact, greaterThan(prefix));
      expect(prefix, greaterThan(substring));
      expect(substring, greaterThan(0));
    });

    test('matches Indonesian synonyms and spelling variants', () {
      expect(
        FoodSearchMatcher.score('telor', 'Telur ayam ras, segar'),
        greaterThan(0),
      );
      expect(
        FoodSearchMatcher.score('nasi putih', 'Nasi'),
        greaterThan(0),
      );
      expect(
        FoodSearchMatcher.score('roti tawar', 'Roti putih'),
        greaterThan(0),
      );
      expect(
        FoodSearchMatcher.score('mi goreng', 'Mie goreng'),
        greaterThan(0),
      );
      expect(
        FoodSearchMatcher.score('duren', 'Durian, segar'),
        greaterThan(0),
      );
    });

    test('matches unordered multi-token queries and small typos', () {
      expect(
        FoodSearchMatcher.score('daging ayam', 'Ayam, daging, segar'),
        greaterThan(0),
      );
      expect(
        FoodSearchMatcher.score('nasi gorneg', 'Nasi goreng'),
        greaterThan(0),
      );
      expect(FoodSearchMatcher.score('zzzzzz', 'Nasi goreng'), 0);
    });
  });

  test('FoodRepository.search finds synonym, reversed-word and typo queries', () async {
    final harness = SearchHarness();
    addTearDown(harness.dispose);
    await harness.db.foodDao.upsertGlobalFoods([
      FoodsGlobalCompanion.insert(
        id: 'f-nasi',
        name: 'Nasi',
        kcal_100g: 180,
        source: FoodSource.tkpi,
      ),
      FoodsGlobalCompanion.insert(
        id: 'f-telur',
        name: 'Telur ayam ras, segar',
        kcal_100g: 154,
        source: FoodSource.tkpi,
      ),
      FoodsGlobalCompanion.insert(
        id: 'f-ayam',
        name: 'Ayam, daging, segar',
        kcal_100g: 298,
        source: FoodSource.tkpi,
      ),
      FoodsGlobalCompanion.insert(
        id: 'f-nasgor',
        name: 'Nasi goreng',
        kcal_100g: 168,
        source: FoodSource.admin,
      ),
    ]);

    final repo = FoodRepository(harness.db);

    final telor = await repo.search(userId: foodsTestUserId, query: 'telor');
    expect(telor.map((f) => f.name), contains('Telur ayam ras, segar'));

    final nasiPutih = await repo.search(
      userId: foodsTestUserId,
      query: 'nasi putih',
    );
    expect(nasiPutih.first.name, 'Nasi');

    final dagingAyam = await repo.search(
      userId: foodsTestUserId,
      query: 'daging ayam',
    );
    expect(dagingAyam.map((f) => f.name), contains('Ayam, daging, segar'));

    final typo = await repo.search(
      userId: foodsTestUserId,
      query: 'nasi gorneg',
    );
    expect(typo.map((f) => f.name), contains('Nasi goreng'));
  });
}
