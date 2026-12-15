import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/ui/food_thumbnail.dart';
import 'package:material_ui/material_ui.dart';

import 'foods_test_support.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('typing filters global and user foods with source badges', (
    tester,
  ) async {
    final harness = SearchHarness();
    addTearDown(harness.dispose);
    await seedCatalog(harness.db);
    await seedUserFood(harness.db);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('food-search-page')), findsOneWidget);

    await searchFor(tester, 'nasi');

    expect(find.text('Nasi putih'), findsOneWidget);
    expect(find.text('Nasi uduk rumahan'), findsOneWidget);
    expect(find.text('Ayam goreng'), findsNothing);
    expect(find.text('TKPI'), findsOneWidget);
    expect(find.text('Buatan saya'), findsOneWidget);
    expect(find.byType(FoodThumbnail), findsNWidgets(2));
    expect(find.text('130 kkal / 100 g'), findsOneWidget);
    expect(find.text('180 kkal / 100 g'), findsOneWidget);

    // The user's own food is listed before catalog matches.
    expect(
      tester.getTopLeft(find.text('Nasi uduk rumahan')).dy,
      lessThan(tester.getTopLeft(find.text('Nasi putih')).dy),
    );

    // Searches are local and case-insensitive.
    await searchFor(tester, 'AYAM');
    expect(find.text('Ayam goreng'), findsOneWidget);
    expect(find.text('Nasi putih'), findsNothing);
  });

  testWidgets('empty query shows favorites, recents and custom CTA', (
    tester,
  ) async {
    final harness = SearchHarness();
    addTearDown(harness.dispose);
    await seedCatalog(harness.db);
    await seedUserFood(
      harness.db,
      id: 'food-user-2',
      name: 'Sambal rumahan',
      kcal100g: 90,
    );
    final writer = harness.writer;
    await harness.db.favoriteDao.addFavorite(
      userId: foodsTestUserId,
      foodType: FoodType.global,
      foodId: riceId,
    );
    // Favorites pointing to a missing food are skipped silently.
    await harness.db.favoriteDao.addFavorite(
      userId: foodsTestUserId,
      foodType: FoodType.global,
      foodId: 'missing-food',
    );
    await writer.addEntry(
      userId: foodsTestUserId,
      name: 'Ayam goreng',
      kcal100g: 300,
      qtyG: 100,
      meal: Meal.lunch,
      loggedDate: DateTime(2026, 12, 15),
      foodId: chickenId,
    );
    await writer.addEntry(
      userId: foodsTestUserId,
      name: 'Ayam goreng',
      kcal100g: 300,
      qtyG: 90,
      meal: Meal.dinner,
      loggedDate: DateTime(2026, 12, 14),
      foodId: chickenId,
    );

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    expect(find.text('Favorit'), findsOneWidget);
    expect(find.text('Terakhir'), findsOneWidget);
    expect(find.text('Nasi putih'), findsOneWidget);
    expect(find.text('Ayam goreng'), findsOneWidget); // deduplicated
    expect(find.text('Sambal rumahan'), findsNothing);
    expect(find.byKey(const Key('favorites-empty-hint')), findsNothing);
    expect(find.byKey(const Key('recents-empty-hint')), findsNothing);
    expect(find.text('Tambah makanan sendiri'), findsOneWidget);
  });

  testWidgets('empty sections show short hints instead of blank areas', (
    tester,
  ) async {
    final harness = SearchHarness();
    addTearDown(harness.dispose);
    await seedCatalog(harness.db);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('favorites-empty-hint')), findsOneWidget);
    expect(find.byKey(const Key('recents-empty-hint')), findsOneWidget);
    expect(find.textContaining('Belum ada favorit'), findsOneWidget);
    expect(find.textContaining('Belum ada makanan terakhir'), findsOneWidget);
    expect(find.text('Tambah makanan sendiri'), findsOneWidget);
  });

  testWidgets('no matches shows the empty state with custom food CTA', (
    tester,
  ) async {
    final harness = SearchHarness();
    addTearDown(harness.dispose);
    await seedCatalog(harness.db);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    await searchFor(tester, 'pizza');

    expect(find.text('Makanan tidak ditemukan'), findsOneWidget);
    expect(find.byKey(const Key('food-empty-add-custom')), findsOneWidget);
    expect(find.text('Tambah makanan sendiri'), findsOneWidget);
  });

  testWidgets(
    'favorite toggle writes favorite + outbox and updates results and browse',
    (tester) async {
      final harness = SearchHarness();
      addTearDown(harness.dispose);
      await seedCatalog(harness.db);

      await tester.pumpWidget(harness.build());
      await tester.pumpAndSettle();
      await searchFor(tester, 'nasi');

      // Add favorite from the search result.
      final star = find.byKey(const Key('favorite-global-$riceId'));
      expect(
        find.descendant(
          of: star,
          matching: find.byIcon(Icons.star_border_rounded),
        ),
        findsOneWidget,
      );

      await tapAndSettle(tester, star);
      expect(harness.syncTriggers, 1);
      expect(
        await harness.db.favoriteDao.isFavorite(
          userId: foodsTestUserId,
          foodType: FoodType.global,
          foodId: riceId,
        ),
        isTrue,
      );
      expect(
        find.descendant(of: star, matching: find.byIcon(Icons.star_rounded)),
        findsOneWidget,
      );
      var favoriteOutbox = await (harness.db.select(
        harness.db.outbox,
      )..where((row) => row.table_name.equals('favorites'))).get();
      expect(favoriteOutbox, hasLength(1));
      expect(favoriteOutbox.single.op, OutboxOp.insert);
      final insertPayload =
          jsonDecode(favoriteOutbox.single.payload) as Map<String, dynamic>;
      expect(insertPayload['user_id'], foodsTestUserId);
      expect(insertPayload['food_type'], 'global');
      expect(insertPayload['food_id'], riceId);

      // Clearing the query shows the new favorite in the Favorit section.
      await tapAndSettle(tester, find.byKey(const Key('food-search-clear')));
      expect(find.text('Favorit'), findsOneWidget);
      expect(find.text('Nasi putih'), findsOneWidget);
      expect(find.byKey(const Key('favorites-empty-hint')), findsNothing);

      // Remove favorite from the Favorit section.
      await tapAndSettle(
        tester,
        find.byKey(const Key('favorite-global-$riceId')),
      );
      expect(harness.syncTriggers, 2);
      expect(
        await harness.db.favoriteDao.isFavorite(
          userId: foodsTestUserId,
          foodType: FoodType.global,
          foodId: riceId,
        ),
        isFalse,
      );
      expect(find.byKey(const Key('favorites-empty-hint')), findsOneWidget);
      favoriteOutbox = await (harness.db.select(
        harness.db.outbox,
      )..where((row) => row.table_name.equals('favorites'))).get();
      expect(favoriteOutbox, hasLength(1));
      expect(favoriteOutbox.single.op, OutboxOp.delete);
    },
  );

  testWidgets('tapping a food opens the portion sheet with the query meal', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = SearchHarness();
    addTearDown(harness.dispose);
    await seedCatalog(harness.db);

    await tester.pumpWidget(
      harness.build(meal: Meal.dinner, date: DateTime(2026, 12, 10)),
    );
    await tester.pumpAndSettle();
    await searchFor(tester, 'ayam');

    await tapAndSettle(tester, find.text('Ayam goreng'));
    expect(find.byKey(const Key('portion-sheet')), findsOneWidget);
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const Key('portion-meal-dinner')))
          .selected,
      isTrue,
    );

    await tapAndSettle(tester, find.byKey(const Key('portion-save')));
    expect(harness.syncTriggers, 1);
    // Stays on search with a confirmation snackbar.
    expect(find.byKey(const Key('food-search-page')), findsOneWidget);
    expect(find.text('Ayam goreng 100 g ditambahkan'), findsOneWidget);

    final entries = await harness.db.select(harness.db.entries).get();
    final saved = entries.single;
    expect(saved.userId, foodsTestUserId);
    expect(saved.nameSnapshot, 'Ayam goreng');
    expect(saved.qtyG, 100);
    expect(saved.kcal, 300);
    expect(saved.protein, 25);
    expect(saved.fat, 20);
    expect(saved.meal, Meal.dinner);
    expect(saved.loggedDate, '2026-12-10');
    expect(saved.portionLabel, '100 g');
    expect(saved.foodType, FoodType.global);
    expect(saved.foodId, chickenId);
    expect(saved.source, EntrySource.manual);
  });

  testWidgets('custom food CTA saves a user food that appears in results', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = SearchHarness();
    addTearDown(harness.dispose);
    await seedCatalog(harness.db);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    await tapAndSettle(tester, find.byKey(const Key('food-add-custom')));
    expect(find.byKey(const Key('custom-food-page')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('custom-food-name')),
      'Tempe buatan',
    );
    await tester.enterText(find.byKey(const Key('custom-food-kcal')), '190');
    await tester.enterText(find.byKey(const Key('custom-food-protein')), '18');
    await tapAndSettle(tester, find.byKey(const Key('custom-food-save')));

    expect(harness.syncTriggers, 1);
    expect(find.byKey(const Key('food-search-page')), findsOneWidget);
    expect(find.text('190 kkal / 100 g'), findsOneWidget);
    expect(find.text('Buatan saya'), findsOneWidget);

    final userRows = await harness.db.foodDao.searchUserFoods(
      foodsTestUserId,
      'tempe',
    );
    expect(userRows, hasLength(1));
    expect(
      find.byKey(Key('food-tile-user-${userRows.single.id}')),
      findsOneWidget,
    );

    final outbox = await harness.db.select(harness.db.outbox).get();
    expect(outbox, hasLength(1));
    expect(outbox.single.table_name, 'foods_user');
    expect(outbox.single.rowId, userRows.single.id);
    expect(outbox.single.op, OutboxOp.insert);
  });

  testWidgets(
    'user food results have an edit button that opens edit mode and refreshes on return',
    (tester) async {
      useTallSurface(tester);
      final harness = SearchHarness();
      addTearDown(harness.dispose);
      await seedCatalog(harness.db);
      await seedUserFood(harness.db);

      await tester.pumpWidget(harness.build());
      await tester.pumpAndSettle();
      await searchFor(tester, 'nasi');

      expect(find.byKey(const Key('food-edit-$userFoodId')), findsOneWidget);
      expect(find.byKey(const Key('food-edit-$riceId')), findsNothing);

      await tapAndSettle(
        tester,
        find.byKey(const Key('food-edit-$userFoodId')),
      );
      expect(find.byKey(const Key('custom-food-page')), findsOneWidget);
      expect(find.text('Ubah makanan'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('custom-food-name')),
        'Nasi uduk spesial',
      );
      await tapAndSettle(tester, find.byKey(const Key('custom-food-save')));

      expect(find.byKey(const Key('food-search-page')), findsOneWidget);
      expect(find.text('Nasi uduk spesial'), findsOneWidget);
      expect(find.text('Nasi uduk rumahan'), findsNothing);
      expect(harness.syncTriggers, 1);
    },
  );

  testWidgets('without a session the search page shows a safe placeholder', (
    tester,
  ) async {
    final harness = SearchHarness(userId: null);
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    expect(find.text('Sesi berakhir'), findsOneWidget);
    expect(find.byKey(const Key('food-search-field')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
