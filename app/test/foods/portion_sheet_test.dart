import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/sync/sync_providers.dart';
import 'package:kalori/core/sync/sync_writer.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:kalori/core/ui/food_thumbnail.dart';
import 'package:kalori/features/foods/food_models.dart';
import 'package:kalori/features/foods/food_providers.dart';
import 'package:kalori/features/foods/presentation/portion_sheet.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';

const String _userId = '00000000-0000-4000-8000-0000000000aa';
const String _riceId = 'food-rice';

const FoodItem _rice = FoodItem(
  foodType: FoodType.global,
  foodId: _riceId,
  name: 'Nasi putih',
  kcal100g: 130,
  protein100g: 2.7,
  carb100g: 28.2,
  fat100g: 0.3,
  servings: [FoodServing(label: 'centong', grams: 100)],
);

class _SheetHarness {
  _SheetHarness() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    writer = SyncWriter(db);
  }

  late final AppDatabase db;
  late SyncWriter writer;
  int syncTriggers = 0;

  Widget build({
    FoodItem? food,
    Entry? entry,
    List<FoodServing>? servings,
    Meal meal = Meal.breakfast,
    DateTime? loggedDate,
  }) {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(_userId),
        syncWriterProvider.overrideWithValue(writer),
        postWriteSyncTriggerProvider.overrideWithValue(() => syncTriggers++),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                key: const Key('open-sheet'),
                onPressed: () => showPortionSheet(
                  context,
                  userId: _userId,
                  food: food,
                  entry: entry,
                  initialMeal: meal,
                  loggedDate: loggedDate ?? DateTime(2026, 12, 15),
                  servings: servings,
                ),
                child: const Text('Buka'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> dispose() async {
    await db.close();
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void _useTallSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

String _quantity(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('portion-quantity'))).data!;

String _total(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('portion-total'))).data!;

bool _mealSelected(WidgetTester tester, Meal meal) => tester
    .widget<ChoiceChip>(find.byKey(Key('portion-meal-${meal.name}')))
    .selected;

bool _unitSelected(WidgetTester tester, String label) =>
    tester.widget<ChoiceChip>(find.byKey(Key('portion-unit-$label'))).selected;

Future<List<Entry>> _allEntries(AppDatabase db) => db.select(db.entries).get();

Future<List<OutboxItem>> _allOutbox(AppDatabase db) =>
    db.select(db.outbox).get();

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  group('scaleEntryNutrition', () {
    test('scales a snapshot proportionally', () {
      expect(
        scaleEntryNutrition(value: 195, oldQty: 150, newQty: 200),
        closeTo(260, 1e-9),
      );
      expect(
        scaleEntryNutrition(value: 4.05, oldQty: 150, newQty: 200),
        closeTo(5.4, 1e-9),
      );
    });

    test('keeps the value unchanged when oldQty is zero or invalid', () {
      expect(scaleEntryNutrition(value: 195, oldQty: 0, newQty: 200), 195);
      expect(scaleEntryNutrition(value: 195, oldQty: -5, newQty: 200), 195);
    });
  });

  testWidgets(
    'converts serving units, previews live and saves via SyncWriter',
    (tester) async {
      _useTallSurface(tester);
      final harness = _SheetHarness();
      addTearDown(harness.dispose);

      await tester.pumpWidget(
        harness.build(
          food: _rice,
          meal: Meal.lunch,
          loggedDate: DateTime(2026, 12, 10),
        ),
      );
      await _tap(tester, find.byKey(const Key('open-sheet')));

      expect(find.text('Nasi putih'), findsOneWidget);
      expect(find.byType(FoodThumbnail), findsOneWidget);
      expect(find.text('130 kkal / 100 g'), findsOneWidget);
      expect(find.text('Total: 130 kkal'), findsOneWidget);
      expect(find.text('P 2,7 g · K 28,2 g · L 0,3 g'), findsOneWidget);

      // Gram chip is selected by default with 100 g.
      expect(_unitSelected(tester, 'gram'), isTrue);
      expect(_quantity(tester), '100');

      // Meal chips display Indonesian labels and preselect lunch.
      expect(find.text('Sarapan'), findsOneWidget);
      expect(find.text('Makan siang'), findsOneWidget);
      expect(find.text('Makan malam'), findsOneWidget);
      expect(find.text('Camilan'), findsOneWidget);
      expect(_mealSelected(tester, Meal.lunch), isTrue);

      // Switch to centong (100 g): 1 centong = 100 g.
      await _tap(tester, find.byKey(const Key('portion-unit-centong')));
      expect(_unitSelected(tester, 'centong'), isTrue);
      expect(_quantity(tester), '1');
      expect(_total(tester), 'Total: 130 kkal');

      // Stepper moves in 0.5 serving steps: 1 -> 1,5 centong = 150 g.
      await _tap(tester, find.byKey(const Key('portion-increment')));
      expect(_quantity(tester), '1,5');
      expect(find.text('≈ 150 g'), findsOneWidget);
      expect(_total(tester), 'Total: 195 kkal');
      expect(find.text('P 4,05 g · K 42,3 g · L 0,45 g'), findsOneWidget);

      await _tap(tester, find.byKey(const Key('portion-decrement')));
      expect(_quantity(tester), '1');

      await _tap(tester, find.byKey(const Key('portion-increment')));
      await _tap(tester, find.byKey(const Key('portion-meal-dinner')));
      expect(_mealSelected(tester, Meal.dinner), isTrue);

      await _tap(tester, find.byKey(const Key('portion-save')));
      expect(harness.syncTriggers, 1);
      expect(find.byKey(const Key('portion-sheet')), findsNothing);

      final entries = await _allEntries(harness.db);
      expect(entries, hasLength(1));
      final entry = entries.single;
      expect(entry.userId, _userId);
      expect(entry.nameSnapshot, 'Nasi putih');
      expect(entry.qtyG, 150);
      expect(entry.kcal, closeTo(195, 1e-9));
      expect(entry.protein, closeTo(4.05, 1e-9));
      expect(entry.carb, closeTo(42.3, 1e-9));
      expect(entry.fat, closeTo(0.45, 1e-9));
      expect(entry.meal, Meal.dinner);
      expect(entry.loggedDate, '2026-12-10');
      expect(entry.portionLabel, '1,5 centong');
      expect(entry.foodType, FoodType.global);
      expect(entry.foodId, _riceId);
      expect(entry.source, EntrySource.manual);

      final outbox = await _allOutbox(harness.db);
      expect(outbox, hasLength(1));
      expect(outbox.single.table_name, 'entries');
      expect(outbox.single.rowId, entry.id);
      expect(outbox.single.op, OutboxOp.insert);
    },
  );

  testWidgets('default 100 g saves in two taps (open + Simpan)', (
    tester,
  ) async {
    _useTallSurface(tester);
    final harness = _SheetHarness();
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build(food: _rice));
    await _tap(tester, find.byKey(const Key('open-sheet')));
    expect(_quantity(tester), '100');
    expect(_total(tester), 'Total: 130 kkal');

    await _tap(tester, find.byKey(const Key('portion-save')));
    expect(harness.syncTriggers, 1);

    final entry = (await _allEntries(harness.db)).single;
    expect(entry.qtyG, 100);
    expect(entry.kcal, closeTo(130, 1e-9));
    expect(entry.portionLabel, '100 g');
    expect(entry.meal, Meal.breakfast);
    expect(entry.loggedDate, '2026-12-15');
  });

  testWidgets('stepper clamps at the 10 g minimum so invalid qty cannot save', (
    tester,
  ) async {
    _useTallSurface(tester);
    final harness = _SheetHarness();
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build(food: _rice));
    await _tap(tester, find.byKey(const Key('open-sheet')));

    for (var i = 0; i < 15; i++) {
      await tester.tap(find.byKey(const Key('portion-decrement')));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(_quantity(tester), '10');
    expect(_total(tester), 'Total: 13 kkal');

    await _tap(tester, find.byKey(const Key('portion-save')));
    final entry = (await _allEntries(harness.db)).single;
    expect(entry.qtyG, 10);
    expect(entry.portionLabel, '10 g');
  });

  testWidgets('edit mode prefills serving and scales the stored snapshot', (
    tester,
  ) async {
    _useTallSurface(tester);
    final harness = _SheetHarness();
    addTearDown(harness.dispose);

    final breakfast = await harness.writer.addEntry(
      userId: _userId,
      name: 'Nasi putih',
      kcal100g: 130,
      protein100g: 2.7,
      carb100g: 28.2,
      fat100g: 0.3,
      qtyG: 150,
      meal: Meal.dinner,
      loggedDate: DateTime(2026, 12, 15),
      foodId: _riceId,
      portionLabel: '1,5 centong',
    );

    await tester.pumpWidget(
      harness.build(
        entry: breakfast,
        servings: _rice.servings,
        meal: breakfast.meal,
      ),
    );
    await _tap(tester, find.byKey(const Key('open-sheet')));

    // Prefilled from the entry: 1,5 centong (150 g).
    expect(_unitSelected(tester, 'centong'), isTrue);
    expect(_quantity(tester), '1,5');
    expect(_total(tester), 'Total: 195 kkal');
    expect(find.text('Hapus catatan'), findsOneWidget);

    // 2 centong = 200 g -> old snapshot scaled by 200/150.
    await _tap(tester, find.byKey(const Key('portion-increment')));
    expect(_quantity(tester), '2');
    expect(_total(tester), 'Total: 260 kkal');

    await _tap(tester, find.byKey(const Key('portion-meal-lunch')));
    await _tap(tester, find.byKey(const Key('portion-save')));
    expect(harness.syncTriggers, 1);

    final stored = await (harness.db.select(
      harness.db.entries,
    )..where((row) => row.id.equals(breakfast.id))).getSingle();
    expect(stored.id, breakfast.id);
    expect(stored.createdAt, breakfast.createdAt);
    expect(stored.nameSnapshot, 'Nasi putih');
    expect(stored.foodId, _riceId);
    expect(stored.foodType, FoodType.global);
    expect(stored.loggedDate, '2026-12-15');
    expect(stored.qtyG, 200);
    expect(stored.kcal, closeTo(260, 1e-9));
    expect(stored.protein, closeTo(5.4, 1e-9));
    expect(stored.carb, closeTo(56.4, 1e-9));
    expect(stored.fat, closeTo(0.6, 1e-9));
    expect(stored.meal, Meal.lunch);
    expect(stored.portionLabel, '2 centong');

    final outbox = await _allOutbox(harness.db);
    final forEntry = outbox.where((row) => row.rowId == breakfast.id).toList();
    expect(forEntry, hasLength(1));
    expect(forEntry.single.op, OutboxOp.update);
  });

  testWidgets('edit mode falls back to grams when the label is unknown', (
    tester,
  ) async {
    _useTallSurface(tester);
    final harness = _SheetHarness();
    addTearDown(harness.dispose);

    final entry = await harness.writer.addEntry(
      userId: _userId,
      name: 'Nasi putih',
      kcal100g: 100,
      qtyG: 120,
      meal: Meal.lunch,
      loggedDate: DateTime(2026, 12, 15),
      foodId: _riceId,
      portionLabel: '1 piring',
    );

    await tester.pumpWidget(
      harness.build(entry: entry, servings: _rice.servings),
    );
    await _tap(tester, find.byKey(const Key('open-sheet')));

    expect(_unitSelected(tester, 'gram'), isTrue);
    expect(_quantity(tester), '120');
    expect(_total(tester), 'Total: 120 kkal');

    // Save without changes keeps the snapshot identical.
    await _tap(tester, find.byKey(const Key('portion-save')));
    final stored = await (harness.db.select(
      harness.db.entries,
    )..where((row) => row.id.equals(entry.id))).getSingle();
    expect(stored.qtyG, 120);
    expect(stored.kcal, closeTo(120, 1e-9));
    expect(stored.portionLabel, '120 g');
  });

  testWidgets('delete asks for confirmation and soft deletes with outbox', (
    tester,
  ) async {
    _useTallSurface(tester);
    final harness = _SheetHarness();
    addTearDown(harness.dispose);

    final entry = await harness.writer.addEntry(
      userId: _userId,
      name: 'Nasi putih',
      kcal100g: 100,
      qtyG: 100,
      meal: Meal.breakfast,
      loggedDate: DateTime(2026, 12, 15),
      foodId: _riceId,
      portionLabel: '100 g',
    );

    await tester.pumpWidget(harness.build(entry: entry));
    await _tap(tester, find.byKey(const Key('open-sheet')));

    await _tap(tester, find.byKey(const Key('portion-delete')));
    expect(find.text('Hapus catatan?'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('portion-delete-cancel')));
    expect(find.byKey(const Key('portion-sheet')), findsOneWidget);

    await _tap(tester, find.byKey(const Key('portion-delete')));
    await _tap(tester, find.byKey(const Key('portion-delete-confirm')));
    expect(harness.syncTriggers, 1);
    expect(find.byKey(const Key('portion-sheet')), findsNothing);

    final stored = await (harness.db.select(
      harness.db.entries,
    )..where((row) => row.id.equals(entry.id))).getSingle();
    expect(stored.deletedAt, isNotNull);
    final outbox = await _allOutbox(harness.db);
    expect(outbox.single.op, OutboxOp.delete);
    expect(outbox.single.rowId, entry.id);
  });

  testWidgets('add mode has no delete action', (tester) async {
    _useTallSurface(tester);
    final harness = _SheetHarness();
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build(food: _rice));
    await _tap(tester, find.byKey(const Key('open-sheet')));
    expect(find.byKey(const Key('portion-delete')), findsNothing);
  });

  testWidgets('close button dismisses without writing anything', (
    tester,
  ) async {
    _useTallSurface(tester);
    final harness = _SheetHarness();
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build(food: _rice));
    await _tap(tester, find.byKey(const Key('open-sheet')));
    await _tap(tester, find.byKey(const Key('portion-close')));

    expect(find.byKey(const Key('portion-sheet')), findsNothing);
    expect(harness.syncTriggers, 0);
    expect(await _allEntries(harness.db), isEmpty);
    expect(await _allOutbox(harness.db), isEmpty);
  });

  testWidgets(
    'manual gram input previews live, confirms and keeps the stepper working',
    (tester) async {
      _useTallSurface(tester);
      final harness = _SheetHarness();
      addTearDown(harness.dispose);

      await tester.pumpWidget(harness.build(food: _rice));
      await _tap(tester, find.byKey(const Key('open-sheet')));

      expect(find.byKey(const Key('portion-quantity-input')), findsNothing);
      await _tap(tester, find.byKey(const Key('portion-quantity-edit')));
      expect(find.byKey(const Key('portion-quantity-input')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('portion-quantity-input')),
        '250',
      );
      await tester.pumpAndSettle();
      expect(find.text('Total: 325 kkal'), findsOneWidget);
      expect(find.text('P 6,75 g · K 70,5 g · L 0,75 g'), findsOneWidget);

      await _tap(tester, find.byKey(const Key('portion-quantity-confirm')));
      expect(find.byKey(const Key('portion-quantity-input')), findsNothing);
      expect(_quantity(tester), '250');

      await _tap(tester, find.byKey(const Key('portion-increment')));
      expect(_quantity(tester), '260');
      expect(_total(tester), 'Total: 338 kkal');
      await _tap(tester, find.byKey(const Key('portion-decrement')));
      expect(_quantity(tester), '250');

      await _tap(tester, find.byKey(const Key('portion-save')));
      expect(harness.syncTriggers, 1);
      final entry = (await _allEntries(harness.db)).single;
      expect(entry.qtyG, 250);
      expect(entry.kcal, closeTo(325, 1e-9));
      expect(entry.protein, closeTo(6.75, 1e-9));
      expect(entry.carb, closeTo(70.5, 1e-9));
      expect(entry.portionLabel, '250 g');
    },
  );

  testWidgets(
    'manual gram input rejects empty, 0 and too-large values and saves 1..5000',
    (tester) async {
      _useTallSurface(tester);
      final harness = _SheetHarness();
      addTearDown(harness.dispose);

      await tester.pumpWidget(harness.build(food: _rice));
      await _tap(tester, find.byKey(const Key('open-sheet')));
      await _tap(tester, find.byKey(const Key('portion-quantity-edit')));

      const invalid = <String, String>{
        '': 'Jumlah gram wajib diisi.',
        '0': 'Jumlah gram minimal 1 g.',
        '6000': 'Jumlah gram maksimal 5.000 g.',
      };
      for (final entry in invalid.entries) {
        await tester.enterText(
          find.byKey(const Key('portion-quantity-input')),
          entry.key,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('portion-gram-error')), findsOneWidget);
        expect(find.text(entry.value), findsOneWidget);

        await _tap(tester, find.byKey(const Key('portion-save')));
        expect(find.byKey(const Key('portion-sheet')), findsOneWidget);
        expect(await _allEntries(harness.db), isEmpty);
        expect(harness.syncTriggers, 0);
      }

      // 1 g is accepted (manual range starts at 1 g).
      await tester.enterText(
        find.byKey(const Key('portion-quantity-input')),
        '1',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('portion-gram-error')), findsNothing);
      await _tap(tester, find.byKey(const Key('portion-quantity-confirm')));
      expect(_quantity(tester), '1');

      // 5000 g is the upper bound and can be saved directly while editing.
      await _tap(tester, find.byKey(const Key('portion-quantity-edit')));
      await tester.enterText(
        find.byKey(const Key('portion-quantity-input')),
        '5000',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('portion-gram-error')), findsNothing);
      await _tap(tester, find.byKey(const Key('portion-save')));

      expect(harness.syncTriggers, 1);
      final entry = (await _allEntries(harness.db)).single;
      expect(entry.qtyG, 5000);
      expect(entry.kcal, closeTo(6500, 1e-9));
      expect(entry.portionLabel, '5000 g');
    },
  );

  testWidgets('edit mode accepts manual grams and rescales the snapshot', (
    tester,
  ) async {
    _useTallSurface(tester);
    final harness = _SheetHarness();
    addTearDown(harness.dispose);

    final entry = await harness.writer.addEntry(
      userId: _userId,
      name: 'Nasi putih',
      kcal100g: 130,
      protein100g: 2.7,
      carb100g: 28.2,
      fat100g: 0.3,
      qtyG: 150,
      meal: Meal.lunch,
      loggedDate: DateTime(2026, 12, 15),
      foodId: _riceId,
      portionLabel: '150 g',
    );

    await tester.pumpWidget(
      harness.build(entry: entry, servings: _rice.servings),
    );
    await _tap(tester, find.byKey(const Key('open-sheet')));
    expect(_unitSelected(tester, 'gram'), isTrue);
    expect(_quantity(tester), '150');

    await _tap(tester, find.byKey(const Key('portion-quantity-edit')));
    await tester.enterText(
      find.byKey(const Key('portion-quantity-input')),
      '200',
    );
    await tester.pumpAndSettle();
    expect(_total(tester), 'Total: 260 kkal');
    await _tap(tester, find.byKey(const Key('portion-quantity-confirm')));
    expect(_quantity(tester), '200');

    await _tap(tester, find.byKey(const Key('portion-save')));
    expect(harness.syncTriggers, 1);
    final stored = await (harness.db.select(
      harness.db.entries,
    )..where((row) => row.id.equals(entry.id))).getSingle();
    expect(stored.id, entry.id);
    expect(stored.createdAt, entry.createdAt);
    expect(stored.qtyG, 200);
    expect(stored.kcal, closeTo(260, 1e-9));
    expect(stored.protein, closeTo(5.4, 1e-9));
    expect(stored.carb, closeTo(56.4, 1e-9));
    expect(stored.fat, closeTo(0.6, 1e-9));
    expect(stored.portionLabel, '200 g');
  });

  testWidgets('serving units stay stepper-only (no manual input)', (
    tester,
  ) async {
    _useTallSurface(tester);
    final harness = _SheetHarness();
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build(food: _rice));
    await _tap(tester, find.byKey(const Key('open-sheet')));
    await _tap(tester, find.byKey(const Key('portion-unit-centong')));

    expect(_unitSelected(tester, 'centong'), isTrue);
    await _tap(tester, find.byKey(const Key('portion-quantity-edit')));
    expect(find.byKey(const Key('portion-quantity-input')), findsNothing);
    expect(_quantity(tester), '1');
  });
}
