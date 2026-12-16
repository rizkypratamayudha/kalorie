import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/nutrition/nutrition.dart';
import 'package:kalori/features/foods/food_format.dart';
import 'package:material_ui/material_ui.dart';

import 'activity_test_support.dart';

double _expectedTdee({
  Sex sex = Sex.male,
  String birthDate = '1990-01-01',
  int heightCm = 170,
  double weightKg = 70,
  ActivityLevel activityLevel = ActivityLevel.light,
}) {
  final bmr = bmrMifflinStJeor(
    sex: sex,
    weightKg: weightKg,
    heightCm: heightCm.toDouble(),
    age: ageFromBirthDate(DateTime.parse(birthDate)),
  );
  return bmr * activityFactor(activityLevel);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('id_ID');
  });

  testWidgets('adds a MET activity with live preview and updates summary', (
    tester,
  ) async {
    useTallActivitySurface(tester);
    final harness = ActivityHarness();
    addTearDown(harness.dispose);
    await harness.seedProfile();
    await harness.seedWeight(kg: 70);

    await tester.pumpWidget(harness.buildActivity());
    await tester.pumpAndSettle();

    final tdee = _expectedTdee();
    expect(find.byKey(const Key('activity-page')), findsOneWidget);
    expect(find.text('Belum ada aktivitas hari ini'), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('activity-summary-total')))
          .data,
      formatKcal(tdee),
    );

    await _tap(tester, find.byKey(const Key('activity-add')));
    expect(find.byKey(const Key('activity-sheet')), findsOneWidget);
    expect(find.byKey(const Key('activity-duration')), findsOneWidget);
    // Weight is prefilled from the latest weight log (70).
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('activity-weight')))
          .controller
          ?.text,
      '70',
    );

    await tester.enterText(find.byKey(const Key('activity-duration')), '30');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const Key('activity-kcal-preview-value')))
          .data,
      '105 kkal',
    );

    await _tap(tester, find.byKey(const Key('activity-save')));
    expect(find.byKey(const Key('activity-sheet')), findsNothing);
    expect(find.text('Jalan santai'), findsOneWidget);
    expect(find.text('105 kkal'), findsOneWidget);
    expect(find.byKey(const Key('activity-empty-state')), findsNothing);
    expect(harness.syncTriggers, 1);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('activity-summary-total')))
          .data,
      formatKcal(tdee + 105),
    );
    expect(
      tester
          .widget<Text>(find.byKey(const Key('activity-summary-breakdown')))
          .data,
      contains('TDEE ${formatKcal(tdee)} + aktivitas 105 kkal'),
    );

    final rows = await harness.db.select(harness.db.activities).get();
    expect(rows, hasLength(1));
    expect(rows.single.kcalBurned, 105);
  });

  testWidgets('validates duration and weight before saving', (tester) async {
    useTallActivitySurface(tester);
    final harness = ActivityHarness();
    addTearDown(harness.dispose);
    await harness.seedProfile();
    await harness.seedWeight(kg: 70);

    await tester.pumpWidget(harness.buildActivity());
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const Key('activity-add')));

    await tester.enterText(find.byKey(const Key('activity-duration')), '0');
    await tester.enterText(find.byKey(const Key('activity-weight')), '10');
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const Key('activity-save')));

    expect(
      find.text('Durasi harus antara 1 dan 1.440 menit.'),
      findsOneWidget,
    );
    expect(
      find.text('Berat badan harus antara 20 dan 400 kg.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('activity-sheet')), findsOneWidget);
    expect(await harness.db.select(harness.db.activities).get(), isEmpty);
    expect(harness.syncTriggers, 0);
  });

  testWidgets('selecting a preset updates the burn preview', (tester) async {
    useTallActivitySurface(tester);
    final harness = ActivityHarness();
    addTearDown(harness.dispose);
    await harness.seedProfile();
    await harness.seedWeight(kg: 70);

    await tester.pumpWidget(harness.buildActivity());
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(const Key('activity-add')));

    await tester.tap(find.byKey(const Key('activity-preset')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lari · 8 MET').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('activity-duration')), '30');
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<Text>(find.byKey(const Key('activity-kcal-preview-value')))
          .data,
      '280 kkal',
    );
  });

  testWidgets('swipe left deletes an activity with undo', (tester) async {
    useTallActivitySurface(tester);
    final harness = ActivityHarness();
    addTearDown(harness.dispose);
    await harness.seedProfile();
    await harness.seedWeight(kg: 70);
    final activity = await harness.addActivity();

    await tester.pumpWidget(harness.buildActivity());
    await tester.pumpAndSettle();

    await tester.drag(
      find.byKey(Key('activity-item-${activity.id}')),
      const Offset(-220, 0),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(Key('activity-item-${activity.id}')), findsNothing);
    expect(find.text('Jalan santai dihapus'), findsOneWidget);
    expect(harness.syncTriggers, 1);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(find.byKey(Key('activity-item-${activity.id}')), findsOneWidget);
    expect(harness.syncTriggers, 2);
    final rows = await harness.db.select(harness.db.activities).get();
    expect(rows.single.deletedAt, isNull);
  });

  testWidgets('deletes an activity after confirmation', (tester) async {
    useTallActivitySurface(tester);
    final harness = ActivityHarness();
    addTearDown(harness.dispose);
    await harness.seedProfile();
    await harness.seedWeight(kg: 70);
    final activity = await harness.addActivity();

    await tester.pumpWidget(harness.buildActivity());
    await tester.pumpAndSettle();

    expect(find.byKey(Key('activity-item-${activity.id}')), findsOneWidget);
    await _tap(tester, find.byKey(Key('activity-delete-${activity.id}')));
    expect(find.text('Hapus aktivitas?'), findsOneWidget);

    await _tap(tester, find.byKey(const Key('activity-delete-cancel')));
    expect(find.byKey(Key('activity-item-${activity.id}')), findsOneWidget);
    expect(harness.syncTriggers, 0);

    await _tap(tester, find.byKey(Key('activity-delete-${activity.id}')));
    await _tap(tester, find.byKey(const Key('activity-delete-confirm')));
    expect(find.byKey(Key('activity-item-${activity.id}')), findsNothing);
    expect(find.text('Belum ada aktivitas hari ini'), findsOneWidget);
    expect(harness.syncTriggers, 1);

    final rows = await harness.db.select(harness.db.activities).get();
    expect(rows.single.deletedAt, isNotNull);
  });

  testWidgets('shows activity-only summary when no weight log exists', (
    tester,
  ) async {
    useTallActivitySurface(tester);
    final harness = ActivityHarness();
    addTearDown(harness.dispose);
    await harness.seedProfile();

    await tester.pumpWidget(harness.buildActivity());
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<Text>(find.byKey(const Key('activity-summary-total')))
          .data,
      '—',
    );
    expect(
      tester
          .widget<Text>(find.byKey(const Key('activity-summary-breakdown')))
          .data,
      contains('TDEE belum tersedia'),
    );

    await _tap(tester, find.byKey(const Key('activity-add')));
    await tester.enterText(find.byKey(const Key('activity-duration')), '30');
    await tester.enterText(find.byKey(const Key('activity-weight')), '60');
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const Key('activity-kcal-preview-value')))
          .data,
      '90 kkal',
    );
    await _tap(tester, find.byKey(const Key('activity-save')));

    expect(find.text('90 kkal'), findsWidgets);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('activity-summary-total')))
          .data,
      '90 kkal',
    );
  });

  testWidgets('renders placeholder when signed out', (tester) async {
    final harness = ActivityHarness(userId: null);
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.buildActivity());
    await tester.pumpAndSettle();
    expect(find.text('Belum ada aktivitas.'), findsOneWidget);
  });
}
