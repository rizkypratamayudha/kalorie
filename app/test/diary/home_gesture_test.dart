import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/db/db_dates.dart';
import 'package:kalori/features/foods/food_format.dart';
import 'package:material_ui/material_ui.dart';

import 'diary_test_support.dart';

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('id_ID');
  });

  testWidgets('horizontal swipe switches the selected diary day', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();

    String dayLabel() =>
        tester.widget<Text>(find.byKey(const Key('diary-day-label'))).data!;

    expect(dayLabel(), 'Hari ini');

    // Swipe right -> previous day.
    await tester.drag(
      find.byKey(const Key('diary-swipe-area')),
      const Offset(180, 0),
    );
    await tester.pumpAndSettle();
    final today = dayOnly(DateTime.now());
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    expect(dayLabel(), formatDiaryDate(yesterday));

    // Swipe left -> back to today.
    await tester.drag(
      find.byKey(const Key('diary-swipe-area')),
      const Offset(-180, 0),
    );
    await tester.pumpAndSettle();
    expect(dayLabel(), 'Hari ini');

    // Swipe left from today must not navigate into the future.
    await tester.drag(
      find.byKey(const Key('diary-swipe-area')),
      const Offset(-180, 0),
    );
    await tester.pumpAndSettle();
    expect(dayLabel(), 'Hari ini');
  });

  testWidgets('small horizontal movement does not change the day', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();

    await tester.drag(
      find.byKey(const Key('diary-swipe-area')),
      const Offset(20, 0),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('diary-day-label'))).data,
      'Hari ini',
    );
  });

  testWidgets('7-day calendar strip switches day and jump-today returns to today', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();

    final today = dayOnly(DateTime.now());
    final twoDaysAgo = DateTime(today.year, today.month, today.day - 2);

    expect(find.byKey(const Key('diary-week-strip')), findsOneWidget);
    expect(find.byKey(const Key('diary-jump-today')), findsNothing);

    await tester.tap(find.byKey(Key('diary-week-day-${dayKey(twoDaysAgo)}')));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(const Key('diary-day-label'))).data,
      formatDiaryDate(twoDaysAgo),
    );
    expect(find.byKey(const Key('diary-jump-today')), findsOneWidget);

    await tester.tap(find.byKey(const Key('diary-jump-today')));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(const Key('diary-day-label'))).data,
      'Hari ini',
    );
    expect(find.byKey(const Key('diary-jump-today')), findsNothing);
  });
}
