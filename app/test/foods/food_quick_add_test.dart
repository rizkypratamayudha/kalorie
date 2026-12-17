import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:material_ui/material_ui.dart';

import 'foods_test_support.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets(
    'one-tap quick-add logs the last portion with meal/date and Undo soft deletes it',
    (tester) async {
      useTallSurface(tester);
      final harness = SearchHarness();
      addTearDown(harness.dispose);
      await seedCatalog(harness.db);

      final previous = await harness.writer.addEntry(
        userId: foodsTestUserId,
        name: 'Nasi putih',
        kcal100g: 130,
        protein100g: 2.7,
        carb100g: 28.2,
        fat100g: 0.3,
        qtyG: 150,
        meal: Meal.lunch,
        loggedDate: DateTime(2026, 12, 14),
        foodType: FoodType.global,
        foodId: riceId,
        portionLabel: '1,5 centong',
      );

      await tester.pumpWidget(
        harness.build(
          meal: Meal.lunch,
          date: DateTime(2026, 12, 10),
          clock: () => DateTime(2026, 12, 15, 9),
        ),
      );
      await tester.pumpAndSettle();

      // Row tap still opens the portion sheet.
      await tapAndSettle(tester, find.byKey(Key('food-tile-global-$riceId')));
      expect(find.byKey(const Key('portion-sheet')), findsOneWidget);
      await tapAndSettle(tester, find.byKey(const Key('portion-close')));

      // The lime + logs directly, with no portion sheet.
      await tapAndSettle(
        tester,
        find.byKey(Key('food-quick-add-global-$riceId')),
      );
      expect(find.byKey(const Key('portion-sheet')), findsNothing);
      expect(find.text('Nasi putih 1,5 centong ditambahkan'), findsOneWidget);
      expect(find.byKey(const Key('food-search-session-bar')), findsOneWidget);
      expect(find.text('1 item dicatat'), findsOneWidget);
      expect(find.text('+195 kkal'), findsOneWidget);
      expect(harness.syncTriggers, 1);

      final entries = await harness.db.select(harness.db.entries).get();
      expect(entries, hasLength(2));
      final saved = entries.singleWhere((row) => row.id != previous.id);
      expect(saved.userId, foodsTestUserId);
      expect(saved.nameSnapshot, 'Nasi putih');
      expect(saved.qtyG, 150);
      expect(saved.portionLabel, '1,5 centong');
      expect(saved.kcal, closeTo(195, 1e-9));
      expect(saved.protein, closeTo(4.05, 1e-9));
      expect(saved.carb, closeTo(42.3, 1e-9));
      expect(saved.fat, closeTo(0.45, 1e-9));
      expect(saved.meal, Meal.lunch);
      expect(saved.loggedDate, '2026-12-10');
      expect(saved.foodType, FoodType.global);
      expect(saved.foodId, riceId);
      expect(saved.source, EntrySource.manual);

      final outbox = await harness.db.select(harness.db.outbox).get();
      final insertRow = outbox.singleWhere((row) => row.rowId == saved.id);
      expect(insertRow.table_name, 'entries');
      expect(insertRow.op, OutboxOp.insert);

      // Undo removes the new entry via soft delete and queues the tombstone.
      final undo = find.byKey(const Key('snackbar-undo'));
      expect(undo, findsOneWidget);
      await tapAndSettle(tester, undo);
      expect(harness.syncTriggers, 2);
      expect(find.byKey(const Key('food-search-session-bar')), findsNothing);

      final savedAfter = await (harness.db.select(
        harness.db.entries,
      )..where((row) => row.id.equals(saved.id))).getSingle();
      expect(savedAfter.deletedAt, isNotNull);
      final previousAfter = await (harness.db.select(
        harness.db.entries,
      )..where((row) => row.id.equals(previous.id))).getSingle();
      expect(previousAfter.deletedAt, isNull);

      final outboxAfter = await (harness.db.select(
        harness.db.outbox,
      )..where((row) => row.rowId.equals(saved.id))).getSingle();
      expect(outboxAfter.op, OutboxOp.delete);
    },
  );

  testWidgets('no history falls back to 100 g or the first serving', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = SearchHarness();
    addTearDown(harness.dispose);
    await seedCatalog(harness.db);
    await harness.db.favoriteDao.addFavorite(
      userId: foodsTestUserId,
      foodType: FoodType.global,
      foodId: chickenId,
    );
    await harness.db.favoriteDao.addFavorite(
      userId: foodsTestUserId,
      foodType: FoodType.global,
      foodId: riceId,
    );

    await tester.pumpWidget(
      harness.build(meal: Meal.dinner, date: DateTime(2026, 12, 11)),
    );
    await tester.pumpAndSettle();

    await tapAndSettle(
      tester,
      find.byKey(Key('food-quick-add-global-$chickenId')),
    );
    expect(find.text('Ayam goreng 100 g ditambahkan'), findsOneWidget);

    await tapAndSettle(
      tester,
      find.byKey(Key('food-quick-add-global-$riceId')),
    );
    expect(find.text('Nasi putih 1 centong ditambahkan'), findsOneWidget);

    final entries = await harness.db.select(harness.db.entries).get();
    expect(entries, hasLength(2));
    final chicken = entries.singleWhere((row) => row.foodId == chickenId);
    expect(chicken.qtyG, 100);
    expect(chicken.portionLabel, '100 g');
    expect(chicken.kcal, 300);
    expect(chicken.meal, Meal.dinner);
    expect(chicken.loggedDate, '2026-12-11');
    final rice = entries.singleWhere((row) => row.foodId == riceId);
    expect(rice.qtyG, 100);
    expect(rice.portionLabel, '1 centong');
    expect(rice.meal, Meal.dinner);
    expect(rice.loggedDate, '2026-12-11');
    expect(harness.syncTriggers, 2);
  });
}
