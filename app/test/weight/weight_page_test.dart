import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/db/db_dates.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/theme/app_tokens.dart';
import 'package:kalori/features/foods/food_format.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:kalori/features/weight/presentation/weight_page.dart';
import 'package:kalori/features/weight/weight_format.dart';
import 'package:material_ui/material_ui.dart';

import 'weight_test_support.dart';

LineChartData _lineChartData(WidgetTester tester) {
  return tester.widget<LineChart>(find.byType(LineChart)).data;
}

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('id_ID');
  });

  testWidgets('shows a skeleton first, then the empty state with CTA', (
    tester,
  ) async {
    final harness = WeightHarness();
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.buildWeight());
    expect(find.byKey(const Key('weight-skeleton')), findsOneWidget);

    await tester.pumpAndSettle();

    expect(find.byKey(const Key('weight-page')), findsOneWidget);
    expect(find.text('Berat badan'), findsOneWidget);
    expect(find.byKey(const Key('weight-skeleton')), findsNothing);
    expect(find.byKey(const Key('weight-empty-state')), findsOneWidget);
    expect(find.text('Belum ada catatan berat badan'), findsOneWidget);
    expect(
      find.text('Catat berat hari ini untuk mulai melihat tren.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('weight-empty-cta')), findsOneWidget);
    expect(find.byType(LineChart), findsNothing);
  });

  testWidgets(
    'shows latest weight, 30-day delta and raw + moving-average chart',
    (tester) async {
      useTallWeightSurface(tester);
      final harness = WeightHarness();
      addTearDown(harness.dispose);
      final today = weightToday();

      await harness.seedWeight(date: weightDaysAgo(today, 25), kg: 72);
      await harness.seedWeight(date: weightDaysAgo(today, 10), kg: 71);
      await harness.seedWeight(date: weightDaysAgo(today, 3), kg: 70.5);
      await harness.seedWeight(date: today, kg: 70);

      await tester.pumpWidget(harness.buildWeight());
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('weight-latest'))).data,
        '70,0 kg',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('weight-latest-date'))).data,
        'Dicatat ${formatWeightLongDate(today)}',
      );

      // Earliest log inside the last 30 days is 72.0 -> 70.0 - 72.0 = -2.0.
      expect(find.byKey(const Key('weight-delta')), findsOneWidget);
      expect(find.byKey(const Key('weight-delta-empty')), findsNothing);
      expect(find.text('2,0 kg dalam 30 hari'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_downward), findsOneWidget);

      final data = _lineChartData(tester);
      expect(data.lineBarsData, hasLength(2));
      final raw = data.lineBarsData[0];
      final average = data.lineBarsData[1];
      expect(raw.spots, hasLength(4));
      expect(average.spots, hasLength(4));

      // X axis = calendar days since the first log (0, 15, 22, 25).
      expect(raw.spots.map((spot) => spot.x).toList(), [0, 15, 22, 25]);
      expect(
        raw.spots.map((spot) => spot.y).toList(),
        [72, 71, 70.5, 70],
      );

      // Moving averages: [72], [71], [70.5], [70.5, 70] -> 70.25.
      expect(average.spots[0].y, closeTo(72, 1e-9));
      expect(average.spots[1].y, closeTo(71, 1e-9));
      expect(average.spots[2].y, closeTo(70.5, 1e-9));
      expect(average.spots[3].y, closeTo(70.25, 1e-9));

      // Chart has no axis titles of its own; first and last dates sit below.
      expect(data.titlesData.show, isFalse);
      final dates = find.byKey(const Key('weight-chart-dates'));
      expect(
        find.descendant(
          of: dates,
          matching: find.text(formatWeightShortDate(weightDaysAgo(today, 25))),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: dates,
          matching: find.text(formatWeightShortDate(today)),
        ),
        findsOneWidget,
      );

      // Recent logs list, newest first.
      expect(
        find.byKey(Key('weight-history-${dayKey(today)}')),
        findsOneWidget,
      );
      expect(
        find.byKey(Key('weight-history-${dayKey(weightDaysAgo(today, 25))}')),
        findsOneWidget,
      );

      // Today already has a log, so the button offers an update.
      expect(find.byKey(const Key('weight-log-button')), findsOneWidget);
      expect(find.text('Perbarui berat hari ini'), findsOneWidget);
    },
  );

  testWidgets('single log shows a centered point and no delta yet', (
    tester,
  ) async {
    useTallWeightSurface(tester);
    final harness = WeightHarness();
    addTearDown(harness.dispose);
    final today = weightToday();
    await harness.seedWeight(date: today, kg: 68.4);

    await tester.pumpWidget(harness.buildWeight());
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(const Key('weight-latest'))).data,
      '68,4 kg',
    );
    expect(find.byKey(const Key('weight-delta')), findsNothing);
    expect(find.byKey(const Key('weight-delta-empty')), findsOneWidget);
    expect(
      find.text('Catat beberapa hari lagi untuk melihat tren 30 hari.'),
      findsOneWidget,
    );

    final data = _lineChartData(tester);
    expect(data.lineBarsData[0].spots, hasLength(1));
    expect(data.lineBarsData[0].spots.single.y, closeTo(68.4, 1e-9));
    expect(data.lineBarsData[1].spots.single.y, closeTo(68.4, 1e-9));
    expect(data.minX, -0.5);
    expect(data.maxX, 0.5);
    expect(tester.takeException(), isNull);
  });

  testWidgets('delta copy stays neutral for an increase and for no change', (
    tester,
  ) async {
    useTallWeightSurface(tester);
    final upHarness = WeightHarness();
    addTearDown(upHarness.dispose);
    final today = weightToday();
    await upHarness.seedWeight(date: weightDaysAgo(today, 10), kg: 70);
    await upHarness.seedWeight(date: today, kg: 71.5);

    await tester.pumpWidget(upHarness.buildWeight());
    await tester.pumpAndSettle();

    expect(find.text('1,5 kg dalam 30 hari'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
    expect(find.byIcon(Icons.arrow_downward), findsNothing);
    final deltaText = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const Key('weight-delta')),
        matching: find.text('1,5 kg dalam 30 hari'),
      ),
    );
    expect(deltaText.style?.color, AppPalette.light.textSecondary);

    final flatHarness = WeightHarness();
    addTearDown(flatHarness.dispose);
    await flatHarness.seedWeight(date: weightDaysAgo(today, 5), kg: 70);
    await flatHarness.seedWeight(date: today, kg: 70);

    await tester.pumpWidget(flatHarness.buildWeight());
    await tester.pumpAndSettle();

    expect(find.text('Stabil dalam 30 hari'), findsOneWidget);
    expect(find.byIcon(Icons.remove), findsOneWidget);
  });

  testWidgets(
    'logging from the empty state saves via SyncWriter, triggers sync, '
    'and refreshes the screen',
    (tester) async {
      useTallWeightSurface(tester);
      final harness = WeightHarness();
      addTearDown(harness.dispose);
      final today = weightToday();

      await tester.pumpWidget(harness.buildWeight());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('weight-empty-state')), findsOneWidget);

      await tester.tap(find.byKey(const Key('weight-empty-cta')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('weight-log-sheet')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('weight-sheet-title'))).data,
        'Catat berat hari ini',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('weight-sheet-date'))).data,
        formatDiaryDate(today),
      );

      // Dot decimal is accepted.
      await tester.enterText(find.byKey(const Key('weight-input')), '70.5');
      await tester.tap(find.byKey(const Key('weight-save')));
      await tester.pumpAndSettle();

      expect(harness.syncTriggers, 1);
      expect(find.byKey(const Key('weight-log-sheet')), findsNothing);
      expect(find.text('Berat tersimpan'), findsOneWidget);

      final rows = await harness.db.select(harness.db.weightLogs).get();
      expect(rows, hasLength(1));
      final saved = rows.single;
      expect(saved.userId, weightTestUserId);
      expect(saved.loggedDate, dayKey(today));
      expect(saved.weightKg, closeTo(70.5, 1e-9));

      final outbox = await (harness.db.select(
        harness.db.outbox,
      )..where((row) => row.rowId.equals(saved.id))).get();
      expect(outbox, hasLength(1));
      expect(outbox.single.table_name, 'weight_logs');
      expect(outbox.single.op, OutboxOp.insert);
      expect(outbox.single.payload, contains('"weight_kg":70.5'));

      expect(find.byKey(const Key('weight-empty-state')), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(const Key('weight-latest'))).data,
        '70,5 kg',
      );
      expect(find.byKey(const Key('weight-chart')), findsOneWidget);
      expect(find.text('Perbarui berat hari ini'), findsOneWidget);
    },
  );

  testWidgets('editing today updates the same row and stays one per day', (
    tester,
  ) async {
    useTallWeightSurface(tester);
    final harness = WeightHarness();
    addTearDown(harness.dispose);
    final today = weightToday();
    final existing = await harness.seedWeight(date: today, kg: 68.4);

    await tester.pumpWidget(harness.buildWeight());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('weight-log-button')));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(const Key('weight-sheet-title'))).data,
      'Perbarui berat hari ini',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('weight-input')))
          .controller
          ?.text,
      '68,4',
    );

    // Comma decimal is accepted.
    await tester.enterText(find.byKey(const Key('weight-input')), '67,8');
    await tester.tap(find.byKey(const Key('weight-save')));
    await tester.pumpAndSettle();

    expect(harness.syncTriggers, 1);
    final rows = await harness.db.select(harness.db.weightLogs).get();
    expect(rows, hasLength(1));
    expect(rows.single.id, existing.id);
    expect(rows.single.weightKg, closeTo(67.8, 1e-9));
    expect(rows.single.loggedDate, dayKey(today));

    final outbox = await (harness.db.select(
      harness.db.outbox,
    )..where((row) => row.rowId.equals(existing.id))).get();
    expect(outbox, hasLength(1));
    expect(outbox.single.op, OutboxOp.update);
    expect(outbox.single.payload, contains('"weight_kg":67.8'));

    expect(
      tester.widget<Text>(find.byKey(const Key('weight-latest'))).data,
      '67,8 kg',
    );
    expect(find.text('Berat tersimpan'), findsOneWidget);
  });

  testWidgets('validation rejects out-of-range and malformed input inline', (
    tester,
  ) async {
    useTallWeightSurface(tester);
    final harness = WeightHarness();
    addTearDown(harness.dispose);
    final today = weightToday();

    await tester.pumpWidget(harness.buildWeight());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('weight-empty-cta')));
    await tester.pumpAndSettle();

    Future<void> submit(String raw) async {
      await tester.enterText(find.byKey(const Key('weight-input')), raw);
      await tester.tap(find.byKey(const Key('weight-save')));
      await tester.pumpAndSettle();
    }

    String? errorText() {
      final finder = find.byKey(const Key('weight-input-error'));
      if (finder.evaluate().isEmpty) return null;
      return tester.widget<Text>(finder).data;
    }

    await submit('19,9');
    expect(errorText(), 'Berat badan harus antara 20 dan 400 kg.');
    expect(find.byKey(const Key('weight-log-sheet')), findsOneWidget);
    expect(harness.syncTriggers, 0);
    expect(await harness.db.select(harness.db.weightLogs).get(), isEmpty);

    await submit('400,1');
    expect(errorText(), 'Berat badan harus antara 20 dan 400 kg.');
    expect(harness.syncTriggers, 0);
    expect(await harness.db.select(harness.db.weightLogs).get(), isEmpty);

    await submit('abc');
    expect(errorText(), 'Masukkan angka berat badan yang valid.');
    expect(harness.syncTriggers, 0);

    await submit('0');
    expect(errorText(), 'Berat badan harus antara 20 dan 400 kg.');
    expect(harness.syncTriggers, 0);

    // The lower bound itself is accepted.
    await submit('20');
    expect(harness.syncTriggers, 1);
    expect(find.byKey(const Key('weight-log-sheet')), findsNothing);
    final rows = await harness.db.select(harness.db.weightLogs).get();
    expect(rows, hasLength(1));
    expect(rows.single.weightKg, closeTo(20, 1e-9));
    expect(rows.single.loggedDate, dayKey(today));
  });

  testWidgets('reactive: local weight changes refresh latest, delta and chart', (
    tester,
  ) async {
    useTallWeightSurface(tester);
    final harness = WeightHarness();
    addTearDown(harness.dispose);
    final today = weightToday();
    await harness.seedWeight(date: today, kg: 68.4);

    await tester.pumpWidget(harness.buildWeight());
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('weight-latest'))).data,
      '68,4 kg',
    );
    expect(find.byKey(const Key('weight-delta-empty')), findsOneWidget);

    // Same-day upsert (e.g. sync pull) replaces the value.
    await harness.seedWeight(date: today, kg: 67.2);
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('weight-latest'))).data,
      '67,2 kg',
    );
    expect(_lineChartData(tester).lineBarsData[0].spots, hasLength(1));

    // A second day adds a point and makes the 30-day delta computable.
    await harness.seedWeight(date: weightDaysAgo(today, 1), kg: 68);
    await tester.pumpAndSettle();
    expect(_lineChartData(tester).lineBarsData[0].spots, hasLength(2));
    expect(find.byKey(const Key('weight-delta')), findsOneWidget);
    expect(find.text('0,8 kg dalam 30 hari'), findsOneWidget);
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
        child: wrapWeightApp(const WeightPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('weight-page')), findsOneWidget);
    expect(find.text('Berat badan'), findsOneWidget);
    expect(find.text('Belum ada catatan berat badan.'), findsOneWidget);
    expect(find.byKey(const Key('weight-skeleton')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
