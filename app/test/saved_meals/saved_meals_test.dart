import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/features/saved_meals/saved_meals_providers.dart';
import 'package:material_ui/material_ui.dart';

import '../diary/diary_test_support.dart';
import '../foods/foods_test_support.dart' as foods_support;

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('id_ID');
  });

  testWidgets('saving a meal preset from Home persists it in local meta', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);

    final today = DateTime.now();
    await harness.writer.addEntry(
      userId: testUserId,
      name: 'Nasi putih',
      kcal100g: 130,
      protein100g: 2.7,
      carb100g: 28,
      qtyG: 150,
      meal: Meal.breakfast,
      loggedDate: today,
    );
    await harness.writer.addEntry(
      userId: testUserId,
      name: 'Telur rebus',
      kcal100g: 155,
      protein100g: 13,
      fat100g: 11,
      qtyG: 100,
      meal: Meal.breakfast,
      loggedDate: today,
    );

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();

    final saveBtn = find.byKey(const Key('diary-save-meal-breakfast'));
    expect(saveBtn, findsOneWidget);
    await tester.ensureVisible(saveBtn);
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('save-meal-name-input')),
      'Sarapan Juara',
    );
    await tester.tap(find.byKey(const Key('save-meal-confirm')));
    await tester.pumpAndSettle();

    expect(find.text('Paket "Sarapan Juara" tersimpan'), findsOneWidget);
    final raw = await harness.db.syncDao.getMeta(savedMealsMetaKey(testUserId));
    expect(raw, isNotNull);
    expect(raw, contains('Sarapan Juara'));
    expect(raw, contains('Telur rebus'));
  });

  testWidgets(
    'FoodSearchPage logs a saved meal in one tap, supports batch Undo, and deletes presets',
    (tester) async {
      foods_support.useTallSurface(tester);
      final harness = foods_support.SearchHarness();
      addTearDown(harness.dispose);
      await foods_support.seedCatalog(harness.db);

      final repo = SavedMealsRepository(harness.db, harness.writer);
      final e1 = await harness.writer.addEntry(
        userId: foods_support.foodsTestUserId,
        name: 'Nasi putih',
        kcal100g: 130,
        protein100g: 3,
        carb100g: 28,
        qtyG: 150,
        meal: Meal.breakfast,
        loggedDate: DateTime(2026, 12, 14),
      );
      final e2 = await harness.writer.addEntry(
        userId: foods_support.foodsTestUserId,
        name: 'Ayam bakar',
        kcal100g: 220,
        protein100g: 26,
        fat100g: 12,
        qtyG: 100,
        meal: Meal.breakfast,
        loggedDate: DateTime(2026, 12, 14),
      );
      final preset = await repo.saveFromEntries(
        userId: foods_support.foodsTestUserId,
        name: 'Paket Warteg',
        entries: [e1, e2],
      );

      await tester.pumpWidget(
        harness.build(
          meal: Meal.lunch,
          date: DateTime(2026, 12, 16),
          clock: () => DateTime(2026, 12, 16, 12),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Paket makan'), findsOneWidget);
      expect(find.byKey(Key('saved-meal-row-${preset.id}')), findsOneWidget);
      expect(find.text('Paket Warteg'), findsOneWidget);

      // 1-tap log all items into Meal.lunch on 2026-12-16.
      await foods_support.tapAndSettle(
        tester,
        find.byKey(Key('saved-meal-log-${preset.id}')),
      );
      expect(
        find.text('Paket "Paket Warteg" (2 item) ditambahkan'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('food-search-session-bar')), findsOneWidget);
      expect(find.text('2 item dicatat'), findsOneWidget);
      expect(harness.syncTriggers, 1);

      final entriesAfter = await harness.db.select(harness.db.entries).get();
      final loggedToday = entriesAfter
          .where((e) => e.loggedDate == '2026-12-16' && e.deletedAt == null)
          .toList();
      expect(loggedToday, hasLength(2));
      expect(loggedToday.every((e) => e.meal == Meal.lunch), isTrue);

      // Batch Undo soft-deletes both entries and hides session bar.
      await foods_support.tapAndSettle(
        tester,
        find.byKey(const Key('snackbar-undo')),
      );
      expect(harness.syncTriggers, 2);
      expect(find.byKey(const Key('food-search-session-bar')), findsNothing);
      final liveTodayAfterUndo = (await harness.db.select(harness.db.entries).get())
          .where((e) => e.loggedDate == '2026-12-16' && e.deletedAt == null)
          .toList();
      expect(liveTodayAfterUndo, isEmpty);

      // Delete preset removes it from the list.
      await foods_support.tapAndSettle(
        tester,
        find.byKey(Key('saved-meal-delete-${preset.id}')),
      );
      expect(find.byKey(Key('saved-meal-row-${preset.id}')), findsNothing);
    },
  );
}
