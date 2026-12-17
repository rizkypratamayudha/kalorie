import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:kalori/features/foods/food_models.dart';
import 'package:kalori/features/foods/food_providers.dart';
import 'package:kalori/features/foods/presentation/portion_sheet.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';

import '../diary/diary_test_support.dart';
import '../foods/foods_test_support.dart' as foods_support;

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('id_ID');
  });

  testWidgets('PortionSheet displays live scaled fiber when available', (
    tester,
  ) async {
    foods_support.useTallSurface(tester);
    final harness = foods_support.SearchHarness();
    addTearDown(harness.dispose);

    const oats = FoodItem(
      foodType: FoodType.global,
      foodId: 'oats-1',
      name: 'Oatmeal',
      kcal100g: 380,
      protein100g: 13,
      carb100g: 66,
      fat100g: 7,
      fiber100g: 10.6,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(harness.db),
          currentUserIdProvider.overrideWithValue(foods_support.foodsTestUserId),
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
                    userId: foods_support.foodsTestUserId,
                    food: oats,
                    initialMeal: Meal.breakfast,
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

    await foods_support.tapAndSettle(tester, find.text('Buka'));
    expect(find.byKey(const Key('portion-fiber')), findsOneWidget);
    expect(find.text('Serat 10,6 g'), findsOneWidget);

    // Increment by 10 g -> 110 g -> 11.66 g fiber.
    await foods_support.tapAndSettle(
      tester,
      find.byKey(const Key('portion-increment')),
    );
    expect(find.text('Serat 11,66 g'), findsOneWidget);
  });

  testWidgets('HomePage displays total daily fiber from linked foods', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);
    await harness.db.foodDao.upsertGlobalFoods([
      FoodsGlobalCompanion.insert(
        id: riceId,
        name: 'Beras merah',
        kcal_100g: 149,
        protein_100g: const Value(2.8),
        carb_100g: const Value(32.5),
        fat_100g: const Value(0.4),
        fiber_100g: const Value(3.5),
        source: FoodSource.tkpi,
      ),
    ]);

    await harness.writer.addEntry(
      userId: testUserId,
      name: 'Beras merah',
      kcal100g: 149,
      protein100g: 2.8,
      carb100g: 32.5,
      fat100g: 0.4,
      qtyG: 200,
      meal: Meal.lunch,
      loggedDate: DateTime.now(),
      foodType: FoodType.global,
      foodId: riceId,
    );

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('diary-fiber-summary')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('diary-fiber-value'))).data,
      '7 / 25 g',
    );
  });
}
