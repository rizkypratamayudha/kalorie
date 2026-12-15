import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';

import 'test_database.dart';

const String _userId = 'user-1';

void main() {
  late AppDatabase db;

  setUp(() {
    db = openTestDatabase();
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> seed() async {
    for (final day in [
      DateTime(2025, 12, 30),
      DateTime(2026, 1, 1),
      DateTime(2026, 1, 10),
    ]) {
      await db.weightDao.upsertWeight(
        userId: _userId,
        loggedDate: day,
        weightKg: 70,
      );
    }
  }

  test('upsertWeight creates one row per day', () async {
    final first = await db.weightDao.upsertWeight(
      userId: _userId,
      loggedDate: DateTime(2026, 1, 1, 7, 30),
      weightKg: 71.2,
    );

    expect(first.weightKg, closeTo(71.2, 1e-9));
    expect(first.loggedDate, '2026-01-01');

    final second = await db.weightDao.upsertWeight(
      userId: _userId,
      loggedDate: DateTime(2026, 1, 1, 20),
      weightKg: 70.8,
    );

    expect(second.id, first.id, reason: 'same row, updated in place');
    expect(second.weightKg, closeTo(70.8, 1e-9));
    expect(await db.select(db.weightLogs).get(), hasLength(1));
  });

  test('weightForDate ignores time and soft deleted rows', () async {
    await db.weightDao.upsertWeight(
      userId: _userId,
      loggedDate: DateTime(2026, 1, 1, 7),
      weightKg: 70,
    );

    expect(
      (await db.weightDao.weightForDate(
        _userId,
        DateTime(2026, 1, 1, 21),
      ))!.weightKg,
      closeTo(70, 1e-9),
    );
    expect(
      await db.weightDao.weightForDate(_userId, DateTime(2026, 1, 2)),
      isNull,
    );

    await db.weightDao.softDeleteWeight(
      userId: _userId,
      loggedDate: DateTime(2026, 1, 1),
    );

    expect(
      await db.weightDao.weightForDate(_userId, DateTime(2026, 1, 1)),
      isNull,
    );
  });

  test('weightRange returns the logs between two days, oldest first', () async {
    await seed();

    final range = await db.weightDao.weightRange(
      userId: _userId,
      from: DateTime(2025, 12, 31),
      to: DateTime(2026, 1, 10),
    );

    expect(range.map((log) => log.loggedDate), ['2026-01-01', '2026-01-10']);

    final inclusive = await db.weightDao.weightRange(
      userId: _userId,
      from: DateTime(2025, 12, 30),
      to: DateTime(2026, 1, 1),
    );
    expect(inclusive.map((log) => log.loggedDate), [
      '2025-12-30',
      '2026-01-01',
    ]);
  });

  test('weightRange stays per user', () async {
    await db.weightDao.upsertWeight(
      userId: _userId,
      loggedDate: DateTime(2026, 1, 1),
      weightKg: 70,
    );
    await db.weightDao.upsertWeight(
      userId: 'user-2',
      loggedDate: DateTime(2026, 1, 1),
      weightKg: 90,
    );

    final range = await db.weightDao.weightRange(
      userId: _userId,
      from: DateTime(2026, 1, 1),
      to: DateTime(2026, 1, 31),
    );

    expect(range, hasLength(1));
    expect(range.single.weightKg, closeTo(70, 1e-9));
  });

  test(
    'latestWeight returns the newest live log by day and ignores deleted',
    () async {
      await seed();
      expect(
        (await db.weightDao.latestWeight(_userId))!.loggedDate,
        '2026-01-10',
      );

      await db.weightDao.softDeleteWeight(
        userId: _userId,
        loggedDate: DateTime(2026, 1, 10),
      );
      expect(
        (await db.weightDao.latestWeight(_userId))!.loggedDate,
        '2026-01-01',
      );
      expect(await db.weightDao.latestWeight('user-2'), isNull);
    },
  );

  test('softDeleteWeight reports whether a row changed', () async {
    await db.weightDao.upsertWeight(
      userId: _userId,
      loggedDate: DateTime(2026, 1, 1),
      weightKg: 70,
    );

    expect(
      await db.weightDao.softDeleteWeight(
        userId: _userId,
        loggedDate: DateTime(2026, 1, 1),
      ),
      isTrue,
    );
    expect(
      await db.weightDao.softDeleteWeight(
        userId: _userId,
        loggedDate: DateTime(2026, 1, 1),
      ),
      isFalse,
    );
  });

  test('a soft deleted day can be logged again', () async {
    final first = await db.weightDao.upsertWeight(
      userId: _userId,
      loggedDate: DateTime(2026, 1, 1),
      weightKg: 70,
    );
    await db.weightDao.softDeleteWeight(
      userId: _userId,
      loggedDate: DateTime(2026, 1, 1),
    );

    final again = await db.weightDao.upsertWeight(
      userId: _userId,
      loggedDate: DateTime(2026, 1, 1),
      weightKg: 69.5,
    );

    expect(again.id, first.id);
    expect(again.deletedAt, isNull);
    expect(again.weightKg, closeTo(69.5, 1e-9));
    expect(await db.select(db.weightLogs).get(), hasLength(1));
  });

  test('weight must stay inside 20..400 kg', () async {
    await expectLater(
      db.weightDao.upsertWeight(
        userId: _userId,
        loggedDate: DateTime(2026, 1, 1),
        weightKg: 500,
      ),
      throwsA(
        predicate<Object>(
          (error) => error.toString().toLowerCase().contains('check'),
          'a CHECK constraint violation',
        ),
      ),
    );
  });
}
