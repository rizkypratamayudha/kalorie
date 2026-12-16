import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:material_ui/material_ui.dart';

import 'diary_test_support.dart';

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('id_ID');
  });

  testWidgets(
    'swipe left on a diary entry deletes it with undo without changing the day',
    (tester) async {
      useTallSurface(tester);
      final harness = DiaryHarness();
      addTearDown(harness.dispose);
      await seedProfile(harness.db);
      final entry = await harness.writer.addEntry(
        userId: testUserId,
        name: 'Nasi putih',
        kcal100g: 100,
        qtyG: 150,
        meal: Meal.breakfast,
        loggedDate: DateTime.now(),
      );

      await tester.pumpWidget(harness.buildHome());
      await tester.pumpAndSettle();

      final entryFinder = find.byKey(Key('diary-entry-${entry.id}'));
      expect(entryFinder, findsOneWidget);

      await tester.drag(entryFinder, const Offset(-220, 0));
      await tester.pumpAndSettle();

      expect(entryFinder, findsNothing);
      expect(
        tester.widget<Text>(find.byKey(const Key('diary-day-label'))).data,
        'Hari ini',
      );
      expect(find.text('Nasi putih dihapus'), findsOneWidget);
      expect(harness.syncTriggers, 1);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(entryFinder, findsOneWidget);
      expect(harness.syncTriggers, 2);
      final row = await (harness.db.select(
        harness.db.entries,
      )..where((r) => r.id.equals(entry.id))).getSingle();
      expect(row.deletedAt, isNull);
    },
  );
}
