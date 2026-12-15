import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/nutrition/nutrition.dart';
import 'package:kalori/features/foods/food_format.dart';
import 'package:material_ui/material_ui.dart';

import 'diary_test_support.dart';

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('id_ID');
  });

  double expectedTdee() {
    final bmr = bmrMifflinStJeor(
      sex: Sex.female,
      weightKg: 70,
      heightCm: 160,
      age: ageFromBirthDate(DateTime(1998, 1, 1)),
    );
    return bmr * activityFactor(ActivityLevel.light);
  }

  testWidgets('home shows calories out card with TDEE + activities', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);
    await harness.writer.upsertWeight(
      userId: testUserId,
      loggedDate: DateTime.now(),
      weightKg: 70,
    );
    await harness.writer.addActivity(
      userId: testUserId,
      activityName: 'Jalan santai',
      met: 3.0,
      durationMin: 30,
      weightKg: 70,
      loggedDate: DateTime.now(),
    );

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();

    final tdee = expectedTdee();
    expect(find.byKey(const Key('diary-calories-out')), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('diary-calories-out-total')))
          .data,
      formatKcal(tdee + 105),
    );
    expect(
      tester
          .widget<Text>(find.byKey(const Key('diary-calories-out-breakdown')))
          .data,
      'TDEE ${formatKcal(tdee)} + aktivitas 105 kkal',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('diary-energy-balance'))).data,
      'Belum ada makanan tercatat',
    );
    expect(find.byKey(const Key('diary-activity-add')), findsOneWidget);
  });

  testWidgets('home shows a deficit when intake is below estimated out', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);
    await harness.writer.upsertWeight(
      userId: testUserId,
      loggedDate: DateTime.now(),
      weightKg: 70,
    );
    await harness.writer.addEntry(
      userId: testUserId,
      name: 'Nasi putih',
      kcal100g: 100,
      qtyG: 300,
      meal: Meal.breakfast,
      loggedDate: DateTime.now(),
    );

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();

    final deficit = expectedTdee() - 300;
    expect(
      tester.widget<Text>(find.byKey(const Key('diary-energy-balance'))).data,
      'Defisit ${formatKcal(deficit)} hari ini',
    );
  });

  testWidgets('home shows TDEE unavailable when no weight is logged', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<Text>(find.byKey(const Key('diary-calories-out-total')))
          .data,
      '—',
    );
    expect(
      tester
          .widget<Text>(find.byKey(const Key('diary-calories-out-breakdown')))
          .data,
      'TDEE belum tersedia — catat berat badan',
    );
    expect(find.byKey(const Key('diary-energy-balance')), findsNothing);
  });
}
