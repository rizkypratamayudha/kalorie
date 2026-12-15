import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/db_dates.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/features/diary/diary_activity.dart';

Entry _entry(
  DateTime day, {
  String id = 'e1',
  double kcal = 100,
  bool deleted = false,
}) {
  final now = DateTime.utc(2026, 1, 1);
  return Entry(
    id: id,
    userId: 'u1',
    foodType: FoodType.global,
    nameSnapshot: 'Makanan',
    kcal: kcal,
    protein: 0,
    carb: 0,
    fat: 0,
    qtyG: 100,
    meal: Meal.breakfast,
    loggedDate: dayKey(day),
    source: EntrySource.manual,
    createdAt: now,
    updatedAt: now,
    deletedAt: deleted ? now : null,
  );
}

DateTime _daysAgo(DateTime today, int days) =>
    DateTime(today.year, today.month, today.day - days);

void main() {
  final today = DateTime(2026, 12, 15);

  test('streak counts consecutive days ending today', () {
    final activity = computeDiaryActivity(
      entries: [
        _entry(today, id: 'today'),
        _entry(_daysAgo(today, 1), id: 'yesterday'),
        _entry(_daysAgo(today, 2), id: 'two'),
        // Gap at day 3; older day 4 does not extend the streak.
        _entry(_daysAgo(today, 4), id: 'four'),
      ],
      today: today,
      targetKcal: 2000,
    );
    expect(activity.streak, 3);
  });

  test('streak continues from yesterday while today has no entries', () {
    final activity = computeDiaryActivity(
      entries: [
        _entry(_daysAgo(today, 1), id: 'yesterday'),
        _entry(_daysAgo(today, 2), id: 'two'),
      ],
      today: today,
      targetKcal: 2000,
    );
    expect(activity.streak, 2);
  });

  test('streak is 0 when neither today nor yesterday is logged', () {
    final activity = computeDiaryActivity(
      entries: [
        _entry(_daysAgo(today, 2), id: 'two'),
        _entry(_daysAgo(today, 3), id: 'three'),
      ],
      today: today,
      targetKcal: 2000,
    );
    expect(activity.streak, 0);
  });

  test('streak is 0 with no entries and ignores soft-deleted entries', () {
    final empty = computeDiaryActivity(
      entries: const [],
      today: today,
      targetKcal: 2000,
    );
    expect(empty.streak, 0);

    final withDeleted = computeDiaryActivity(
      entries: [
        _entry(today, id: 'deleted-today', deleted: true),
        _entry(_daysAgo(today, 1), id: 'live-yesterday'),
      ],
      today: today,
      targetKcal: 2000,
    );
    expect(withDeleted.streak, 1);
  });

  test('streak caps at the documented 60-day lookback window', () {
    final entries = [
      for (var i = 0; i < 65; i++) _entry(_daysAgo(today, i), id: 'e$i'),
    ];
    final activity = computeDiaryActivity(
      entries: entries,
      today: today,
      targetKcal: 2000,
    );
    expect(activity.streak, diaryActivityLookbackDays);
    expect(diaryActivityLookbackDays, 60);
  });

  test('weekly summary aggregates last 7 calendar days over logged days', () {
    final activity = computeDiaryActivity(
      entries: [
        _entry(today, id: 't1', kcal: 100),
        _entry(today, id: 't2', kcal: 200),
        _entry(_daysAgo(today, 1), id: 'y', kcal: 500),
        _entry(_daysAgo(today, 2), id: 'two', kcal: 100),
        _entry(_daysAgo(today, 6), id: 'edge-in', kcal: 100),
        _entry(_daysAgo(today, 7), id: 'edge-out', kcal: 900),
        _entry(_daysAgo(today, 2), id: 'deleted', kcal: 999, deleted: true),
      ],
      today: today,
      targetKcal: 400,
    );

    // Days: today 300, yesterday 500, day-2 100, day-6 100.
    expect(activity.weekly.daysLogged, 4);
    expect(activity.weekly.averageKcal, closeTo(250, 1e-9));
    expect(activity.weekly.averageTargetKcal, 400);
    expect(activity.weekly.totalEntries, 5);
    // On target (<= 400): today 300, day-2 100, day-6 100 = 3 days.
    expect(activity.weekly.onTargetDays, 3);
    expect(activity.weekly.isEmpty, isFalse);
  });

  test('weekly summary is empty with no entries in the window', () {
    final activity = computeDiaryActivity(
      entries: [_entry(_daysAgo(today, 8), kcal: 500)],
      today: today,
      targetKcal: 2000,
    );
    expect(activity.weekly.isEmpty, isTrue);
    expect(activity.weekly.daysLogged, 0);
    expect(activity.weekly.averageKcal, 0);
    expect(activity.weekly.averageTargetKcal, 2000);
    expect(activity.weekly.totalEntries, 0);
    expect(activity.streak, 0);
  });
}
