import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/features/account/export/export_data.dart';
import 'package:kalori/features/account/export/export_file.dart';
import 'package:kalori/features/account/export/export_service.dart';
import 'package:kalori/features/account/export/export_sink.dart';

import 'account_test_support.dart';

const String _userId = 'user-1';
const String _otherUserId = 'user-2';

AppDatabase _openDb() => AppDatabase.forTesting(NativeDatabase.memory());

DateTime _fixedNow() => DateTime(2026, 12, 15, 10);

Future<void> _seed(AppDatabase db) async {
  await db.profileDao.upsertProfile(
    ProfilesCompanion.insert(
      id: _userId,
      sex: Sex.female,
      birthDate: '1998-01-01',
      heightCm: 160,
      activityLevel: ActivityLevel.light,
      goalType: GoalType.maintain,
      targetKcal: 2000,
      proteinG: 100,
      carbG: 250,
      fatG: 60,
    ),
  );

  // Entries: 2 live for the user, 1 soft deleted, 1 belonging to someone else.
  await db.entryDao.addEntry(
    userId: _userId,
    name: 'Nasi putih',
    kcal100g: 130,
    protein100g: 2.7,
    carb100g: 28.2,
    fat100g: 0.3,
    qtyG: 100,
    meal: Meal.breakfast,
    loggedDate: DateTime(2026, 12, 1),
  );
  await db.entryDao.addEntry(
    userId: _userId,
    name: 'Soto "Padang", jumbo',
    kcal100g: 60,
    qtyG: 250,
    meal: Meal.lunch,
    loggedDate: DateTime(2026, 12, 14),
  );
  final deletedEntry = await db.entryDao.addEntry(
    userId: _userId,
    name: 'Dihapus',
    kcal100g: 100,
    qtyG: 100,
    meal: Meal.snack,
    loggedDate: DateTime(2026, 12, 10),
  );
  await db.entryDao.softDeleteEntry(deletedEntry.id);
  await db.entryDao.addEntry(
    userId: _otherUserId,
    name: 'Punya orang lain',
    kcal100g: 100,
    qtyG: 100,
    meal: Meal.dinner,
    loggedDate: DateTime(2026, 12, 14),
  );

  // Weights: 2 live for the user, 1 soft deleted, 1 belonging to someone else.
  await db.weightDao.upsertWeight(
    userId: _userId,
    loggedDate: DateTime(2026, 12, 1),
    weightKg: 70.5,
  );
  await db.weightDao.upsertWeight(
    userId: _userId,
    loggedDate: DateTime(2026, 12, 14),
    weightKg: 69.8,
  );
  await db.weightDao.upsertWeight(
    userId: _userId,
    loggedDate: DateTime(2026, 12, 10),
    weightKg: 70,
  );
  await db.weightDao.softDeleteWeight(
    userId: _userId,
    loggedDate: DateTime(2026, 12, 10),
  );
  await db.weightDao.upsertWeight(
    userId: _otherUserId,
    loggedDate: DateTime(2026, 12, 14),
    weightKg: 90,
  );

  // Activities: 1 live for the user.
  await db.activityDao.addActivity(
    userId: _userId,
    activityName: 'Lari',
    met: 8,
    durationMin: 30,
    weightKg: 70,
    loggedDate: DateTime(2026, 12, 14),
  );

  // Custom foods: 1 live for the user, 1 soft deleted, 1 of another user.
  await db.foodDao.upsertUserFood(
    FoodsUserCompanion.insert(
      id: 'food-user-1',
      userId: _userId,
      name: 'Nasi uduk rumahan',
      kcal_100g: 180,
      protein_100g: const Value(4),
      carb_100g: const Value(30),
      fat_100g: const Value(5),
      servings: const Value('[{"label":"centong","grams":100}]'),
    ),
  );
  await db.foodDao.upsertUserFood(
    FoodsUserCompanion.insert(
      id: 'food-user-2',
      userId: _userId,
      name: 'Dihapus',
      kcal_100g: 50,
    ),
  );
  await db.foodDao.softDeleteUserFood('food-user-2');
  await db.foodDao.upsertUserFood(
    FoodsUserCompanion.insert(
      id: 'food-user-3',
      userId: _otherUserId,
      name: 'Punya orang lain',
      kcal_100g: 60,
    ),
  );
}

void main() {
  test('JSON export reads only live rows of the user and hands one file off', (
    ) async {
    final db = _openDb();
    addTearDown(db.close);
    await _seed(db);

    final files = <ExportFile>[];
    final exporter = LocalDataExporter(
      db: db,
      sink: (file) async {
        files.add(file);
        return true;
      },
      now: _fixedNow,
    );

    final result = await exporter.export(
      userId: _userId,
      format: ExportFormat.json,
    );

    expect(result.ok, isTrue);
    expect(result.message, isNull);
    expect(result.fileNames, ['kaloriku-export-2026-12-15.json']);
    expect(files, hasLength(1));
    expect(files.single.name, 'kaloriku-export-2026-12-15.json');
    expect(files.single.mimeType, 'application/json');

    final decoded =
        jsonDecode(files.single.content) as Map<String, dynamic>;
    expect(
      decoded['exported_at'],
      _fixedNow().toUtc().toIso8601String(),
    );
    expect(decoded.keys.toList(), <String>[
      'exported_at',
      'profile',
      'entries',
      'weight_logs',
      'foods_user',
      'activities',
    ]);

    final profile = decoded['profile'] as Map<String, dynamic>;
    expect(profile['id'], _userId);
    expect(profile['target_kcal'], 2000);

    final entries = decoded['entries'] as List<dynamic>;
    expect(
      entries
          .map((row) => (row as Map<String, dynamic>)['name_snapshot'])
          .toList(),
      ['Nasi putih', 'Soto "Padang", jumbo'],
    );
    expect(
      entries
          .map((row) => (row as Map<String, dynamic>)['logged_date'])
          .toList(),
      ['2026-12-01', '2026-12-14'],
    );

    final weights = decoded['weight_logs'] as List<dynamic>;
    expect(
      weights
          .map((row) => (row as Map<String, dynamic>)['logged_date'])
          .toList(),
      ['2026-12-01', '2026-12-14'],
    );
    expect(
      weights
          .map((row) => (row as Map<String, dynamic>)['weight_kg'])
          .toList(),
      [70.5, 69.8],
    );

    final foods = decoded['foods_user'] as List<dynamic>;
    expect(
      foods.map((row) => (row as Map<String, dynamic>)['id']).toList(),
      ['food-user-1'],
    );
    expect(
      (foods.single as Map<String, dynamic>)['servings'],
      [
        {'label': 'centong', 'grams': 100},
      ],
    );

    final activities = decoded['activities'] as List<dynamic>;
    expect(activities, hasLength(1));
    final activity = activities.single as Map<String, dynamic>;
    expect(activity['activity_name'], 'Lari');
    expect(activity['kcal_burned'], 280);
    expect(activity['logged_date'], '2026-12-14');
  });

  test('CSV bundle hands entries CSV, weights CSV and profile JSON to the sink', (
    ) async {
    final db = _openDb();
    addTearDown(db.close);
    await _seed(db);

    final files = <ExportFile>[];
    final exporter = LocalDataExporter(
      db: db,
      sink: (file) async {
        files.add(file);
        return true;
      },
      now: _fixedNow,
    );

    final result = await exporter.export(
      userId: _userId,
      format: ExportFormat.csv,
    );

    expect(result.ok, isTrue);
    expect(result.fileNames, <String>[
      'kaloriku-entries-2026-12-15.csv',
      'kaloriku-weights-2026-12-15.csv',
      'kaloriku-activities-2026-12-15.csv',
      'kaloriku-profile-2026-12-15.json',
    ]);
    expect(files, hasLength(4));
    expect(files.map((file) => file.name).toList(), result.fileNames);
    expect(files[0].mimeType, 'text/csv');
    expect(files[1].mimeType, 'text/csv');
    expect(files[2].mimeType, 'text/csv');
    expect(files[3].mimeType, 'application/json');

    final nameColumn = entriesCsvHeaders.indexOf('name_snapshot');
    final entryRows = parseCsv(files[0].content);
    expect(entryRows, hasLength(3)); // header + 2 live entries
    expect(entryRows.first, entriesCsvHeaders);
    expect(entryRows[1][nameColumn], 'Nasi putih');
    expect(entryRows[2][nameColumn], 'Soto "Padang", jumbo');

    final weightRows = parseCsv(files[1].content);
    expect(weightRows, hasLength(3)); // header + 2 live weights
    expect(weightRows.first, weightsCsvHeaders);
    expect(weightRows[1][weightsCsvHeaders.indexOf('weight_kg')], '70.5');
    expect(weightRows[2][weightsCsvHeaders.indexOf('weight_kg')], '69.8');

    final activityRows = parseCsv(files[2].content);
    expect(activityRows, hasLength(2)); // header + 1 live activity
    expect(activityRows.first, activitiesCsvHeaders);
    expect(
      activityRows[1][activitiesCsvHeaders.indexOf('activity_name')],
      'Lari',
    );

    final profileJson =
        jsonDecode(files[3].content) as Map<String, dynamic>;
    expect(
      (profileJson['profile'] as Map<String, dynamic>)['id'],
      _userId,
    );
    expect(profileJson['foods_user'], hasLength(1));
    expect(profileJson.containsKey('entries'), isFalse);
    expect(profileJson.containsKey('weight_logs'), isFalse);
    expect(profileJson.containsKey('activities'), isFalse);
  });

  test('user without any rows exports empty collections', () async {
    final db = _openDb();
    addTearDown(db.close);
    final files = <ExportFile>[];
    final exporter = LocalDataExporter(
      db: db,
      sink: (file) async {
        files.add(file);
        return true;
      },
      now: _fixedNow,
    );

    final result = await exporter.export(
      userId: _userId,
      format: ExportFormat.json,
    );

    expect(result.ok, isTrue);
    final decoded =
        jsonDecode(files.single.content) as Map<String, dynamic>;
    expect(decoded['profile'], isNull);
    expect(decoded['entries'], isEmpty);
    expect(decoded['weight_logs'], isEmpty);
    expect(decoded['foods_user'], isEmpty);
    expect(decoded['activities'], isEmpty);
  });

  test('non-web fallback returns a graceful failure instead of throwing', (
    ) async {
    final db = _openDb();
    addTearDown(db.close);
    await _seed(db);

    // On the VM (flutter test) the conditional import resolves to the stub
    // sink, which reports "not supported" by returning false.
    final exporter = LocalDataExporter(
      db: db,
      sink: downloadExportFile,
      now: _fixedNow,
    );
    final result = await exporter.export(
      userId: _userId,
      format: ExportFormat.json,
    );

    expect(result.ok, isFalse);
    expect(result.fileNames, isEmpty);
    expect(result.message, LocalDataExporter.unsupportedMessage);

    final direct = await downloadExportFile(
      const ExportFile(
        name: 'kaloriku-export-2026-12-15.json',
        content: '{}',
        mimeType: 'application/json',
      ),
    );
    expect(direct, isFalse);
  });

  test('a sink returning false stops the export with the unsupported message', (
    ) async {
    final db = _openDb();
    addTearDown(db.close);
    await _seed(db);

    var calls = 0;
    final exporter = LocalDataExporter(
      db: db,
      sink: (file) async {
        calls++;
        return false;
      },
      now: _fixedNow,
    );

    final result = await exporter.export(
      userId: _userId,
      format: ExportFormat.csv,
    );

    expect(result.ok, isFalse);
    expect(result.message, LocalDataExporter.unsupportedMessage);
    expect(result.fileNames, isEmpty);
    expect(calls, 1, reason: 'stops at the first file that cannot be saved');
  });

  test('a throwing sink is caught and reported as a failure', () async {
    final db = _openDb();
    addTearDown(db.close);
    await _seed(db);

    final exporter = LocalDataExporter(
      db: db,
      sink: (file) async => throw StateError('browser blocked the download'),
      now: _fixedNow,
    );

    final result = await exporter.export(
      userId: _userId,
      format: ExportFormat.json,
    );

    expect(result.ok, isFalse);
    expect(result.message, LocalDataExporter.failureMessage);
    expect(result.fileNames, isEmpty);
  });

  test('a database error is caught and reported as a failure', () async {
    final closed = _openDb();
    // Open the lazy connection first, then close it so any later query fails.
    await closed.select(closed.profiles).get();
    await closed.close();

    final exporter = LocalDataExporter(
      db: closed,
      sink: (file) async => true,
      now: _fixedNow,
    );

    final result = await exporter.export(
      userId: _userId,
      format: ExportFormat.json,
    );

    expect(result.ok, isFalse);
    expect(result.message, LocalDataExporter.failureMessage);
    expect(result.fileNames, isEmpty);
  });
}
