import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/auth/auth_providers.dart';
import 'package:kalori/core/db/db_dates.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/features/diary/presentation/home_page.dart';
import 'package:kalori/features/foods/food_format.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';

import 'diary_test_support.dart';

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('id_ID');
  });

  testWidgets('placeholder without persistence does not read the database', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        authGuardEnabledProvider.overrideWithValue(false),
        currentUserIdProvider.overrideWithValue(testUserId),
        appDatabaseProvider.overrideWith((ref) {
          throw StateError('database must not be read');
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: wrapTestApp(const HomePage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('home-page')), findsOneWidget);
    expect(find.text('Hari ini'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty day shows ring, macros and the breakfast CTA', (
    tester,
  ) async {
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('home-page')), findsOneWidget);
    expect(find.text('Hari ini'), findsWidgets);
    expect(find.byKey(const Key('diary-empty-state')), findsOneWidget);
    expect(find.text('Belum ada catatan'), findsOneWidget);
    expect(find.text('Catat sarapan'), findsOneWidget);
    expect(find.text('Protein'), findsOneWidget);
    expect(find.text('Karbo'), findsOneWidget);
    expect(find.text('Lemak'), findsOneWidget);
    expect(find.text('0 / 2.000'), findsOneWidget);
    expect(find.text('Sisa 2.000 kkal hari ini'), findsOneWidget);
  });

  testWidgets('seeded entries drive ring, macros and meal subtotals', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);
    await seedFoods(harness.db);
    final today = DateTime.now();

    await harness.writer.addEntry(
      userId: testUserId,
      name: 'Nasi putih',
      kcal100g: 100,
      protein100g: 2,
      carb100g: 20,
      qtyG: 150,
      meal: Meal.breakfast,
      loggedDate: today,
      foodType: FoodType.global,
      foodId: riceId,
      portionLabel: '1,5 centong',
    );
    await harness.writer.addEntry(
      userId: testUserId,
      name: 'Ayam goreng',
      kcal100g: 200,
      protein100g: 10,
      fat100g: 5,
      qtyG: 100,
      meal: Meal.lunch,
      loggedDate: today,
      foodId: chickenId,
      portionLabel: '100 g',
    );
    await harness.writer.addEntry(
      userId: testUserId,
      name: 'Nasi putih',
      kcal100g: 100,
      protein100g: 2,
      carb100g: 20,
      qtyG: 50,
      meal: Meal.snack,
      loggedDate: today,
      foodId: riceId,
      portionLabel: '50 g',
    );

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();

    String subtotal(Meal meal) => tester
        .widget<Text>(find.byKey(Key('diary-subtotal-${meal.name}')))
        .data!;

    expect(subtotal(Meal.breakfast), '150 kkal');
    expect(subtotal(Meal.lunch), '200 kkal');
    expect(subtotal(Meal.dinner), '0 kkal');
    expect(subtotal(Meal.snack), '50 kkal');

    expect(find.text('Nasi putih'), findsNWidgets(2));
    expect(find.text('Ayam goreng'), findsOneWidget);
    expect(find.text('1,5 centong'), findsOneWidget);
    expect(find.text('100 g'), findsOneWidget);
    expect(find.text('50 g'), findsOneWidget);

    // 400 consumed of 2000 target.
    expect(find.text('1.600'), findsOneWidget);
    expect(find.text('400 / 2.000'), findsOneWidget);
    expect(find.text('Sisa 1.600 kkal hari ini'), findsOneWidget);

    // 14 P / 40 C / 5 F.
    expect(find.text('14 / 100 g'), findsOneWidget);
    expect(find.text('40 / 250 g'), findsOneWidget);
    expect(find.text('5 / 60 g'), findsOneWidget);

    expect(find.byKey(const Key('diary-empty-dinner')), findsOneWidget);
    expect(find.byKey(const Key('diary-empty-state')), findsNothing);
  });

  testWidgets('over-target copy stays neutral and non-shaming', (tester) async {
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);
    await seedFoods(harness.db);
    await harness.writer.addEntry(
      userId: testUserId,
      name: 'Ayam goreng',
      kcal100g: 200,
      qtyG: 1100,
      meal: Meal.dinner,
      loggedDate: DateTime.now(),
      foodId: chickenId,
    );

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();

    // 2200 consumed of 2000 target.
    expect(
      find.text('Hari ini 2.200 kkal. Besok kita mulai lagi.'),
      findsOneWidget,
    );
  });

  testWidgets('editing an entry from the dashboard rescales the snapshot', (
    tester,
  ) async {
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);
    await seedFoods(harness.db);
    final entry = await harness.writer.addEntry(
      userId: testUserId,
      name: 'Nasi putih',
      kcal100g: 100,
      protein100g: 2,
      carb100g: 20,
      qtyG: 100,
      meal: Meal.breakfast,
      loggedDate: DateTime.now(),
      foodId: riceId,
      portionLabel: '1 centong',
    );

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();

    await tapAndSettle(tester, find.byKey(Key('diary-entry-${entry.id}')));
    expect(find.byKey(const Key('portion-sheet')), findsOneWidget);
    // The stored "1 centong" label preselects the centong serving (100 g).
    expect(
      tester.widget<Text>(find.byKey(const Key('portion-quantity'))).data,
      '1',
    );

    await tapAndSettle(tester, find.byKey(const Key('portion-increment')));
    expect(
      tester.widget<Text>(find.byKey(const Key('portion-total'))).data,
      'Total: 150 kkal',
    );

    await tapAndSettle(tester, find.byKey(const Key('portion-save')));
    await tester.pumpAndSettle();

    expect(harness.syncTriggers, 1);
    final updated = await (harness.db.select(
      harness.db.entries,
    )..where((row) => row.id.equals(entry.id))).getSingle();
    expect(updated.qtyG, 150);
    expect(updated.kcal, 150);
    expect(updated.protein, 3);
    expect(updated.carb, 30);
    expect(updated.portionLabel, '1,5 centong');
    expect(updated.meal, Meal.breakfast);
    expect(updated.foodId, riceId);
    expect(updated.createdAt, entry.createdAt);

    expect(
      tester
          .widget<Text>(find.byKey(const Key('diary-subtotal-breakfast')))
          .data,
      '150 kkal',
    );
    expect(find.text('Perubahan tersimpan'), findsOneWidget);
  });

  testWidgets('deleting an entry confirms, soft deletes and refreshes totals', (
    tester,
  ) async {
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);
    await seedFoods(harness.db);
    final entry = await harness.writer.addEntry(
      userId: testUserId,
      name: 'Nasi putih',
      kcal100g: 100,
      qtyG: 100,
      meal: Meal.breakfast,
      loggedDate: DateTime.now(),
      foodId: riceId,
      portionLabel: '100 g',
    );

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.byKey(Key('diary-entry-${entry.id}')));

    // Cancel keeps the entry.
    await tapAndSettle(tester, find.byKey(const Key('portion-delete')));
    expect(find.text('Hapus catatan?'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('portion-delete-cancel')));
    expect(find.byKey(const Key('portion-sheet')), findsOneWidget);

    // Confirm deletes.
    await tapAndSettle(tester, find.byKey(const Key('portion-delete')));
    await tapAndSettle(tester, find.byKey(const Key('portion-delete-confirm')));
    await tester.pumpAndSettle();

    expect(harness.syncTriggers, 1);
    final stored = await (harness.db.select(
      harness.db.entries,
    )..where((row) => row.id.equals(entry.id))).getSingle();
    expect(stored.deletedAt, isNotNull);

    final outbox = await (harness.db.select(
      harness.db.outbox,
    )..where((row) => row.rowId.equals(entry.id))).get();
    expect(outbox, hasLength(1));
    expect(outbox.single.op, OutboxOp.delete);

    expect(find.byKey(const Key('portion-sheet')), findsNothing);
    expect(find.byKey(const Key('diary-empty-state')), findsOneWidget);
    expect(find.text('Catatan dihapus'), findsOneWidget);
  });

  testWidgets('date navigation shows other days and disables next at today', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);
    await seedFoods(harness.db);
    final today = dayOnly(DateTime.now());
    final yesterday = DateTime(today.year, today.month, today.day - 1);

    await harness.writer.addEntry(
      userId: testUserId,
      name: 'Nasi putih',
      kcal100g: 100,
      qtyG: 100,
      meal: Meal.breakfast,
      loggedDate: today,
      foodId: riceId,
      portionLabel: '100 g',
    );
    await harness.writer.addEntry(
      userId: testUserId,
      name: 'Ayam goreng',
      kcal100g: 200,
      qtyG: 150,
      meal: Meal.lunch,
      loggedDate: yesterday,
      foodId: chickenId,
      portionLabel: '150 g',
    );

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();

    String dayLabel() =>
        tester.widget<Text>(find.byKey(const Key('diary-day-label'))).data!;
    IconButton nextButton() =>
        tester.widget<IconButton>(find.byKey(const Key('diary-next-day')));

    expect(dayLabel(), 'Hari ini');
    expect(nextButton().onPressed, isNull);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('diary-subtotal-breakfast')))
          .data,
      '100 kkal',
    );

    await tapAndSettle(tester, find.byKey(const Key('diary-prev-day')));
    expect(dayLabel(), formatDiaryDate(yesterday));
    expect(nextButton().onPressed, isNotNull);
    expect(
      tester.widget<Text>(find.byKey(const Key('diary-subtotal-lunch'))).data,
      '300 kkal',
    );
    expect(find.text('Ayam goreng'), findsOneWidget);
    expect(find.byKey(const Key('diary-empty-breakfast')), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const Key('diary-next-day')));
    expect(dayLabel(), 'Hari ini');
    expect(nextButton().onPressed, isNull);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('diary-subtotal-breakfast')))
          .data,
      '100 kkal',
    );
  });

  testWidgets(
    'three-tap flow: CTA -> search -> portion -> Simpan updates home',
    (tester) async {
      final harness = DiaryHarness();
      addTearDown(harness.dispose);
      await seedProfile(harness.db);
      await seedFoods(harness.db);

      await tester.pumpWidget(harness.buildHomeWithRouter());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('diary-empty-state')), findsOneWidget);

      await tapAndSettle(tester, find.byKey(const Key('diary-empty-cta')));
      expect(find.byKey(const Key('food-search-page')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('food-search-field')),
        'nasi',
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpAndSettle();
      expect(find.text('Nasi putih'), findsOneWidget);

      // Tap 1: food tile opens the portion sheet with a sensible default.
      await tapAndSettle(tester, find.text('Nasi putih'));
      expect(find.byKey(const Key('portion-sheet')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('portion-quantity'))).data,
        '100',
      );
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const Key('portion-meal-breakfast')))
            .selected,
        isTrue,
      );

      // Tap 2: Simpan.
      await tapAndSettle(tester, find.byKey(const Key('portion-save')));
      expect(harness.syncTriggers, 1);
      expect(find.text('Nasi putih 100 g ditambahkan'), findsOneWidget);

      await tapAndSettle(tester, find.byKey(const Key('food-search-back')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('diary-empty-state')), findsNothing);
      expect(find.text('Nasi putih'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('diary-subtotal-breakfast')))
            .data,
        '100 kkal',
      );

      final entries = await harness.db.select(harness.db.entries).get();
      expect(entries, hasLength(1));
      final saved = entries.single;
      expect(saved.nameSnapshot, 'Nasi putih');
      expect(saved.qtyG, 100);
      expect(saved.portionLabel, '100 g');
      expect(saved.meal, Meal.breakfast);
      expect(saved.loggedDate, dayKey(DateTime.now()));
      expect(saved.foodType, FoodType.global);
      expect(saved.foodId, riceId);
      expect(saved.source, EntrySource.manual);
    },
  );
}
