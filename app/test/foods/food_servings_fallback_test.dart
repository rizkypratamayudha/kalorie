import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:kalori/features/foods/food_models.dart';
import 'package:kalori/features/foods/food_providers.dart';
import 'package:kalori/features/foods/food_servings_fallback.dart';
import 'package:kalori/features/foods/presentation/portion_sheet.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';

import 'foods_test_support.dart';

FoodItem _item(String name, {String? category, List<FoodServing> servings = const []}) {
  return FoodItem(
    foodType: FoodType.global,
    foodId: 'id-$name',
    name: name,
    category: category,
    kcal100g: 150,
    servings: servings,
  );
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('suggestIndonesianServings', () {
    test('returns empty when explicit servings already exist', () {
      final food = _item(
        'Nasi',
        servings: const [FoodServing(label: 'piring', grams: 200)],
      );
      expect(suggestIndonesianServings(food), isEmpty);
    });

    test('suggests common Indonesian URT units by food name and category', () {
      expect(
        suggestIndonesianServings(_item('Ikan tongkol bakar')).first.label,
        'potong',
      );
      expect(
        suggestIndonesianServings(_item('Soto betawi')).first.label,
        'mangkuk',
      );
      expect(
        suggestIndonesianServings(_item('Es kopi susu')).first.label,
        'gelas',
      );
      expect(
        suggestIndonesianServings(_item('Minyak zaitun')).first.label,
        'sendok makan',
      );
      expect(
        suggestIndonesianServings(_item('Tumis kangkung')).first.label,
        'mangkuk',
      );
    });
  });

  testWidgets('PortionSheet offers fallback URT chip when food has no explicit servings', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = SearchHarness();
    addTearDown(harness.dispose);

    final fish = _item('Ikan tongkol bakar', category: 'Ikan/Kerang/Udang dll');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(harness.db),
          currentUserIdProvider.overrideWithValue(foodsTestUserId),
          postWriteSyncTriggerProvider.overrideWithValue(() {}),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('id', 'ID'),
          supportedLocales: const [Locale('id', 'ID')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => showPortionSheet(
                    context,
                    userId: foodsTestUserId,
                    food: fish,
                    initialMeal: Meal.lunch,
                    loggedDate: DateTime(2026, 12, 16),
                  ),
                  child: const Text('Buka'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tapAndSettle(tester, find.text('Buka'));
    expect(find.byKey(const Key('portion-unit-gram')), findsOneWidget);
    expect(find.byKey(const Key('portion-unit-potong')), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const Key('portion-unit-potong')));
    // Switching from 100 g to 80 g potong rounds to 1,5 potong (120 g) -> 180 kkal.
    expect(find.text('Total: 180 kkal'), findsOneWidget);

    // Quick-preset chip sets serving quantity in one tap (2 potong = 160 g -> 240 kkal).
    expect(find.byKey(const Key('portion-presets')), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('portion-preset-2')));
    expect(find.text('Total: 240 kkal'), findsOneWidget);
  });
}
