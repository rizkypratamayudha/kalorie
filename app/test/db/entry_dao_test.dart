import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/dao/entry_dao.dart';
import 'package:kalori/core/db/db_dates.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:uuid/uuid.dart';

import 'test_database.dart';

const String _userId = 'user-1';
const String _otherUser = 'user-2';

void main() {
  late AppDatabase db;

  setUp(() {
    db = openTestDatabase();
  });

  tearDown(() async {
    await db.close();
  });

  Future<Entry> addRice({
    required DateTime date,
    double qtyG = 150,
    Meal meal = Meal.lunch,
    String userId = _userId,
  }) {
    return db.entryDao.addEntry(
      userId: userId,
      name: 'Nasi Putih',
      kcal100g: 130,
      protein100g: 2.5,
      carb100g: 28,
      fat100g: 0.3,
      qtyG: qtyG,
      meal: meal,
      loggedDate: date,
    );
  }

  test('addEntry stores the nutrition snapshot of the portion', () async {
    final entry = await addRice(date: DateTime(2026, 1, 5, 12, 30));

    expect(entry.nameSnapshot, 'Nasi Putih');
    expect(entry.kcal, closeTo(195, 1e-9));
    expect(entry.protein, closeTo(3.75, 1e-9));
    expect(entry.carb, closeTo(42, 1e-9));
    expect(entry.fat, closeTo(0.45, 1e-9));
    expect(entry.qtyG, 150);
    expect(entry.meal, Meal.lunch);
    expect(entry.foodType, FoodType.global);
    expect(entry.source, EntrySource.manual);
    expect(entry.deletedAt, isNull);
    expect(entry.clientCreatedAt, isNotNull);
  });

  test('the generated id is a UUIDv7', () async {
    final entry = await addRice(date: DateTime(2026, 1, 5));

    expect(Uuid.isValidUUID(fromString: entry.id), isTrue);
    expect(entry.id[14], '7', reason: 'version nibble of a UUIDv7');
  });

  test('logged_date is stored as a yyyy-MM-dd string', () async {
    await addRice(date: DateTime(2026, 1, 5, 23, 59));

    final row = await db
        .customSelect('select logged_date from entries')
        .getSingle();
    expect(row.read<String>('logged_date'), '2026-01-05');
  });

  test('insertEntry keeps a caller supplied id and snapshot', () async {
    final entry = await db.entryDao.insertEntry(
      EntriesCompanion.insert(
        id: 'from-sync',
        userId: _userId,
        foodType: FoodType.user,
        foodId: const Value('food-1'),
        nameSnapshot: 'Sambal',
        kcal: 45,
        qtyG: 20,
        meal: Meal.snack,
        loggedDate: dayKey(DateTime(2026, 1, 6)),
        source: EntrySource.manual,
      ),
    );

    expect(entry.id, 'from-sync');
    expect(entry.foodId, 'food-1');
    expect(entry.foodType, FoodType.user);
  });

  test('entriesForDate returns one day and one user only', () async {
    await addRice(date: DateTime(2026, 1, 5, 8));
    await addRice(date: DateTime(2026, 1, 5, 19), meal: Meal.dinner);
    await addRice(date: DateTime(2026, 1, 6));
    await addRice(date: DateTime(2026, 1, 5), userId: _otherUser);

    final entries = await db.entryDao.entriesForDate(
      _userId,
      DateTime(2026, 1, 5),
    );
    expect(entries, hasLength(2));
    expect(entries.every((entry) => entry.loggedDate == '2026-01-05'), isTrue);
  });

  test('entriesInRange is inclusive on both ends', () async {
    for (final day in [4, 5, 6, 7]) {
      await addRice(date: DateTime(2026, 1, day));
    }

    final entries = await db.entryDao.entriesInRange(
      userId: _userId,
      from: DateTime(2026, 1, 5),
      to: DateTime(2026, 1, 6),
    );

    expect(entries.map((entry) => entry.loggedDate), [
      '2026-01-05',
      '2026-01-06',
    ]);
  });

  test('dailyTotals sums the live entries of a day', () async {
    expect(
      await db.entryDao.dailyTotals(_userId, DateTime(2026, 1, 5)),
      DailyTotals.empty,
    );

    await addRice(date: DateTime(2026, 1, 5), qtyG: 100);
    await addRice(date: DateTime(2026, 1, 5), qtyG: 50);
    await addRice(date: DateTime(2026, 1, 6), qtyG: 1000);

    final totals = await db.entryDao.dailyTotals(_userId, DateTime(2026, 1, 5));
    expect(totals.kcal, closeTo(195, 1e-9));
    expect(totals.protein, closeTo(3.75, 1e-9));
    expect(totals.carb, closeTo(42, 1e-9));
    expect(totals.fat, closeTo(0.45, 1e-9));
    expect(totals.entryCount, 2);
  });

  test(
    'latestEntryForFood returns the newest live entry for that food',
    () async {
      final first = await db.entryDao.addEntry(
        userId: _userId,
        name: 'Nasi',
        kcal100g: 100,
        qtyG: 100,
        meal: Meal.lunch,
        loggedDate: DateTime(2026, 1, 5),
        foodType: FoodType.global,
        foodId: 'food-1',
      );
      final second = await db.entryDao.addEntry(
        userId: _userId,
        name: 'Nasi',
        kcal100g: 100,
        qtyG: 150,
        meal: Meal.lunch,
        loggedDate: DateTime(2026, 1, 6),
        foodType: FoodType.global,
        foodId: 'food-1',
      );
      await db.entryDao.addEntry(
        userId: _otherUser,
        name: 'Nasi',
        kcal100g: 100,
        qtyG: 200,
        meal: Meal.lunch,
        loggedDate: DateTime(2026, 1, 7),
        foodType: FoodType.global,
        foodId: 'food-1',
      );

      expect(
        (await db.entryDao.latestEntryForFood(
          userId: _userId,
          foodType: FoodType.global,
          foodId: 'food-1',
        ))!.id,
        second.id,
      );

      await db.entryDao.softDeleteEntry(second.id);
      expect(
        (await db.entryDao.latestEntryForFood(
          userId: _userId,
          foodType: FoodType.global,
          foodId: 'food-1',
        ))!.id,
        first.id,
      );
      expect(
        await db.entryDao.latestEntryForFood(
          userId: _userId,
          foodType: FoodType.user,
          foodId: 'food-1',
        ),
        isNull,
      );
    },
  );

  test('softDeleteEntry hides the entry from every query', () async {
    final entry = await addRice(date: DateTime(2026, 1, 5));

    expect(await db.entryDao.softDeleteEntry(entry.id), isTrue);
    expect(await db.entryDao.softDeleteEntry(entry.id), isFalse);

    expect(
      await db.entryDao.entriesForDate(_userId, DateTime(2026, 1, 5)),
      isEmpty,
    );
    expect(
      await db.entryDao.dailyTotals(_userId, DateTime(2026, 1, 5)),
      DailyTotals.empty,
    );
    expect(
      await db.entryDao.entriesInRange(
        userId: _userId,
        from: DateTime(2026, 1, 1),
        to: DateTime(2026, 1, 31),
      ),
      isEmpty,
    );

    // The row is kept for sync (soft delete), with deleted_at set.
    final row = await db
        .customSelect(
          'select deleted_at from entries where id = ?',
          variables: [Variable.withString(entry.id)],
        )
        .getSingle();
    expect(row.read<DateTime?>('deleted_at'), isNotNull);
  });

  test('dailyTotals keeps deleted rows out of the sum', () async {
    final first = await addRice(date: DateTime(2026, 1, 5), qtyG: 100);
    await addRice(date: DateTime(2026, 1, 5), qtyG: 100);

    await db.entryDao.softDeleteEntry(first.id);

    final totals = await db.entryDao.dailyTotals(_userId, DateTime(2026, 1, 5));
    expect(totals.entryCount, 1);
    expect(totals.kcal, closeTo(130, 1e-9));
  });
}
