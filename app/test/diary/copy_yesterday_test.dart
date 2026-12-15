import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/db/db_dates.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:material_ui/material_ui.dart';

import 'diary_test_support.dart';

DateTime _dayBefore(DateTime day) => DateTime(day.year, day.month, day.day - 1);

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('id_ID');
  });

  testWidgets(
    'copies yesterday meal entries to today with derived snapshot and Undo soft deletes them',
    (tester) async {
      useTallSurface(tester);
      final harness = DiaryHarness();
      addTearDown(harness.dispose);
      await seedProfile(harness.db);
      final today = dayOnly(DateTime.now());
      final yesterday = _dayBefore(today);

      // Today already has breakfast, so the meal sections are rendered. Lunch
      // is empty today while yesterday had two lunch entries.
      await harness.writer.addEntry(
        userId: testUserId,
        name: 'Nasi putih',
        kcal100g: 100,
        protein100g: 2,
        carb100g: 20,
        qtyG: 100,
        meal: Meal.breakfast,
        loggedDate: today,
        foodId: riceId,
        portionLabel: '100 g',
      );
      final prevRice = await harness.writer.addEntry(
        userId: testUserId,
        name: 'Nasi putih',
        kcal100g: 100,
        protein100g: 2,
        carb100g: 20,
        qtyG: 150,
        meal: Meal.lunch,
        loggedDate: yesterday,
        foodType: FoodType.global,
        foodId: riceId,
        portionLabel: '1,5 centong',
      );
      final prevChicken = await harness.writer.addEntry(
        userId: testUserId,
        name: 'Ayam goreng',
        kcal100g: 200,
        protein100g: 10,
        carb100g: 0,
        fat100g: 5,
        qtyG: 80,
        meal: Meal.lunch,
        loggedDate: yesterday,
        foodType: FoodType.global,
        foodId: chickenId,
        portionLabel: '80 g',
      );
      await harness.writer.addEntry(
        userId: testUserId,
        name: 'Nasi putih',
        kcal100g: 100,
        qtyG: 100,
        meal: Meal.breakfast,
        loggedDate: yesterday,
        foodId: riceId,
        portionLabel: '100 g',
      );

      await tester.pumpWidget(harness.buildHome());
      await tester.pumpAndSettle();

      final lunchCopy = find.byKey(const Key('diary-copy-yesterday-lunch'));
      expect(lunchCopy, findsOneWidget);
      expect(
        find.byKey(const Key('diary-copy-yesterday-breakfast')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('diary-copy-yesterday-dinner')),
        findsNothing,
      );
      expect(find.text('Sama seperti kemarin · 2 item'), findsOneWidget);
      expect(find.byKey(const Key('diary-empty-lunch')), findsOneWidget);

      await tapAndSettle(tester, lunchCopy);
      expect(find.text('2 item disalin dari kemarin'), findsOneWidget);
      expect(harness.syncTriggers, 1);

      final todayEntries = await harness.db.entryDao.entriesForDate(
        testUserId,
        today,
      );
      final copiedLunch = todayEntries
          .where((row) => row.meal == Meal.lunch)
          .toList();
      expect(copiedLunch, hasLength(2));
      expect(
        copiedLunch.every((row) => row.loggedDate == dayKey(today)),
        isTrue,
      );
      expect(copiedLunch.map((row) => row.id), isNot(contains(prevRice.id)));
      expect(copiedLunch.map((row) => row.id), isNot(contains(prevChicken.id)));

      final copiedRice = copiedLunch.singleWhere(
        (row) => row.nameSnapshot == 'Nasi putih',
      );
      expect(copiedRice.qtyG, 150);
      expect(copiedRice.portionLabel, '1,5 centong');
      expect(copiedRice.kcal, closeTo(150, 1e-9));
      expect(copiedRice.protein, closeTo(3, 1e-9));
      expect(copiedRice.carb, closeTo(30, 1e-9));
      expect(copiedRice.foodType, FoodType.global);
      expect(copiedRice.foodId, riceId);
      expect(copiedRice.source, EntrySource.manual);

      final copiedChicken = copiedLunch.singleWhere(
        (row) => row.nameSnapshot == 'Ayam goreng',
      );
      expect(copiedChicken.qtyG, 80);
      expect(copiedChicken.portionLabel, '80 g');
      expect(copiedChicken.kcal, closeTo(160, 1e-9));
      expect(copiedChicken.protein, closeTo(8, 1e-9));
      expect(copiedChicken.fat, closeTo(4, 1e-9));
      expect(copiedChicken.foodId, chickenId);
      expect(copiedChicken.source, EntrySource.manual);

      // Originals stay untouched.
      final allEntries = await harness.db.select(harness.db.entries).get();
      final previousRows = allEntries.where(
        (row) => row.id == prevRice.id || row.id == prevChicken.id,
      );
      expect(previousRows.every((row) => row.deletedAt == null), isTrue);
      expect(
        previousRows.every((row) => row.loggedDate == dayKey(yesterday)),
        isTrue,
      );

      final outbox = await harness.db.select(harness.db.outbox).get();
      for (final copied in copiedLunch) {
        final row = outbox.singleWhere((item) => item.rowId == copied.id);
        expect(row.op, OutboxOp.insert);
      }

      // The lunch section is filled and the banner disappears.
      expect(find.byKey(const Key('diary-copy-yesterday-lunch')), findsNothing);
      expect(find.byKey(const Key('diary-empty-lunch')), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(const Key('diary-subtotal-lunch'))).data,
        '310 kkal',
      );

      // Undo soft deletes both copies, queues tombstones and brings the banner
      // back.
      await tapAndSettle(tester, find.byKey(const Key('snackbar-undo')));
      expect(harness.syncTriggers, 2);
      for (final copied in copiedLunch) {
        final after = await (harness.db.select(
          harness.db.entries,
        )..where((row) => row.id.equals(copied.id))).getSingle();
        expect(after.deletedAt, isNotNull);
        final out = await (harness.db.select(
          harness.db.outbox,
        )..where((row) => row.rowId.equals(copied.id))).getSingle();
        expect(out.op, OutboxOp.delete);
      }
      expect(
        find.byKey(const Key('diary-copy-yesterday-lunch')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'empty day with yesterday entries shows the copy rows and copies them',
    (tester) async {
      useTallSurface(tester);
      final harness = DiaryHarness();
      addTearDown(harness.dispose);
      await seedProfile(harness.db);
      final today = dayOnly(DateTime.now());
      final yesterday = _dayBefore(today);

      await harness.writer.addEntry(
        userId: testUserId,
        name: 'Nasi putih',
        kcal100g: 100,
        qtyG: 100,
        meal: Meal.lunch,
        loggedDate: yesterday,
        foodId: riceId,
        portionLabel: '100 g',
      );

      await tester.pumpWidget(harness.buildHome());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('diary-empty-state')), findsOneWidget);
      final copy = find.byKey(const Key('diary-copy-yesterday-lunch'));
      expect(copy, findsOneWidget);
      expect(find.text('Sama seperti kemarin · 1 item'), findsOneWidget);
      expect(
        find.byKey(const Key('diary-copy-yesterday-breakfast')),
        findsNothing,
      );

      await tapAndSettle(tester, copy);
      expect(find.text('1 item disalin dari kemarin'), findsOneWidget);
      expect(find.byKey(const Key('diary-empty-state')), findsNothing);
      final entries = await harness.db.entryDao.entriesForDate(
        testUserId,
        today,
      );
      expect(entries, hasLength(1));
      expect(entries.single.meal, Meal.lunch);
      expect(entries.single.loggedDate, dayKey(today));
      expect(entries.single.kcal, closeTo(100, 1e-9));
    },
  );

  testWidgets('no banner when yesterday is empty or the meal has entries', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);
    final today = dayOnly(DateTime.now());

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

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();

    for (final meal in Meal.values) {
      expect(
        find.byKey(Key('diary-copy-yesterday-${meal.name}')),
        findsNothing,
      );
    }
    expect(find.textContaining('Sama seperti kemarin'), findsNothing);
  });

  testWidgets('copy works on a past selected day using its previous day', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);
    final today = dayOnly(DateTime.now());
    final yesterday = _dayBefore(today);
    final dayBefore = _dayBefore(yesterday);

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
      name: 'Nasi putih',
      kcal100g: 100,
      qtyG: 120,
      meal: Meal.lunch,
      loggedDate: yesterday,
      foodId: riceId,
      portionLabel: '120 g',
    );
    await harness.writer.addEntry(
      userId: testUserId,
      name: 'Ayam goreng',
      kcal100g: 200,
      qtyG: 90,
      meal: Meal.dinner,
      loggedDate: dayBefore,
      foodId: chickenId,
      portionLabel: '90 g',
    );

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();
    await tapAndSettle(tester, find.byKey(const Key('diary-prev-day')));

    // Selected day is yesterday: its dinner is empty and the day before had a
    // dinner entry.
    final copy = find.byKey(const Key('diary-copy-yesterday-dinner'));
    expect(copy, findsOneWidget);
    expect(find.byKey(const Key('diary-copy-yesterday-lunch')), findsNothing);

    await tapAndSettle(tester, copy);
    final entries = await harness.db.entryDao.entriesForDate(
      testUserId,
      yesterday,
    );
    final dinners = entries.where((row) => row.meal == Meal.dinner).toList();
    expect(dinners, hasLength(1));
    expect(dinners.single.loggedDate, dayKey(yesterday));
    expect(dinners.single.qtyG, 90);
    expect(dinners.single.kcal, closeTo(180, 1e-9));
  });
}
