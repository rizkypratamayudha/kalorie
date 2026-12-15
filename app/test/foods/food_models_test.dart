import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/features/foods/food_format.dart';
import 'package:kalori/features/foods/food_models.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  group('parseServings', () {
    test('parses valid serving entries', () {
      final servings = parseServings(
        '[{"label":"centong","grams":100},{"label":" piring ","grams":200.5}]',
      );
      expect(servings, hasLength(2));
      expect(servings[0].label, 'centong');
      expect(servings[0].grams, 100);
      expect(servings[1].label, 'piring');
      expect(servings[1].grams, 200.5);
    });

    test('skips malformed entries and survives corrupt JSON', () {
      expect(parseServings('not json'), isEmpty);
      expect(parseServings('{"label":"centong","grams":100}'), isEmpty);
      expect(
        parseServings(
          '[{"label":"","grams":100},{"label":"x","grams":0},'
          '{"label":"y","grams":-3},{"label":"z"},'
          '{"label":"sdm","grams":"15"}]',
        ),
        hasLength(1),
      );
      expect(parseServings('[{"label":"sdm","grams":"15"}]').single.grams, 15);
    });
  });

  group('defaultMealForTime', () {
    test('maps hours to the expected meals', () {
      expect(defaultMealForTime(DateTime(2026, 12, 15, 0, 0)), Meal.breakfast);
      expect(
        defaultMealForTime(DateTime(2026, 12, 15, 10, 59)),
        Meal.breakfast,
      );
      expect(defaultMealForTime(DateTime(2026, 12, 15, 11, 0)), Meal.lunch);
      expect(defaultMealForTime(DateTime(2026, 12, 15, 14, 59)), Meal.lunch);
      expect(defaultMealForTime(DateTime(2026, 12, 15, 15, 0)), Meal.snack);
      expect(defaultMealForTime(DateTime(2026, 12, 15, 17, 59)), Meal.snack);
      expect(defaultMealForTime(DateTime(2026, 12, 15, 18, 0)), Meal.dinner);
      expect(defaultMealForTime(DateTime(2026, 12, 15, 23, 59)), Meal.dinner);
    });
  });

  group('meal helpers', () {
    test('mealFromQuery accepts enum names only', () {
      expect(mealFromQuery('breakfast'), Meal.breakfast);
      expect(mealFromQuery('dinner'), Meal.dinner);
      expect(mealFromQuery('snack'), Meal.snack);
      expect(mealFromQuery('brunch'), isNull);
      expect(mealFromQuery(null), isNull);
    });

    test('mealLabel uses Indonesian labels', () {
      expect(mealLabel(Meal.breakfast), 'Sarapan');
      expect(mealLabel(Meal.lunch), 'Makan siang');
      expect(mealLabel(Meal.dinner), 'Makan malam');
      expect(mealLabel(Meal.snack), 'Camilan');
    });
  });

  group('formatting', () {
    test('formats calories and quantities with id-ID separators', () {
      expect(formatKcalNumber(1850), '1.850');
      expect(formatKcal(1850), '1.850 kkal');
      expect(formatKcal(195), '195 kkal');
      expect(formatQuantity(1.5), '1,5');
      expect(formatQuantity(150), '150');
      expect(formatGrams(150), '150 g');
      expect(formatGrams(12.5), '12,5 g');
    });

    test('formats diary dates in Indonesian', () {
      expect(formatDiaryDate(DateTime(2026, 12, 15)), 'Selasa, 15 Des');
      expect(formatDiaryDate(DateTime(2026, 12, 14)), 'Senin, 14 Des');
    });
  });

  test('foodKey is stable per type and id', () {
    expect(foodKey(FoodType.global, 'abc'), 'global:abc');
    expect(foodKey(FoodType.user, 'abc'), 'user:abc');
  });

  test('FoodItem source badge distinguishes catalog and user foods', () {
    const global = FoodItem(
      foodType: FoodType.global,
      foodId: 'a',
      name: 'Nasi',
      kcal100g: 130,
    );
    const user = FoodItem(
      foodType: FoodType.user,
      foodId: 'b',
      name: 'Nasi uduk',
      kcal100g: 180,
    );
    expect(global.sourceBadge, 'TKPI');
    expect(user.sourceBadge, 'Buatan saya');
    expect(global.key, 'global:a');
  });
}
