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
    'Quick Calories validates input, logs entry with macros & meal, and supports Undo',
    (tester) async {
      useTallSurface(tester);
      final harness = SearchHarness();
      addTearDown(harness.dispose);
      await seedCatalog(harness.db);

      await tester.pumpWidget(
        harness.build(
          meal: Meal.lunch,
          date: DateTime(2026, 12, 16),
          clock: () => DateTime(2026, 12, 16, 12),
        ),
      );
      await tester.pumpAndSettle();

      await tapAndSettle(tester, find.byKey(const Key('food-search-quick-kcal')));
      expect(find.byKey(const Key('quick-calorie-sheet')), findsOneWidget);

      // Empty calories shows inline validation error.
      await tapAndSettle(tester, find.byKey(const Key('quick-calorie-save')));
      expect(find.byKey(const Key('quick-calorie-error')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('quick-calorie-kcal')),
        '420',
      );
      await tester.enterText(
        find.byKey(const Key('quick-calorie-name')),
        'Makan kondangan',
      );
      await tester.enterText(
        find.byKey(const Key('quick-calorie-protein')),
        '18',
      );
      await tester.enterText(
        find.byKey(const Key('quick-calorie-carb')),
        '45',
      );
      await tester.enterText(
        find.byKey(const Key('quick-calorie-fat')),
        '16',
      );
      await tapAndSettle(
        tester,
        find.byKey(const Key('quick-calorie-meal-dinner')),
      );
      await tapAndSettle(tester, find.byKey(const Key('quick-calorie-save')));

      expect(find.byKey(const Key('quick-calorie-sheet')), findsNothing);
      expect(find.text('Makan kondangan (420 kkal) ditambahkan'), findsOneWidget);
      expect(find.byKey(const Key('food-search-session-bar')), findsOneWidget);
      expect(find.text('+420 kkal'), findsOneWidget);
      expect(harness.syncTriggers, 1);

      final entries = await harness.db.select(harness.db.entries).get();
      expect(entries, hasLength(1));
      final entry = entries.single;
      expect(entry.nameSnapshot, 'Makan kondangan');
      expect(entry.kcal, closeTo(420, 1e-6));
      expect(entry.protein, closeTo(18, 1e-6));
      expect(entry.carb, closeTo(45, 1e-6));
      expect(entry.fat, closeTo(16, 1e-6));
      expect(entry.meal, Meal.dinner);
      expect(entry.loggedDate, '2026-12-16');
      expect(entry.foodId, isNull);
      expect(entry.portionLabel, 'Catat cepat');

      // Undo soft-deletes the quick entry and hides the session summary bar.
      await tapAndSettle(tester, find.byKey(const Key('snackbar-undo')));
      expect(harness.syncTriggers, 2);
      expect(find.byKey(const Key('food-search-session-bar')), findsNothing);
      final afterUndo = await harness.db.select(harness.db.entries).get();
      expect(afterUndo.single.deletedAt, isNotNull);
    },
  );
}
