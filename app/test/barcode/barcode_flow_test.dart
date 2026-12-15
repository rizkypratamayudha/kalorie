import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/ui/food_thumbnail.dart';
import 'package:kalori/features/barcode/barcode_models.dart';
import 'package:kalori/features/foods/food_models.dart';
import 'package:material_ui/material_ui.dart';

import 'barcode_test_support.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('manual input validates 8-14 digits before calling the service', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = BarcodeHarness();
    addTearDown(harness.dispose);
    await openScan(tester, harness);

    expect(find.byKey(const Key('barcode-page')), findsOneWidget);
    expect(find.text('Scan barcode'), findsOneWidget);
    expect(
      find.text(
        'Kamera belum didukung di browser ini. Masukkan kode barcode secara '
        'manual.',
      ),
      findsOneWidget,
    );

    // Non-digits are filtered out by the input formatter.
    await tester.enterText(find.byKey(const Key('barcode-input')), 'abc');
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('barcode-input')))
          .controller!
          .text,
      isEmpty,
    );

    await tester.enterText(find.byKey(const Key('barcode-input')), '1234567');
    await tapAndSettle(tester, find.byKey(const Key('barcode-search-button')));
    expect(find.text('Kode barcode harus 8–14 digit angka.'), findsOneWidget);
    expect(harness.service.barcodes, isEmpty);

    // 8 digits is the lower bound and reaches the service.
    await tester.enterText(find.byKey(const Key('barcode-input')), '12345678');
    await tapAndSettle(tester, find.byKey(const Key('barcode-search-button')));
    expect(harness.service.barcodes, ['12345678']);
    expect(find.text('Produk belum ada di database'), findsOneWidget);
  });

  testWidgets(
    'found product opens portion sheet, saves a barcode entry and caches the food',
    (tester) async {
      useTallSurface(tester);
      final food = sampleBarcodeFood();
      final service = FakeBarcodeService(
        result: BarcodeFound(food: food, source: 'off'),
      );
      final harness = BarcodeHarness(service: service);
      addTearDown(harness.dispose);
      await openScan(tester, harness, query: '?meal=dinner&date=2026-12-10');

      await tester.enterText(
        find.byKey(const Key('barcode-input')),
        '5449000000996',
      );
      await tapAndSettle(
        tester,
        find.byKey(const Key('barcode-search-button')),
      );

      expect(harness.service.barcodes, ['5449000000996']);
      expect(find.byKey(const Key('barcode-product-card')), findsOneWidget);
      expect(find.byKey(const Key('barcode-product-name')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('barcode-product-card')),
          matching: find.text('Indomilk Susu UHT'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('barcode-product-card')),
          matching: find.text('Indomilk'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('barcode-product-card')),
          matching: find.text('120 kkal / 100 g'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('barcode-product-card')),
          matching: find.text('1 gelas = 250 g'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('barcode-product-card')),
          matching: find.text('Sumber: Open Food Facts'),
        ),
        findsOneWidget,
      );

      // Food was cached locally for favorites/recents.
      final cached = await harness.db.foodDao.globalFoodById(barcodeProductId);
      expect(cached, isNotNull);
      expect(cached!.name, 'Indomilk Susu UHT');
      expect(cached.brand, 'Indomilk');
      expect(cached.barcode, '8991234567890');
      expect(cached.kcal_100g, 120);
      expect(cached.protein_100g, 5);
      expect(cached.carb_100g, 10);
      expect(cached.fat_100g, 6);
      expect(cached.fiber_100g, 0.5);
      expect(cached.source, FoodSource.off);
      final servings = parseServings(cached.servings);
      expect(servings, hasLength(1));
      expect(servings.single.label, 'gelas');
      expect(servings.single.grams, 250);

      // Portion sheet opened with the query meal preselected.
      expect(find.byKey(const Key('portion-sheet')), findsOneWidget);
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const Key('portion-meal-dinner')))
            .selected,
        isTrue,
      );

      await tapAndSettle(tester, find.byKey(const Key('portion-save')));

      expect(find.byKey(const Key('barcode-page')), findsNothing);
      expect(find.byKey(const Key('barcode-host')), findsOneWidget);
      expect(find.text('Indomilk Susu UHT 100 g ditambahkan'), findsOneWidget);
      expect(harness.syncTriggers, 1);

      final entries = await harness.db.select(harness.db.entries).get();
      expect(entries, hasLength(1));
      final entry = entries.single;
      expect(entry.userId, barcodeTestUserId);
      expect(entry.source, EntrySource.barcode);
      expect(entry.foodType, FoodType.global);
      expect(entry.foodId, barcodeProductId);
      expect(entry.nameSnapshot, 'Indomilk Susu UHT');
      expect(entry.kcal, 120);
      expect(entry.protein, 5);
      expect(entry.carb, 10);
      expect(entry.fat, 6);
      expect(entry.qtyG, 100);
      expect(entry.meal, Meal.dinner);
      expect(entry.loggedDate, '2026-12-10');

      final outbox = await harness.db.select(harness.db.outbox).get();
      expect(outbox, hasLength(1));
      expect(outbox.single.table_name, 'entries');
      expect(outbox.single.op, OutboxOp.insert);
      expect(outbox.single.rowId, entry.id);
      final payload = jsonDecode(outbox.single.payload) as Map<String, dynamic>;
      expect(payload['source'], 'barcode');
      expect(payload['food_id'], barcodeProductId);
      expect(payload['name_snapshot'], 'Indomilk Susu UHT');
    },
  );

  testWidgets('found product from cache shows the cache source', (
    tester,
  ) async {
    useTallSurface(tester);
    final service = FakeBarcodeService(
      result: BarcodeFound(food: sampleBarcodeFood(), source: 'cache'),
    );
    final harness = BarcodeHarness(service: service);
    addTearDown(harness.dispose);
    await openScan(tester, harness);

    await tester.enterText(
      find.byKey(const Key('barcode-input')),
      '5449000000996',
    );
    await tapAndSettle(tester, find.byKey(const Key('barcode-search-button')));

    expect(find.text('Sumber: cache'), findsOneWidget);
    expect(find.byKey(const Key('portion-sheet')), findsOneWidget);

    // Dismissing the sheet leaves the product card with a reopen action.
    await tapAndSettle(tester, find.byKey(const Key('portion-close')));
    expect(find.byKey(const Key('portion-sheet')), findsNothing);
    expect(find.byKey(const Key('barcode-product-card')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('barcode-product-card')),
        matching: find.byType(FoodThumbnail),
      ),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(const Key('barcode-open-portion')));
    expect(find.byKey(const Key('portion-sheet')), findsOneWidget);
  });

  testWidgets('loading state is shown while the lookup is in flight', (
    tester,
  ) async {
    useTallSurface(tester);
    final service = FakeBarcodeService();
    final completer = Completer<BarcodeLookupResult>();
    service.completer = completer;
    final harness = BarcodeHarness(service: service);
    addTearDown(harness.dispose);
    await openScan(tester, harness);

    await tester.enterText(
      find.byKey(const Key('barcode-input')),
      '5449000000996',
    );
    await tester.ensureVisible(find.byKey(const Key('barcode-search-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('barcode-search-button')));
    await tester.pump();

    expect(find.byKey(const Key('barcode-loading')), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.descendant(
        of: find.byKey(const Key('barcode-search-button')),
        matching: find.byType(FilledButton),
      ),
    );
    expect(button.onPressed, isNull);

    completer.complete(const BarcodeNotFound());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('barcode-loading')), findsNothing);
    expect(find.text('Produk belum ada di database'), findsOneWidget);
  });

  testWidgets('not found offers the custom food CTA', (tester) async {
    useTallSurface(tester);
    final service = FakeBarcodeService(result: const BarcodeNotFound());
    final harness = BarcodeHarness(service: service);
    addTearDown(harness.dispose);
    await openScan(tester, harness);

    await tester.enterText(
      find.byKey(const Key('barcode-input')),
      '5449000000996',
    );
    await tapAndSettle(tester, find.byKey(const Key('barcode-search-button')));

    expect(find.byKey(const Key('portion-sheet')), findsNothing);
    expect(find.text('Produk belum ada di database'), findsOneWidget);
    expect(find.byKey(const Key('barcode-add-custom')), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const Key('barcode-add-custom')));
    expect(find.byKey(const Key('custom-food-page')), findsOneWidget);
  });

  testWidgets(
    'not found custom food CTA prefills and keeps the scanned barcode',
    (tester) async {
      useTallSurface(tester);
      final service = FakeBarcodeService(result: const BarcodeNotFound());
      final harness = BarcodeHarness(service: service);
      addTearDown(harness.dispose);
      await openScan(tester, harness);

      await tester.enterText(
        find.byKey(const Key('barcode-input')),
        '5449000000996',
      );
      await tapAndSettle(
        tester,
        find.byKey(const Key('barcode-search-button')),
      );
      await tapAndSettle(tester, find.byKey(const Key('barcode-add-custom')));

      expect(find.byKey(const Key('custom-food-page')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('custom-food-name')),
        'Produk baru',
      );
      await tester.enterText(find.byKey(const Key('custom-food-kcal')), '250');
      await tapAndSettle(tester, find.byKey(const Key('custom-food-save')));

      final rows = await harness.db.select(harness.db.foodsUser).get();
      expect(rows, hasLength(1));
      expect(rows.single.barcode, '5449000000996');
      expect(rows.single.name, 'Produk baru');
      expect(rows.single.kcal_100g, 250);
    },
  );

  testWidgets('quota exhausted shows neutral copy and manual search CTA', (
    tester,
  ) async {
    useTallSurface(tester);
    final service = FakeBarcodeService(
      result: const BarcodeQuotaExhausted(
        quota: BarcodeQuota(limit: 60, used: 60, remaining: 0),
      ),
    );
    final harness = BarcodeHarness(service: service);
    addTearDown(harness.dispose);
    await openScan(tester, harness);

    await tester.enterText(
      find.byKey(const Key('barcode-input')),
      '5449000000996',
    );
    await tapAndSettle(tester, find.byKey(const Key('barcode-search-button')));

    expect(
      find.text('Kuota scan hari ini habis. Coba lagi besok atau cari manual.'),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(const Key('barcode-search-manual')));
    expect(find.byKey(const Key('food-search-page')), findsOneWidget);
  });

  testWidgets('network/service failure maps to the unavailable state', (
    tester,
  ) async {
    useTallSurface(tester);
    final service = FakeBarcodeService(error: Exception('offline'));
    final harness = BarcodeHarness(service: service);
    addTearDown(harness.dispose);
    await openScan(tester, harness);

    await tester.enterText(
      find.byKey(const Key('barcode-input')),
      '5449000000996',
    );
    await tapAndSettle(tester, find.byKey(const Key('barcode-search-button')));

    expect(
      find.text('Gagal memeriksa produk. Coba lagi atau cari manual.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('barcode-retry')), findsOneWidget);

    // Retrying a transient failure can succeed.
    service.error = null;
    service.result = BarcodeFound(food: sampleBarcodeFood(), source: 'off');
    await tapAndSettle(tester, find.byKey(const Key('barcode-retry')));
    expect(harness.service.barcodes, ['5449000000996', '5449000000996']);
    expect(find.byKey(const Key('portion-sheet')), findsOneWidget);
  });

  testWidgets('unavailable result shows error copy and manual search CTA', (
    tester,
  ) async {
    useTallSurface(tester);
    final service = FakeBarcodeService(result: const BarcodeUnavailable());
    final harness = BarcodeHarness(service: service);
    addTearDown(harness.dispose);
    await openScan(tester, harness);

    await tester.enterText(
      find.byKey(const Key('barcode-input')),
      '5449000000996',
    );
    await tapAndSettle(tester, find.byKey(const Key('barcode-search-button')));

    expect(
      find.text('Gagal memeriksa produk. Coba lagi atau cari manual.'),
      findsOneWidget,
    );
    await tapAndSettle(tester, find.byKey(const Key('barcode-search-manual')));
    expect(find.byKey(const Key('food-search-page')), findsOneWidget);
  });

  testWidgets('unauthorized state is handled with a clear message', (
    tester,
  ) async {
    useTallSurface(tester);
    final service = FakeBarcodeService(result: const BarcodeUnauthorized());
    final harness = BarcodeHarness(service: service);
    addTearDown(harness.dispose);
    await openScan(tester, harness);

    await tester.enterText(
      find.byKey(const Key('barcode-input')),
      '5449000000996',
    );
    await tapAndSettle(tester, find.byKey(const Key('barcode-search-button')));

    expect(
      find.text('Sesi berakhir. Silakan masuk lagi untuk scan barcode.'),
      findsOneWidget,
    );
  });

  testWidgets('without a session the page shows a safe placeholder', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = BarcodeHarness(userId: null);
    addTearDown(harness.dispose);
    await openScan(tester, harness);

    expect(find.byKey(const Key('barcode-page')), findsOneWidget);
    expect(find.text('Sesi berakhir'), findsOneWidget);
    expect(find.byKey(const Key('barcode-input')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
