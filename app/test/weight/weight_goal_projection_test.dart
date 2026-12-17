import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/features/weight/weight_trend.dart';
import 'package:material_ui/material_ui.dart';

import 'weight_test_support.dart';

WeightLog _log(String date, double kg) => WeightLog(
  id: 'w-$date',
  userId: weightTestUserId,
  weightKg: kg,
  loggedDate: date,
  createdAt: DateTime.utc(2026, 12, 1),
  updatedAt: DateTime.utc(2026, 12, 1),
);

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('id_ID');
  });

  group('WeightTrend.projectGoal', () {
    test('projects arrival date from actual 30-day losing rate', () {
      final trend = WeightTrend.fromLogs([
        _log('2026-12-01', 70.0),
        _log('2026-12-15', 69.0),
      ]);
      // Lost 1.0 kg in 14 days = -0.5 kg/week; remaining 4.0 kg -> 8 weeks.
      final p = trend.projectGoal(goalKg: 65.0)!;
      expect(p.isReached, isFalse);
      expect(p.isActualRate, isTrue);
      expect(p.remainingKg, closeTo(-4.0, 1e-6));
      expect(p.progress, closeTo(0.2, 1e-6));
      expect(p.estimatedWeeks, 8);
      expect(p.estimatedDate, DateTime(2027, 2, 9));
    });

    test('falls back to planned profile rate with a single log', () {
      final trend = WeightTrend.fromLogs([_log('2026-12-15', 70.0)]);
      final p = trend.projectGoal(goalKg: 65.0, plannedRateKgPerWeek: 0.5)!;
      expect(p.isActualRate, isFalse);
      expect(p.estimatedWeeks, 10);
      expect(p.estimatedDate, DateTime(2027, 2, 23));
    });

    test('returns null estimatedDate when trend moves away from goal', () {
      final trend = WeightTrend.fromLogs([
        _log('2026-12-01', 70.0),
        _log('2026-12-15', 71.0),
      ]);
      final p = trend.projectGoal(goalKg: 65.0)!;
      expect(p.isReached, isFalse);
      expect(p.estimatedDate, isNull);
      expect(p.estimatedWeeks, isNull);
    });

    test('marks goal reached when within 0.2 kg', () {
      final trend = WeightTrend.fromLogs([
        _log('2026-12-01', 70.0),
        _log('2026-12-15', 65.1),
      ]);
      final p = trend.projectGoal(goalKg: 65.0)!;
      expect(p.isReached, isTrue);
      expect(p.progress, 1.0);
      expect(p.estimatedDate, isNull);
    });
  });

  testWidgets('WeightPage lets user set, view projection, and clear weight goal', (
    tester,
  ) async {
    useTallWeightSurface(tester);
    final harness = WeightHarness();
    addTearDown(harness.dispose);

    final today = weightToday();
    await harness.seedWeight(date: weightDaysAgo(today, 14), kg: 70.0);
    await harness.seedWeight(date: today, kg: 69.0);

    await tester.pumpWidget(harness.buildWeight());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('weight-goal-set')), findsOneWidget);
    await tester.tap(find.byKey(const Key('weight-goal-set')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('weight-goal-input')), '65');
    await tester.tap(find.byKey(const Key('weight-goal-save')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('weight-goal-value')), findsOneWidget);
    expect(find.text('65,0 kg'), findsOneWidget);
    expect(find.text('Sisa turun 4,0 kg'), findsOneWidget);
    expect(find.textContaining('~8 minggu'), findsOneWidget);
    expect(find.text('Target 65,0 kg'), findsOneWidget);

    // Clear goal returns to prompt state.
    await tester.tap(find.byKey(const Key('weight-goal-edit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('weight-goal-clear')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('weight-goal-set')), findsOneWidget);
  });
}
