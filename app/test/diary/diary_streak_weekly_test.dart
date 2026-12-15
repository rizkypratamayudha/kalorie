import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/db/db_dates.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/features/diary/diary_providers.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';

import 'diary_test_support.dart';

DateTime _daysAgo(DateTime today, int days) =>
    DateTime(today.year, today.month, today.day - days);

Future<void> _addEntry(
  DiaryHarness harness, {
  required DateTime day,
  required double kcal100g,
  required String id,
}) {
  return harness.writer.addEntry(
    userId: testUserId,
    name: 'Makanan $id',
    kcal100g: kcal100g,
    qtyG: 100,
    meal: Meal.breakfast,
    loggedDate: day,
    source: EntrySource.manual,
  );
}

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('id_ID');
  });

  testWidgets(
    'home shows streak chip and rolling 7-day summary from local entries',
    (tester) async {
      useTallSurface(tester);
      final harness = DiaryHarness();
      addTearDown(harness.dispose);
      await seedProfile(harness.db);
      final today = dayOnly(DateTime.now());

      // Today: 300 kcal across two entries; yesterday 500; two days ago 100.
      await _addEntry(harness, day: today, kcal100g: 100, id: 't1');
      await _addEntry(harness, day: today, kcal100g: 200, id: 't2');
      await _addEntry(harness, day: _daysAgo(today, 1), kcal100g: 500, id: 'y');
      await _addEntry(
        harness,
        day: _daysAgo(today, 2),
        kcal100g: 100,
        id: 'two',
      );
      // Outside the 7-day window; must not affect the summary.
      await _addEntry(
        harness,
        day: _daysAgo(today, 8),
        kcal100g: 900,
        id: 'old',
      );

      await tester.pumpWidget(harness.buildHome());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('diary-streak')), findsOneWidget);
      expect(find.text('3 hari beruntun'), findsOneWidget);
      expect(find.byKey(const Key('diary-weekly-summary')), findsOneWidget);
      expect(
        find.text('7 hari terakhir · rata-rata 300 kkal · 3 hari tercatat'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('streak continues from yesterday while today is empty', (
    tester,
  ) async {
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);
    final today = dayOnly(DateTime.now());

    await _addEntry(harness, day: _daysAgo(today, 1), kcal100g: 250, id: 'y');
    await _addEntry(harness, day: _daysAgo(today, 2), kcal100g: 150, id: 'two');

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('diary-empty-state')), findsOneWidget);
    expect(find.text('2 hari beruntun'), findsOneWidget);
    expect(
      find.text('7 hari terakhir · rata-rata 200 kkal · 2 hari tercatat'),
      findsOneWidget,
    );
  });

  testWidgets('streak hides when the chain does not reach yesterday', (
    tester,
  ) async {
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);
    final today = dayOnly(DateTime.now());
    await _addEntry(harness, day: _daysAgo(today, 2), kcal100g: 100, id: 'two');

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('diary-streak')), findsNothing);
    expect(find.textContaining('hari beruntun'), findsNothing);
    expect(find.byKey(const Key('diary-weekly-summary')), findsOneWidget);
    expect(
      find.text('7 hari terakhir · rata-rata 100 kkal · 1 hari tercatat'),
      findsOneWidget,
    );
  });

  testWidgets('empty week shows subtle copy and no streak chip', (
    tester,
  ) async {
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('diary-streak')), findsNothing);
    expect(find.byKey(const Key('diary-weekly-summary')), findsOneWidget);
    expect(find.text('Belum ada catatan minggu ini'), findsOneWidget);
  });

  testWidgets('streak and weekly strip react to a new entry', (tester) async {
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('diary-streak')), findsNothing);
    expect(find.text('Belum ada catatan minggu ini'), findsOneWidget);

    await _addEntry(
      harness,
      day: dayOnly(DateTime.now()),
      kcal100g: 100,
      id: 'new',
    );
    await tester.pumpAndSettle();

    expect(find.text('1 hari beruntun'), findsOneWidget);
    expect(
      find.text('7 hari terakhir · rata-rata 100 kkal · 1 hari tercatat'),
      findsOneWidget,
    );
  });

  test(
    'diaryActivityProvider uses profile target for the weekly summary',
    () async {
      final harness = DiaryHarness();
      addTearDown(harness.dispose);
      await seedProfile(harness.db, targetKcal: 1500);
      final today = dayOnly(DateTime.now());
      await _addEntry(harness, day: today, kcal100g: 100, id: 't');
      await _addEntry(harness, day: _daysAgo(today, 1), kcal100g: 200, id: 'y');

      final container = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(harness.db),
          currentUserIdProvider.overrideWithValue(testUserId),
        ],
      );
      addTearDown(container.dispose);
      // Keep the autoDispose provider alive while awaiting its future.
      final subscription = container.listen(
        diaryActivityProvider(today),
        (_, _) {},
      );
      addTearDown(subscription.close);

      final activity = await container.read(
        diaryActivityProvider(today).future,
      );
      expect(activity.streak, 2);
      expect(activity.weekly.daysLogged, 2);
      expect(activity.weekly.averageKcal, closeTo(150, 1e-9));
      expect(activity.weekly.averageTargetKcal, 1500);
      expect(activity.weekly.totalEntries, 2);
      expect(activity.weekly.onTargetDays, 2);
    },
  );
}
