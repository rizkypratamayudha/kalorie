import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/features/insights/history_aggregation.dart';
import 'package:kalori/features/insights/insights_format.dart';

const String _userId = 'user-1';

Entry _entry({
  required String id,
  required String loggedDate,
  double kcal = 0,
  double protein = 0,
  double carb = 0,
  double fat = 0,
  DateTime? deletedAt,
}) {
  return Entry(
    id: id,
    userId: _userId,
    foodType: FoodType.global,
    foodId: 'food-1',
    nameSnapshot: 'Nasi putih',
    kcal: kcal,
    protein: protein,
    carb: carb,
    fat: fat,
    qtyG: 100,
    portionLabel: '100 g',
    meal: Meal.breakfast,
    loggedDate: loggedDate,
    source: EntrySource.manual,
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
    deletedAt: deletedAt,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  test('7-day summary has one slot per day, oldest first, ending today', () {
    final summary = aggregateHistory(
      entries: [
        _entry(id: 'today', loggedDate: '2026-01-10', kcal: 500),
        _entry(id: 'jan8', loggedDate: '2026-01-08', kcal: 300),
        _entry(id: 'too-old', loggedDate: '2026-01-03', kcal: 900),
        _entry(
          id: 'deleted',
          loggedDate: '2026-01-10',
          kcal: 100,
          deletedAt: DateTime.utc(2026, 1, 10, 12),
        ),
      ],
      today: DateTime(2026, 1, 10, 15, 30),
      range: InsightsRange.week,
      targetKcal: 2000,
    );

    expect(summary.days, hasLength(7));
    expect(summary.days.first.date, DateTime(2026, 1, 4));
    expect(summary.days.last.date, DateTime(2026, 1, 10));
    expect(summary.loggedDayCount, 2);
    expect(summary.days[6].totals.kcal, closeTo(500, 1e-9));
    expect(summary.days[4].totals.kcal, closeTo(300, 1e-9));
    expect(summary.days[4].totals.entryCount, 1);
    for (final index in [0, 1, 2, 3, 5]) {
      expect(summary.days[index].hasData, isFalse);
      expect(summary.days[index].totals.entryCount, 0);
    }
    expect(summary.hasData, isTrue);
    expect(summary.isEmpty, isFalse);
  });

  test('days without data are ignored when averaging', () {
    final summary = aggregateHistory(
      entries: [
        _entry(
          id: 'a',
          loggedDate: '2026-03-10',
          kcal: 2000,
          protein: 100,
          carb: 250,
          fat: 60,
        ),
        _entry(
          id: 'b',
          loggedDate: '2026-03-07',
          kcal: 1000,
          protein: 50,
          carb: 100,
          fat: 20,
        ),
      ],
      today: DateTime(2026, 3, 10),
      range: InsightsRange.week,
      targetKcal: 2100,
      targetProtein: 105,
      targetCarb: 230,
      targetFat: 70,
    );

    expect(summary.loggedDayCount, 2);
    expect(summary.averageKcal, closeTo(1500, 1e-9));
    expect(summary.averageProtein, closeTo(75, 1e-9));
    expect(summary.averageCarb, closeTo(175, 1e-9));
    expect(summary.averageFat, closeTo(40, 1e-9));
    expect(summary.totalKcal, closeTo(3000, 1e-9));
    expect(summary.targetKcal, 2100);
    expect(summary.targetProtein, 105);
    expect(summary.targetCarb, 230);
    expect(summary.targetFat, 70);
  });

  test('multiple entries on one day are summed and counted', () {
    final summary = aggregateHistory(
      entries: [
        _entry(
          id: 'a',
          loggedDate: '2026-03-10',
          kcal: 400,
          protein: 10,
          carb: 50,
          fat: 5,
        ),
        _entry(
          id: 'b',
          loggedDate: '2026-03-10',
          kcal: 350,
          protein: 20,
          carb: 30,
          fat: 7,
        ),
      ],
      today: DateTime(2026, 3, 10),
      range: InsightsRange.week,
    );

    final today = summary.days.last;
    expect(today.hasData, isTrue);
    expect(today.totals.kcal, closeTo(750, 1e-9));
    expect(today.totals.protein, closeTo(30, 1e-9));
    expect(today.totals.carb, closeTo(80, 1e-9));
    expect(today.totals.fat, closeTo(12, 1e-9));
    expect(today.totals.entryCount, 2);
    expect(summary.averageKcal, closeTo(750, 1e-9));
  });

  test('30-day range spans month and year boundaries', () {
    final summary = aggregateHistory(
      entries: [
        _entry(id: 'in', loggedDate: '2025-12-07', kcal: 1800),
        _entry(id: 'out', loggedDate: '2025-12-06', kcal: 1900),
        _entry(id: 'today', loggedDate: '2026-01-05', kcal: 2000),
      ],
      today: DateTime(2026, 1, 5),
      range: InsightsRange.month,
    );

    expect(summary.days, hasLength(30));
    expect(summary.days.first.date, DateTime(2025, 12, 7));
    expect(summary.days.last.date, DateTime(2026, 1, 5));
    expect(summary.loggedDayCount, 2);
    expect(summary.days.first.totals.kcal, closeTo(1800, 1e-9));
    expect(summary.days.last.totals.kcal, closeTo(2000, 1e-9));
    expect(summary.averageKcal, closeTo(1900, 1e-9));
    expect(summary.maxDayKcal, closeTo(2000, 1e-9));
  });

  test('empty entries produce a zeroed summary without data', () {
    final summary = aggregateHistory(
      entries: const <Entry>[],
      today: DateTime(2026, 5, 20),
      range: InsightsRange.week,
      targetKcal: 2000,
    );

    expect(summary.isEmpty, isTrue);
    expect(summary.hasData, isFalse);
    expect(summary.loggedDayCount, 0);
    expect(summary.averageKcal, 0);
    expect(summary.averageProtein, 0);
    expect(summary.maxDayKcal, 0);
    expect(summary.days.every((day) => !day.hasData), isTrue);
    expect(summary.chartScale.maxY, greaterThanOrEqualTo(2000));
    expect(summary.chartScale.interval, summary.chartScale.maxY / 2);
  });

  test('chart scale always covers the target line and the largest day', () {
    final targetOnly = aggregateHistory(
      entries: [_entry(id: 'a', loggedDate: '2026-03-10', kcal: 1800)],
      today: DateTime(2026, 3, 10),
      range: InsightsRange.week,
      targetKcal: 2100,
    );
    expect(targetOnly.highestKcal, closeTo(2100, 1e-9));
    expect(targetOnly.chartScale.maxY, closeTo(2400, 1e-9));
    expect(targetOnly.chartScale.interval, closeTo(1200, 1e-9));

    final dayAboveTarget = aggregateHistory(
      entries: [_entry(id: 'a', loggedDate: '2026-03-10', kcal: 2500)],
      today: DateTime(2026, 3, 10),
      range: InsightsRange.week,
      targetKcal: 2000,
    );
    expect(dayAboveTarget.highestKcal, closeTo(2500, 1e-9));
    expect(dayAboveTarget.chartScale.maxY, closeTo(3000, 1e-9));
    expect(dayAboveTarget.chartScale.interval, closeTo(1500, 1e-9));

    final small = historyChartScale(300);
    expect(small.maxY, closeTo(400, 1e-9));
    expect(small.interval, closeTo(200, 1e-9));

    final zero = historyChartScale(0);
    expect(zero.maxY, 1000);
    expect(zero.interval, 500);
  });

  test('id-ID history date formatting', () {
    expect(formatHistoryDay(DateTime(2026, 12, 14)), '14 Des 2026');
    expect(formatAxisDay(DateTime(2026, 12, 14)), '14 Des');
    expect(
      formatHistoryRange(DateTime(2026, 12, 9), DateTime(2026, 12, 15)),
      '9 Des – 15 Des',
    );
    // 15 December 2026 is a Tuesday.
    expect(formatWeekdayShort(DateTime(2026, 12, 15)), 'Sel');
  });
}
