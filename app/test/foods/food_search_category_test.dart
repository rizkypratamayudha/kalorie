import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/ui/food_thumbnail.dart';
import 'package:material_ui/material_ui.dart';

import 'foods_test_support.dart';

Future<void> seedGroupedCatalog(AppDatabase db) async {
  await seedCatalog(db);
  await db.foodDao.upsertGlobalFoods([
    FoodsGlobalCompanion.insert(
      id: 'food-rice-raw',
      name: 'Beras giling, mentah',
      kcal_100g: 360,
      category: const Value('Serealia'),
      source: FoodSource.tkpi,
    ),
    FoodsGlobalCompanion.insert(
      id: 'food-bread',
      name: 'Roti putih',
      kcal_100g: 248,
      category: const Value('Serealia'),
      source: FoodSource.tkpi,
    ),
    FoodsGlobalCompanion.insert(
      id: 'food-spinach',
      name: 'Bayam, segar',
      kcal_100g: 23,
      category: const Value('Sayuran'),
      source: FoodSource.tkpi,
    ),
    FoodsGlobalCompanion.insert(
      id: 'food-banana',
      name: 'Pisang, segar',
      kcal_100g: 89,
      category: const Value('Buah'),
      source: FoodSource.tkpi,
    ),
    FoodsGlobalCompanion.insert(
      id: 'food-cracker',
      name: 'Kerupuk',
      kcal_100g: 480,
      category: const Value('Konfeksioneri'),
      source: FoodSource.tkpi,
    ),
    FoodsGlobalCompanion.insert(
      id: 'food-coffee',
      name: 'Kopi bubuk instant',
      kcal_100g: 300,
      category: const Value('Konfeksioneri'),
      source: FoodSource.tkpi,
    ),
    FoodsGlobalCompanion.insert(
      id: 'food-sambal',
      name: 'Sambal',
      kcal_100g: 200,
      category: const Value('Bumbu'),
      source: FoodSource.tkpi,
    ),
  ]);
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('shows all category chips under Scan/Foto with Semua selected', (
    tester,
  ) async {
    final harness = SearchHarness();
    addTearDown(harness.dispose);
    await seedCatalog(harness.db);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('food-category-scroll')), findsOneWidget);
    for (final key in [
      'all',
      'staple',
      'protein',
      'vegetable',
      'fruit',
      'snack',
      'drink',
      'seasoning',
    ]) {
      expect(find.byKey(Key('food-category-$key')), findsOneWidget);
    }
    for (final label in [
      'Semua',
      'Makanan pokok',
      'Lauk & protein',
      'Sayur',
      'Buah',
      'Camilan',
      'Minuman',
      'Bumbu',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const Key('food-category-all')))
          .selected,
      isTrue,
    );
    // Semua + empty query keeps the Favorit/Terakhir browse view.
    expect(find.text('Favorit'), findsOneWidget);
    expect(find.text('Terakhir'), findsOneWidget);
  });

  testWidgets(
    'empty query + group chip replaces browse with alphabetical group list',
    (tester) async {
      useTallSurface(tester);
      final harness = SearchHarness();
      addTearDown(harness.dispose);
      await seedGroupedCatalog(harness.db);
      await seedUserFood(harness.db);

      await tester.pumpWidget(harness.build());
      await tester.pumpAndSettle();

      await tapAndSettle(tester, find.byKey(const Key('food-category-staple')));

      expect(find.byKey(const Key('food-category-list')), findsOneWidget);
      expect(find.text('Favorit'), findsNothing);
      expect(find.text('Terakhir'), findsNothing);
      expect(find.text('Beras giling, mentah'), findsOneWidget);
      expect(find.text('Nasi putih'), findsOneWidget);
      expect(find.text('Nasi uduk rumahan'), findsOneWidget);
      expect(find.text('Roti putih'), findsOneWidget);
      expect(find.text('Ayam goreng'), findsNothing);
      expect(find.text('Bayam, segar'), findsNothing);

      // Alphabetical order across catalog and user foods.
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      expect(top('Beras giling, mentah'), lessThan(top('Nasi putih')));
      expect(top('Nasi putih'), lessThan(top('Nasi uduk rumahan')));
      expect(top('Nasi uduk rumahan'), lessThan(top('Roti putih')));

      // Thumbnails and source badges are present like search results.
      expect(find.byType(FoodThumbnail), findsNWidgets(4));
      expect(find.text('TKPI'), findsNWidgets(3));
      expect(find.text('Buatan saya'), findsOneWidget);

      // Favorite toggle still works from the filtered list.
      final star = find.byKey(Key('favorite-global-$riceId'));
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

      // Tapping a row opens the portion sheet for that food.
      await tapAndSettle(tester, find.text('Nasi putih'));
      expect(find.byKey(const Key('portion-sheet')), findsOneWidget);
      expect(find.byKey(const Key('portion-food-name')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('portion-food-name'))).data,
        'Nasi putih',
      );
    },
  );

  testWidgets(
    'selected group filters query results and survives query changes',
    (tester) async {
      useTallSurface(tester);
      final harness = SearchHarness();
      addTearDown(harness.dispose);
      await seedGroupedCatalog(harness.db);
      await seedUserFood(harness.db);

      await tester.pumpWidget(harness.build());
      await tester.pumpAndSettle();

      await searchFor(tester, 'ayam');
      expect(find.text('Ayam goreng'), findsOneWidget);

      await tapAndSettle(
        tester,
        find.byKey(const Key('food-category-protein')),
      );
      expect(find.text('Ayam goreng'), findsOneWidget);

      // Query changes keep the protein filter, so bayam has no matches.
      await searchFor(tester, 'bayam');
      expect(find.text('Bayam, segar'), findsNothing);
      expect(find.text('Belum ada makanan di kategori ini'), findsOneWidget);
      expect(find.text('Makanan tidak ditemukan'), findsNothing);

      // Switching group keeps the current query.
      await tapAndSettle(
        tester,
        find.byKey(const Key('food-category-vegetable')),
      );
      expect(find.text('Bayam, segar'), findsOneWidget);

      await searchFor(tester, 'nasi');
      expect(find.text('Nasi putih'), findsNothing);
      expect(find.text('Belum ada makanan di kategori ini'), findsOneWidget);

      await tapAndSettle(tester, find.byKey(const Key('food-category-staple')));
      expect(find.text('Nasi putih'), findsOneWidget);
      expect(find.text('Nasi uduk rumahan'), findsOneWidget);
      expect(find.text('Beras giling, mentah'), findsNothing);

      // Clearing the query keeps the group filter and shows its browse list.
      await tapAndSettle(tester, find.byKey(const Key('food-search-clear')));
      expect(find.byKey(const Key('food-category-list')), findsOneWidget);
      expect(find.text('Beras giling, mentah'), findsOneWidget);
      expect(find.text('Roti putih'), findsOneWidget);
      expect(find.text('Favorit'), findsNothing);

      // Semua + empty query returns to the original browse view.
      await tapAndSettle(tester, find.byKey(const Key('food-category-all')));
      expect(find.text('Favorit'), findsOneWidget);
      expect(find.text('Terakhir'), findsOneWidget);
      expect(find.byKey(const Key('food-category-list')), findsNothing);
    },
  );

  testWidgets('group without foods shows the friendly empty state', (
    tester,
  ) async {
    final harness = SearchHarness();
    addTearDown(harness.dispose);
    await seedCatalog(harness.db);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    await tapAndSettle(tester, find.byKey(const Key('food-category-drink')));
    expect(find.byKey(const Key('food-category-empty')), findsOneWidget);
    expect(find.text('Belum ada makanan di kategori ini'), findsOneWidget);
    expect(find.byKey(const Key('food-category-list')), findsNothing);
  });
}
