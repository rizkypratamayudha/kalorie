import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/enums.dart';

import 'test_database.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;

  setUp(() {
    db = openTestDatabase();
  });

  tearDown(() async {
    await db.close();
  });

  test('creates the remote tables plus the local sync tables', () async {
    final rows = await db
        .customSelect(
          "select name from sqlite_master where type = 'table' "
          "and name not like 'sqlite_%' order by name",
        )
        .get();
    final names = rows.map((row) => row.read<String>('name')).toSet();

    expect(names, {
      'activities',
      'catalog_state',
      'entitlements',
      'entries',
      'favorites',
      'foods_global',
      'foods_user',
      'meta',
      'outbox',
      'profiles',
      'sync_cursors',
      'usage_daily',
      'weight_logs',
    });
  });

  test('uses the same column names as Postgres', () async {
    expect(await columnNames(db, 'foods_global'), [
      'id',
      'name',
      'brand',
      'barcode',
      'kcal_100g',
      'protein_100g',
      'carb_100g',
      'fat_100g',
      'fiber_100g',
      'servings',
      'category',
      'source',
      'verified',
      'created_at',
      'updated_at',
      'deleted_at',
      'image_url',
    ]);

    expect(await columnNames(db, 'entries'), [
      'id',
      'user_id',
      'food_type',
      'food_id',
      'name_snapshot',
      'kcal',
      'protein',
      'carb',
      'fat',
      'qty_g',
      'portion_label',
      'meal',
      'logged_date',
      'source',
      'ai_confidence',
      'client_created_at',
      'created_at',
      'updated_at',
      'deleted_at',
    ]);

    expect(await columnNames(db, 'activities'), [
      'id',
      'user_id',
      'activity_name',
      'met',
      'duration_min',
      'weight_kg',
      'kcal_burned',
      'logged_date',
      'created_at',
      'updated_at',
      'deleted_at',
    ]);

    expect(await columnNames(db, 'outbox'), [
      'id',
      'table_name',
      'row_id',
      'op',
      'payload',
      'created_at',
      'attempts',
      'last_error',
    ]);

    expect(await columnNames(db, 'sync_cursors'), ['table_name', 'cursor_ts']);
    expect(await columnNames(db, 'meta'), ['key', 'value']);
  });

  test('favorites and usage_daily have composite primary keys', () async {
    expect(await _primaryKey(db, 'favorites'), [
      'user_id',
      'food_type',
      'food_id',
    ]);
    expect(await _primaryKey(db, 'usage_daily'), ['user_id', 'feature', 'day']);
  });

  test('weight_logs allows one row per user and day', () async {
    Future<void> insert(String id) {
      return db
          .into(db.weightLogs)
          .insert(
            WeightLogsCompanion.insert(
              id: id,
              userId: 'user-1',
              weightKg: 70,
              loggedDate: '2026-01-01',
            ),
          );
    }

    await insert('first');
    await expectLater(
      insert('second'),
      throwsA(
        predicate<Object>(
          (error) => error.toString().toLowerCase().contains('unique'),
          'a UNIQUE constraint violation',
        ),
      ),
    );

    // Another day (or another user) is fine.
    await db
        .into(db.weightLogs)
        .insert(
          WeightLogsCompanion.insert(
            id: 'third',
            userId: 'user-1',
            weightKg: 70,
            loggedDate: '2026-01-02',
          ),
        );
    await db
        .into(db.weightLogs)
        .insert(
          WeightLogsCompanion.insert(
            id: 'fourth',
            userId: 'user-2',
            weightKg: 70,
            loggedDate: '2026-01-01',
          ),
        );
  });

  test(
    'is schema v3 and upgrades v1 with image_url and the activities table',
    () async {
      expect(db.schemaVersion, 3);

    final upgraded = AppDatabase.forTesting(
      NativeDatabase.memory(
        setup: (raw) {
          raw.execute(
            'CREATE TABLE foods_global ('
            'id TEXT NOT NULL PRIMARY KEY, '
            'name TEXT NOT NULL, '
            'brand TEXT, '
            'barcode TEXT, '
            'kcal_100g REAL NOT NULL, '
            'protein_100g REAL NOT NULL DEFAULT 0, '
            'carb_100g REAL NOT NULL DEFAULT 0, '
            'fat_100g REAL NOT NULL DEFAULT 0, '
            'fiber_100g REAL, '
            "servings TEXT NOT NULL DEFAULT '[]', "
            'category TEXT, '
            'source TEXT NOT NULL, '
            'verified INTEGER NOT NULL DEFAULT 0, '
            'created_at INTEGER NOT NULL, '
            'updated_at INTEGER NOT NULL, '
            'deleted_at INTEGER)',
          );
          raw.execute('PRAGMA user_version = 1');
        },
      ),
    );
    addTearDown(upgraded.close);

    // Any query opens the database and runs the v1 -> v3 migration.
    final columns = await columnNames(upgraded, 'foods_global');
    expect(columns, contains('image_url'));
    expect(columns.last, 'image_url');
    expect(await columnNames(upgraded, 'activities'), contains('kcal_burned'));

    await upgraded
        .into(upgraded.foodsGlobal)
        .insert(
          FoodsGlobalCompanion.insert(
            id: 'legacy',
            name: 'Legacy food',
            kcal_100g: 100,
            source: FoodSource.tkpi,
            imageUrl: const Value(
              'https://images.openfoodfacts.org/legacy.jpg',
            ),
          ),
        );
    final row = await upgraded.foodDao.globalFoodById('legacy');
    expect(row!.imageUrl, 'https://images.openfoodfacts.org/legacy.jpg');
  });

  test('indexes the queried columns', () async {
    final rows = await db
        .customSelect(
          "select name from sqlite_master where type = 'index' "
          "and name not like 'sqlite_%'",
        )
        .get();
    final names = rows.map((row) => row.read<String>('name')).toSet();

    expect(
      names,
      containsAll([
        'entries_user_date_idx',
        'weight_user_date_idx',
        'activities_user_date_idx',
        'foods_user_user_name_idx',
        'foods_global_name_idx',
        'outbox_created_at_idx',
      ]),
    );
  });
}

/// Column names that make up the primary key of [table], in key order.
Future<List<String>> _primaryKey(AppDatabase db, String table) async {
  final rows = await db.customSelect('pragma table_info($table)').get();
  final keyed =
      rows
          .where((row) => row.read<int>('pk') > 0)
          .map((row) => (row.read<int>('pk'), row.read<String>('name')))
          .toList()
        ..sort((a, b) => a.$1.compareTo(b.$1));

  return keyed.map((entry) => entry.$2).toList();
}
