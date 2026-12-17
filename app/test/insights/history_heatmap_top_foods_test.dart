import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/db/db_dates.dart';
import 'package:material_ui/material_ui.dart';

import 'insights_test_support.dart';

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('id_ID');
  });

  testWidgets(
    'HistoryPage renders adherence heatmap, opens day summary on tap, and toggles top foods',
    (tester) async {
      useTallInsightsSurface(tester, height: 2400);
      final harness = InsightsHarness();
      addTearDown(harness.dispose);
      await harness.seedProfile(targetKcal: 2000);

      final today = insightsToday();
      final yesterday = daysAgo(today, 1);

      // Today: on target (1.200 kkal).
      await harness.addEntry(
        date: today,
        name: 'Nasi putih',
        kcal: 600,
        protein: 10,
      );
      await harness.addEntry(
        date: today,
        name: 'Dada ayam',
        kcal: 400,
        protein: 60,
      );
      await harness.addEntry(
        date: today,
        name: 'Nasi putih',
        kcal: 200,
        protein: 4,
      );

      // Yesterday: over target (2.500 kkal).
      await harness.addEntry(
        date: yesterday,
        name: 'Martabak manis',
        kcal: 2500,
        protein: 20,
      );

      await tester.pumpWidget(harness.buildHistory());
      await tester.pumpAndSettle();

      // Heatmap card & adherence count: 1 of 2 logged days on target.
      expect(find.byKey(const Key('history-heatmap-card')), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('history-heatmap-summary')))
            .data,
        '1 dari 2 hari tercatat sesuai target',
      );

      // Top foods default to Kalori: Martabak manis (2.500 kkal) #1, Nasi putih (800 kkal) #2.
      expect(find.byKey(const Key('history-top-foods-card')), findsOneWidget);
      expect(find.text('Martabak manis'), findsOneWidget);
      expect(find.text('Nasi putih'), findsOneWidget);
      expect(find.textContaining('2× · 800 kkal'), findsOneWidget);

      // Toggle to Protein: Dada ayam (60 g) appears prominently.
      await tester.tap(find.byKey(const Key('history-top-mode-protein')));
      await tester.pumpAndSettle();
      expect(find.text('Dada ayam'), findsOneWidget);
      expect(find.textContaining('1× · 60 g'), findsOneWidget);

      // Tapping a logged day tile in the heatmap opens the day summary sheet.
      await tester.tap(
        find.byKey(Key('history-heatmap-day-${dayKey(today)}')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('day-summary-sheet')), findsOneWidget);
    },
  );
}
