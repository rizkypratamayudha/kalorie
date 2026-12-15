import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:material_ui/material_ui.dart';

import 'foods_test_support.dart';

Future<void> _openForm(WidgetTester tester, CustomFoodHarness harness) async {
  await tester.pumpWidget(harness.build());
  await tester.pumpAndSettle();
  await tapAndSettle(tester, find.byKey(const Key('open-custom')));
  expect(find.byKey(const Key('custom-food-page')), findsOneWidget);
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets(
    'shows inline validation errors for required and numeric fields',
    (tester) async {
      useTallSurface(tester, height: 2000);
      final harness = CustomFoodHarness();
      addTearDown(harness.dispose);
      await _openForm(tester, harness);

      await tapAndSettle(tester, find.byKey(const Key('custom-food-save')));
      expect(find.text('Nama wajib diisi.'), findsOneWidget);
      expect(find.text('Kalori wajib diisi.'), findsOneWidget);
      expect(await harness.db.select(harness.db.foodsUser).get(), isEmpty);
      expect(await harness.db.select(harness.db.outbox).get(), isEmpty);
      expect(harness.syncTriggers, 0);

      await tester.enterText(
        find.byKey(const Key('custom-food-name')),
        'Rendang',
      );
      await tester.enterText(find.byKey(const Key('custom-food-kcal')), 'abc');
      await tapAndSettle(tester, find.byKey(const Key('custom-food-save')));
      expect(find.text('Nama wajib diisi.'), findsNothing);
      expect(
        find.text('Kalori harus berupa angka 0 atau lebih.'),
        findsOneWidget,
      );

      await tester.enterText(find.byKey(const Key('custom-food-kcal')), '-5');
      await tester.enterText(
        find.byKey(const Key('custom-food-protein')),
        '-1',
      );
      await tester.enterText(find.byKey(const Key('custom-food-carb')), 'x');
      await tester.enterText(find.byKey(const Key('custom-food-fat')), '-0,1');
      await tester.enterText(find.byKey(const Key('custom-food-fiber')), 'y');
      await tapAndSettle(tester, find.byKey(const Key('custom-food-save')));

      expect(
        find.text('Kalori harus berupa angka 0 atau lebih.'),
        findsOneWidget,
      );
      expect(
        find.text('Protein harus berupa angka 0 atau lebih.'),
        findsOneWidget,
      );
      expect(
        find.text('Karbo harus berupa angka 0 atau lebih.'),
        findsOneWidget,
      );
      expect(
        find.text('Lemak harus berupa angka 0 atau lebih.'),
        findsOneWidget,
      );
      expect(
        find.text('Serat harus berupa angka 0 atau lebih.'),
        findsOneWidget,
      );
      expect(await harness.db.select(harness.db.foodsUser).get(), isEmpty);
      expect(harness.syncTriggers, 0);
    },
  );

  testWidgets('validates serving rows and allows removing an added row', (
    tester,
  ) async {
    useTallSurface(tester, height: 2200);
    final harness = CustomFoodHarness();
    addTearDown(harness.dispose);
    await _openForm(tester, harness);

    await tester.enterText(
      find.byKey(const Key('custom-food-name')),
      'Sambal rumahan',
    );
    await tester.enterText(find.byKey(const Key('custom-food-kcal')), '90');

    await tapAndSettle(
      tester,
      find.byKey(const Key('custom-food-add-serving')),
    );
    await tapAndSettle(tester, find.byKey(const Key('custom-food-save')));
    expect(find.text('Label porsi wajib diisi.'), findsOneWidget);
    expect(find.text('Gram porsi wajib diisi.'), findsOneWidget);
    expect(await harness.db.select(harness.db.foodsUser).get(), isEmpty);

    await tester.enterText(
      find.byKey(const Key('custom-food-serving-label-0')),
      'sdm',
    );
    await tapAndSettle(tester, find.byKey(const Key('custom-food-save')));
    expect(find.text('Label porsi wajib diisi.'), findsNothing);
    expect(find.text('Gram porsi wajib diisi.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('custom-food-serving-grams-0')),
      '0',
    );
    await tapAndSettle(tester, find.byKey(const Key('custom-food-save')));
    expect(find.text('Gram porsi harus lebih dari 0.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('custom-food-serving-label-0')),
      '',
    );
    await tester.enterText(
      find.byKey(const Key('custom-food-serving-grams-0')),
      '15',
    );
    await tapAndSettle(tester, find.byKey(const Key('custom-food-save')));
    expect(find.text('Label porsi wajib diisi.'), findsOneWidget);
    expect(find.text('Gram porsi harus lebih dari 0.'), findsNothing);

    await tester.enterText(
      find.byKey(const Key('custom-food-serving-label-0')),
      'sdm',
    );
    // A second row must also be valid; removing it lets the save through.
    await tapAndSettle(
      tester,
      find.byKey(const Key('custom-food-add-serving')),
    );
    await tapAndSettle(tester, find.byKey(const Key('custom-food-save')));
    expect(find.text('Label porsi wajib diisi.'), findsOneWidget);
    expect(find.text('Gram porsi wajib diisi.'), findsOneWidget);

    await tapAndSettle(
      tester,
      find.byKey(const Key('custom-food-serving-remove-1')),
    );
    await tapAndSettle(tester, find.byKey(const Key('custom-food-save')));

    final rows = await harness.db.select(harness.db.foodsUser).get();
    expect(rows, hasLength(1));
    expect(jsonDecode(rows.single.servings), [
      {'label': 'sdm', 'grams': 15.0},
    ]);
    expect(harness.syncTriggers, 1);
  });

  testWidgets('saves the user food through SyncWriter with outbox', (
    tester,
  ) async {
    useTallSurface(tester, height: 2200);
    final harness = CustomFoodHarness();
    addTearDown(harness.dispose);
    await _openForm(tester, harness);

    await tester.enterText(
      find.byKey(const Key('custom-food-name')),
      'Sambal rumahan',
    );
    await tester.enterText(find.byKey(const Key('custom-food-kcal')), '90,5');
    await tester.enterText(find.byKey(const Key('custom-food-protein')), '2');
    await tester.enterText(find.byKey(const Key('custom-food-carb')), '12,5');
    await tester.enterText(find.byKey(const Key('custom-food-fat')), '3');
    await tester.enterText(find.byKey(const Key('custom-food-fiber')), '1,5');
    await tapAndSettle(
      tester,
      find.byKey(const Key('custom-food-add-serving')),
    );
    await tester.enterText(
      find.byKey(const Key('custom-food-serving-label-0')),
      'sdm',
    );
    await tester.enterText(
      find.byKey(const Key('custom-food-serving-grams-0')),
      '15',
    );

    await tapAndSettle(tester, find.byKey(const Key('custom-food-save')));

    expect(harness.syncTriggers, 1);
    // Popped back to the host page.
    expect(find.byKey(const Key('custom-food-page')), findsNothing);
    expect(find.byKey(const Key('open-custom')), findsOneWidget);

    final rows = await harness.db.select(harness.db.foodsUser).get();
    expect(rows, hasLength(1));
    final row = rows.single;
    expect(row.userId, foodsTestUserId);
    expect(row.name, 'Sambal rumahan');
    expect(row.kcal_100g, 90.5);
    expect(row.protein_100g, 2);
    expect(row.carb_100g, 12.5);
    expect(row.fat_100g, 3);
    expect(row.fiber_100g, 1.5);
    expect(row.deletedAt, isNull);
    // UUIDv7: version nibble is 7.
    expect(row.id[14], '7');
    expect(jsonDecode(row.servings), [
      {'label': 'sdm', 'grams': 15.0},
    ]);

    final outbox = await harness.db.select(harness.db.outbox).get();
    expect(outbox, hasLength(1));
    expect(outbox.single.table_name, 'foods_user');
    expect(outbox.single.rowId, row.id);
    expect(outbox.single.op, OutboxOp.insert);
    final payload = jsonDecode(outbox.single.payload) as Map<String, dynamic>;
    expect(payload['name'], 'Sambal rumahan');
    expect(payload['kcal_100g'], 90.5);
    expect(payload['servings'], [
      {'label': 'sdm', 'grams': 15.0},
    ]);
  });

  testWidgets('optional fields default to zero macros and null fiber', (
    tester,
  ) async {
    useTallSurface(tester, height: 2000);
    final harness = CustomFoodHarness();
    addTearDown(harness.dispose);
    await _openForm(tester, harness);

    await tester.enterText(
      find.byKey(const Key('custom-food-name')),
      'Air putih',
    );
    await tester.enterText(find.byKey(const Key('custom-food-kcal')), '0');
    await tapAndSettle(tester, find.byKey(const Key('custom-food-save')));

    final row = (await harness.db.select(harness.db.foodsUser).get()).single;
    expect(row.name, 'Air putih');
    expect(row.kcal_100g, 0);
    expect(row.protein_100g, 0);
    expect(row.carb_100g, 0);
    expect(row.fat_100g, 0);
    expect(row.fiber_100g, isNull);
    expect(row.servings, '[]');
    expect(harness.syncTriggers, 1);
  });

  testWidgets('query prefill keeps the barcode while creating the food', (
    tester,
  ) async {
    useTallSurface(tester, height: 2200);
    final harness = CustomFoodHarness();
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.buildAt('/'));
    await tester.pumpAndSettle();
    harness.push(
      Uri(
        path: '/catat/custom',
        queryParameters: const {
          'barcode': '5449000000996',
          'name': 'Keripik singkong',
          'kcal': '420',
          'protein': '5',
          'carb': '60',
          'fat': '15',
          'fiber': '3',
        },
      ).toString(),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('custom-food-page')), findsOneWidget);
    expect(find.text('Tambah makanan'), findsOneWidget);
    TextField field(String key) =>
        tester.widget<TextField>(find.byKey(Key(key)));
    expect(field('custom-food-name').controller!.text, 'Keripik singkong');
    expect(field('custom-food-kcal').controller!.text, '420');
    expect(field('custom-food-protein').controller!.text, '5');
    expect(field('custom-food-carb').controller!.text, '60');
    expect(field('custom-food-fat').controller!.text, '15');
    expect(field('custom-food-fiber').controller!.text, '3');

    await tapAndSettle(tester, find.byKey(const Key('custom-food-save')));
    expect(find.byKey(const Key('custom-food-page')), findsNothing);
    expect(find.byKey(const Key('custom-food-host')), findsOneWidget);
    expect(harness.syncTriggers, 1);

    final row = (await harness.db.select(harness.db.foodsUser).get()).single;
    expect(row.barcode, '5449000000996');
    expect(row.name, 'Keripik singkong');
    expect(row.kcal_100g, 420);
    expect(row.protein_100g, 5);
    expect(row.carb_100g, 60);
    expect(row.fat_100g, 15);
    expect(row.fiber_100g, 3);

    final outbox = await harness.db.select(harness.db.outbox).get();
    expect(outbox, hasLength(1));
    expect(outbox.single.table_name, 'foods_user');
    expect(outbox.single.op, OutboxOp.insert);
    final payload = jsonDecode(outbox.single.payload) as Map<String, dynamic>;
    expect(payload['barcode'], '5449000000996');
  });

  testWidgets(
    'edit mode loads fields and servings, updates same id in outbox',
    (tester) async {
      useTallSurface(tester, height: 2200);
      final harness = CustomFoodHarness();
      addTearDown(harness.dispose);
      final seeded = await seedUserFood(
        harness.db,
        servings:
            '[{"label":"centong","grams":100},{"label":"piring","grams":200}]',
      );

      await tester.pumpWidget(harness.buildAt('/'));
      await tester.pumpAndSettle();
      harness.push(
        Uri(
          path: '/catat/custom',
          queryParameters: {'id': userFoodId},
        ).toString(),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('custom-food-page')), findsOneWidget);
      expect(find.text('Ubah makanan'), findsOneWidget);
      TextField field(String key) =>
          tester.widget<TextField>(find.byKey(Key(key)));
      expect(field('custom-food-name').controller!.text, 'Nasi uduk rumahan');
      expect(field('custom-food-kcal').controller!.text, '180');
      expect(field('custom-food-protein').controller!.text, '4');
      expect(field('custom-food-carb').controller!.text, '30');
      expect(field('custom-food-fat').controller!.text, '5');
      expect(field('custom-food-fiber').controller!.text, isEmpty);
      expect(field('custom-food-serving-label-0').controller!.text, 'centong');
      expect(field('custom-food-serving-grams-0').controller!.text, '100');
      expect(field('custom-food-serving-label-1').controller!.text, 'piring');
      expect(field('custom-food-serving-grams-1').controller!.text, '200');

      await tester.enterText(
        find.byKey(const Key('custom-food-name')),
        'Nasi uduk baru',
      );
      await tester.enterText(find.byKey(const Key('custom-food-kcal')), '200');
      await tapAndSettle(tester, find.byKey(const Key('custom-food-save')));

      expect(find.byKey(const Key('custom-food-page')), findsNothing);
      expect(find.byKey(const Key('custom-food-host')), findsOneWidget);
      expect(harness.syncTriggers, 1);

      final rows = await harness.db.select(harness.db.foodsUser).get();
      expect(rows, hasLength(1));
      final row = rows.single;
      expect(row.id, seeded.id);
      expect(row.name, 'Nasi uduk baru');
      expect(row.kcal_100g, 200);
      expect(row.protein_100g, 4);
      expect(row.createdAt, seeded.createdAt);
      expect(jsonDecode(row.servings), [
        {'label': 'centong', 'grams': 100.0},
        {'label': 'piring', 'grams': 200.0},
      ]);

      final outbox = await harness.db.select(harness.db.outbox).get();
      expect(outbox, hasLength(1));
      expect(outbox.single.table_name, 'foods_user');
      expect(outbox.single.rowId, userFoodId);
      expect(outbox.single.op, OutboxOp.update);
      final payload = jsonDecode(outbox.single.payload) as Map<String, dynamic>;
      expect(payload['name'], 'Nasi uduk baru');
      expect(payload['kcal_100g'], 200);
    },
  );

  testWidgets(
    'delete confirms, soft deletes the custom food and triggers sync',
    (tester) async {
      useTallSurface(tester, height: 2200);
      final harness = CustomFoodHarness();
      addTearDown(harness.dispose);
      await seedUserFood(harness.db);

      await tester.pumpWidget(harness.buildAt('/'));
      await tester.pumpAndSettle();
      harness.push(
        Uri(
          path: '/catat/custom',
          queryParameters: {'id': userFoodId},
        ).toString(),
      );
      await tester.pumpAndSettle();

      await tapAndSettle(tester, find.byKey(const Key('custom-food-delete')));
      expect(find.text('Hapus makanan?'), findsOneWidget);
      await tapAndSettle(
        tester,
        find.byKey(const Key('custom-food-delete-cancel')),
      );
      expect(find.byKey(const Key('custom-food-page')), findsOneWidget);
      expect(harness.syncTriggers, 0);

      await tapAndSettle(tester, find.byKey(const Key('custom-food-delete')));
      await tapAndSettle(
        tester,
        find.byKey(const Key('custom-food-delete-confirm')),
      );

      expect(find.byKey(const Key('custom-food-page')), findsNothing);
      expect(find.byKey(const Key('custom-food-host')), findsOneWidget);
      expect(harness.syncTriggers, 1);

      final row = (await harness.db.select(harness.db.foodsUser).get()).single;
      expect(row.deletedAt, isNotNull);
      final outbox = await harness.db.select(harness.db.outbox).get();
      expect(outbox, hasLength(1));
      expect(outbox.single.table_name, 'foods_user');
      expect(outbox.single.rowId, userFoodId);
      expect(outbox.single.op, OutboxOp.delete);
    },
  );

  testWidgets('back discards the form without writing anything', (
    tester,
  ) async {
    useTallSurface(tester, height: 2000);
    final harness = CustomFoodHarness();
    addTearDown(harness.dispose);
    await _openForm(tester, harness);

    await tester.enterText(
      find.byKey(const Key('custom-food-name')),
      'Batal simpan',
    );
    await tapAndSettle(tester, find.byKey(const Key('custom-food-back')));

    expect(find.byKey(const Key('custom-food-page')), findsNothing);
    expect(find.byKey(const Key('open-custom')), findsOneWidget);
    expect(await harness.db.select(harness.db.foodsUser).get(), isEmpty);
    expect(await harness.db.select(harness.db.outbox).get(), isEmpty);
    expect(harness.syncTriggers, 0);
  });

  testWidgets('without a session the form shows a safe placeholder', (
    tester,
  ) async {
    final harness = CustomFoodHarness(userId: null);
    addTearDown(harness.dispose);
    await _openForm(tester, harness);

    expect(find.text('Sesi berakhir'), findsOneWidget);
    expect(find.byKey(const Key('custom-food-name')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
