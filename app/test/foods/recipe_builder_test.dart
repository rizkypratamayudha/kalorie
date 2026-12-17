import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:kalori/features/foods/food_models.dart';
import 'package:kalori/features/foods/food_providers.dart';
import 'package:kalori/features/foods/presentation/recipe_builder_page.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';

import 'foods_test_support.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  test('computeRecipeNutrition splits totals per serving and normalizes per 100 g', () {
    const oats = FoodItem(
      foodType: FoodType.global,
      foodId: 'oats',
      name: 'Oatmeal',
      kcal100g: 380,
      protein100g: 13,
      carb100g: 66,
      fat100g: 7,
      fiber100g: 10,
    );
    const milk = FoodItem(
      foodType: FoodType.global,
      foodId: 'milk',
      name: 'Susu sapi',
      kcal100g: 60,
      protein100g: 3,
      carb100g: 5,
      fat100g: 3,
    );

    // 100 g oats (380 kcal) + 200 g milk (120 kcal) = 300 g / 500 kcal -> 2 servings = 150 g / 250 kcal each.
    final result = computeRecipeNutrition(
      ingredients: const [
        RecipeIngredient(food: oats, grams: 100),
        RecipeIngredient(food: milk, grams: 200),
      ],
      servings: 2,
    );

    expect(result.totalGrams, 300);
    expect(result.totalKcal, 500);
    expect(result.servingGrams, 150);
    expect(result.servingKcal, 250);
    expect(result.servingProtein, closeTo(9.5, 1e-6));
    expect(result.servingFiber, closeTo(5.0, 1e-6));
    expect(result.kcal100g, closeTo(500 * 100 / 300, 1e-6));
  });

  testWidgets('RecipeBuilderPage builds a multi-ingredient recipe and saves to foods_user', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = SearchHarness();
    addTearDown(harness.dispose);
    await seedCatalog(harness.db);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(harness.db),
          currentUserIdProvider.overrideWithValue(foodsTestUserId),
          postWriteSyncTriggerProvider.overrideWithValue(
            () => harness.syncTriggers++,
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('id', 'ID'),
          supportedLocales: const [Locale('id', 'ID')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const RecipeBuilderPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('recipe-name')),
      'Nasi Ayam Bowl',
    );

    // Search & add Nasi putih (200 g -> 260 kcal).
    await tester.enterText(
      find.byKey(const Key('recipe-ingredient-search')),
      'nasi',
    );
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.byKey(const Key('recipe-result-$riceId')));
    await tester.enterText(find.byKey(const Key('recipe-grams-input')), '200');
    await tapAndSettle(tester, find.byKey(const Key('recipe-grams-confirm')));

    // Search & add Ayam goreng (100 g -> 300 kcal).
    await tester.enterText(
      find.byKey(const Key('recipe-ingredient-search')),
      'ayam',
    );
    await tester.pumpAndSettle();
    await tapAndSettle(
      tester,
      find.byKey(const Key('recipe-result-$chickenId')),
    );
    await tester.enterText(find.byKey(const Key('recipe-grams-input')), '100');
    await tapAndSettle(tester, find.byKey(const Key('recipe-grams-confirm')));

    // Default 2 servings: (260 + 300) / 2 = 280 kkal per serving (150 g).
    expect(find.byKey(const Key('recipe-preview-card')), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('recipe-per-serving-kcal')))
          .data,
      '280 kkal',
    );

    await tapAndSettle(tester, find.byKey(const Key('recipe-save')));
    expect(harness.syncTriggers, 1);

    final userFoods = await harness.db.select(harness.db.foodsUser).get();
    expect(userFoods, hasLength(1));
    final saved = userFoods.single;
    expect(saved.name, 'Nasi Ayam Bowl');
    expect(saved.kcal_100g, closeTo(186.67, 0.05));
    expect(jsonDecode(saved.servings), [
      {'label': 'porsi', 'grams': 150.0},
    ]);

    final outbox = await harness.db.select(harness.db.outbox).get();
    expect(outbox.any((row) => row.table_name == 'foods_user'), isTrue);
  });
}
