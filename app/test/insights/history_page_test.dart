import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/ui/macro_bar.dart';
import 'package:kalori/features/insights/insights_format.dart';
import 'package:kalori/features/insights/presentation/history_calories_chart.dart';
import 'package:kalori/features/insights/presentation/history_page.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';

import 'insights_test_support.dart';

BarChartData _chartData(WidgetTester tester) {
  return tester.widget<BarChart>(find.byType(BarChart)).data;
}

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('id_ID');
  });

  testWidgets('shows a skeleton first, then the empty state with CTA', (
    tester,
  ) async {
    final harness = InsightsHarness();
    addTearDown(harness.dispose);
    await harness.seedProfile();

    await tester.pumpWidget(harness.buildHistory());
    expect(find.byKey(const Key('history-skeleton')), findsOneWidget);

    await tester.pumpAndSettle();

    expect(find.byKey(const Key('history-page')), findsOneWidget);
    expect(find.text('Riwayat'), findsOneWidget);
    expect(find.byKey(const Key('history-range-selector')), findsOneWidget);
    expect(find.text('7 hari'), findsOneWidget);
    expect(find.text('30 hari'), findsOneWidget);
    expect(find.byKey(const Key('history-skeleton')), findsNothing);
    expect(find.byKey(const Key('history-empty-state')), findsOneWidget);
    expect(find.text('Belum ada data'), findsOneWidget);
    expect(find.text('Mulai mencatat hari ini?'), findsOneWidget);
    expect(find.byKey(const Key('history-empty-cta')), findsOneWidget);
    expect(find.byKey(const Key('history-calories-chart')), findsNothing);
  });

  testWidgets('empty state CTA returns to Hari Ini', (tester) async {
    final harness = InsightsHarness();
    addTearDown(harness.dispose);
    await harness.seedProfile();

    await tester.pumpWidget(harness.buildHistoryWithRouter());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('history-empty-state')), findsOneWidget);

    await tester.tap(find.byKey(const Key('history-empty-cta')));
    await tester.pumpAndSettle();

    expect(find.text('home-marker'), findsOneWidget);
    expect(find.byKey(const Key('history-page')), findsNothing);
  });

  testWidgets('7-day chart, averages and target line reflect seeded entries', (
    tester,
  ) async {
    useTallInsightsSurface(tester);
    final harness = InsightsHarness();
    addTearDown(harness.dispose);
    await harness.seedProfile(
      targetKcal: 2000,
      proteinG: 100,
      carbG: 250,
      fatG: 60,
    );
    final today = insightsToday();
    final yesterday = daysAgo(today, 1);

    // Today: 500 + 300 = 800 kcal, P 30, C 100, F 15.
    await harness.addEntry(
      date: today,
      kcal: 500,
      protein: 20,
      carb: 60,
      fat: 10,
    );
    await harness.addEntry(
      date: today,
      kcal: 300,
      protein: 10,
      carb: 40,
      fat: 5,
    );
    // Yesterday: 1200 kcal, P 60, C 150, F 30.
    await harness.addEntry(
      date: yesterday,
      kcal: 1200,
      protein: 60,
      carb: 150,
      fat: 30,
    );

    await tester.pumpWidget(harness.buildHistory());
    await tester.pumpAndSettle();

    final data = _chartData(tester);
    expect(data.barGroups, hasLength(7));
    expect(data.barGroups[6].barRods.single.toY, closeTo(800, 1e-9));
    expect(data.barGroups[5].barRods.single.toY, closeTo(1200, 1e-9));

    // Days without entries are empty slots (transparent placeholder rod),
    // never painted as zero-valued bars.
    for (final index in [0, 1, 2, 3, 4]) {
      final rod = data.barGroups[index].barRods.single;
      expect(rod.toY, 0);
      expect(rod.color?.a, 0);
    }

    // Target line at profile.targetKcal, chart tall enough for it.
    final lines = data.extraLinesData.horizontalLines;
    expect(lines, hasLength(1));
    expect(lines.single.y, closeTo(2000, 1e-9));
    expect(lines.single.dashArray, isNotNull);
    expect(data.maxY, closeTo(2400, 1e-9));
    expect(data.minY, 0);

    // Averages over the 2 logged days: kcal 1000, P 45, C 125, F 22.5.
    expect(
      find.text('Rata-rata 1.000 kkal · target 2.000 kkal'),
      findsOneWidget,
    );
    expect(find.text('Dihitung dari 2 hari yang tercatat.'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('history-target-legend'))).data,
      'Target 2.000 kkal',
    );

    final protein = tester.widget<MacroBar>(
      find.byKey(const Key('history-macro-protein')),
    );
    final carb = tester.widget<MacroBar>(
      find.byKey(const Key('history-macro-carb')),
    );
    final fat = tester.widget<MacroBar>(
      find.byKey(const Key('history-macro-fat')),
    );
    expect(protein.value, closeTo(45, 1e-9));
    expect(protein.target, 100);
    expect(carb.value, closeTo(125, 1e-9));
    expect(carb.target, 250);
    expect(fat.value, closeTo(22.5, 1e-9));
    expect(fat.target, 60);
  });

  testWidgets('switching to 30 hari includes older entries and recomputes', (
    tester,
  ) async {
    useTallInsightsSurface(tester);
    final harness = InsightsHarness();
    addTearDown(harness.dispose);
    await harness.seedProfile();
    final today = insightsToday();

    await harness.addEntry(date: today, kcal: 800, protein: 30);
    await harness.addEntry(date: daysAgo(today, 1), kcal: 1200, protein: 60);
    await harness.addEntry(
      date: daysAgo(today, 10),
      kcal: 2000,
      protein: 90,
      carb: 200,
      fat: 50,
    );

    await tester.pumpWidget(harness.buildHistory());
    await tester.pumpAndSettle();

    expect(_chartData(tester).barGroups, hasLength(7));
    expect(
      find.text('Rata-rata 1.000 kkal · target 2.000 kkal'),
      findsOneWidget,
    );

    await tester.tap(find.text('30 hari'));
    await tester.pumpAndSettle();

    final month = _chartData(tester);
    expect(month.barGroups, hasLength(30));
    expect(month.barGroups[29].barRods.single.toY, closeTo(800, 1e-9));
    expect(month.barGroups[28].barRods.single.toY, closeTo(1200, 1e-9));
    expect(month.barGroups[19].barRods.single.toY, closeTo(2000, 1e-9));
    expect(month.barGroups[18].barRods.single.color?.a, 0);
    expect(month.extraLinesData.horizontalLines.single.y, closeTo(2000, 1e-9));

    // (800 + 1200 + 2000) / 3 = 1333.33 -> "1.333 kkal".
    expect(
      find.text('Rata-rata 1.333 kkal · target 2.000 kkal'),
      findsOneWidget,
    );
    expect(find.text('Dihitung dari 3 hari yang tercatat.'), findsOneWidget);
    final protein = tester.widget<MacroBar>(
      find.byKey(const Key('history-macro-protein')),
    );
    expect(protein.value, closeTo(60, 1e-9));

    await tester.tap(find.text('7 hari'));
    await tester.pumpAndSettle();
    expect(_chartData(tester).barGroups, hasLength(7));
    expect(
      find.text('Rata-rata 1.000 kkal · target 2.000 kkal'),
      findsOneWidget,
    );
  });

  testWidgets('range selector stays usable when only older data exists', (
    tester,
  ) async {
    useTallInsightsSurface(tester);
    final harness = InsightsHarness();
    addTearDown(harness.dispose);
    await harness.seedProfile();
    final today = insightsToday();
    await harness.addEntry(date: daysAgo(today, 10), kcal: 1500);

    await tester.pumpWidget(harness.buildHistory());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('history-empty-state')), findsOneWidget);

    await tester.tap(find.text('30 hari'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('history-empty-state')), findsNothing);
    final data = _chartData(tester);
    expect(data.barGroups, hasLength(30));
    expect(data.barGroups[19].barRods.single.toY, closeTo(1500, 1e-9));
    expect(
      find.text('Rata-rata 1.500 kkal · target 2.000 kkal'),
      findsOneWidget,
    );
    expect(find.text('Dihitung dari 1 hari yang tercatat.'), findsOneWidget);
  });

  testWidgets('tapping a bar opens the day summary sheet; empty days ignore', (
    tester,
  ) async {
    useTallInsightsSurface(tester);
    final harness = InsightsHarness();
    addTearDown(harness.dispose);
    await harness.seedProfile();
    final today = insightsToday();

    await harness.addEntry(
      date: today,
      kcal: 500,
      protein: 20,
      carb: 60,
      fat: 10,
    );
    await harness.addEntry(
      date: today,
      kcal: 300,
      protein: 10,
      carb: 40,
      fat: 5,
    );

    await tester.pumpWidget(harness.buildHistory());
    await tester.pumpAndSettle();

    final chart = find.byKey(const Key('history-calories-chart'));
    final rect = tester.getRect(chart);
    const left = HistoryCaloriesChart.leftAxisReservedSize;
    final slot = (rect.width - left) / 7;

    // Tap the column of today (index 6).
    await tester.tapAt(
      Offset(rect.left + left + slot * 6.5, rect.center.dy),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('day-summary-sheet')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('day-summary-date'))).data,
      formatHistoryDay(today),
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('day-summary-kcal'))).data,
      '800 kkal',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('day-summary-target'))).data,
      'Target 2.000 kkal',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('day-summary-macros'))).data,
      'Protein 30 g · Karbo 100 g · Lemak 15 g',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('day-summary-count'))).data,
      '2 catatan',
    );

    await tester.tap(find.byKey(const Key('day-summary-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('day-summary-sheet')), findsNothing);

    // Tap an empty column (index 0): nothing opens.
    await tester.tapAt(Offset(rect.left + left + slot * 0.5, rect.center.dy));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('day-summary-sheet')), findsNothing);
  });

  testWidgets('reactive: a new entry updates chart and averages', (
    tester,
  ) async {
    useTallInsightsSurface(tester);
    final harness = InsightsHarness();
    addTearDown(harness.dispose);
    await harness.seedProfile();
    final today = insightsToday();
    await harness.addEntry(date: today, kcal: 500, protein: 20);

    await tester.pumpWidget(harness.buildHistory());
    await tester.pumpAndSettle();
    expect(_chartData(tester).barGroups[6].barRods.single.toY, closeTo(500, 1e-9));
    expect(
      find.text('Rata-rata 500 kkal · target 2.000 kkal'),
      findsOneWidget,
    );

    await harness.addEntry(date: today, kcal: 700, protein: 40);
    await tester.pumpAndSettle();

    expect(
      _chartData(tester).barGroups[6].barRods.single.toY,
      closeTo(1200, 1e-9),
    );
    expect(
      find.text('Rata-rata 1.200 kkal · target 2.000 kkal'),
      findsOneWidget,
    );
    final protein = tester.widget<MacroBar>(
      find.byKey(const Key('history-macro-protein')),
    );
    expect(protein.value, closeTo(60, 1e-9));
  });

  testWidgets('signed-out placeholder renders without reading the database', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        currentUserIdProvider.overrideWithValue(null),
        appDatabaseProvider.overrideWith((ref) {
          throw StateError('database must not be read');
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: wrapInsightsApp(const HistoryPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('history-page')), findsOneWidget);
    expect(find.text('Riwayat'), findsOneWidget);
    expect(find.byKey(const Key('history-empty-state')), findsNothing);
    expect(find.byKey(const Key('history-skeleton')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
