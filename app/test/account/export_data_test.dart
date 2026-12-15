import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/features/account/export/export_data.dart';

import 'account_test_support.dart';

final DateTime _created = DateTime.utc(2026, 12, 1, 8, 30);

Profile _profile() => Profile(
  id: 'user-1',
  sex: Sex.female,
  birthDate: '1998-01-01',
  heightCm: 160,
  activityLevel: ActivityLevel.light,
  goalType: GoalType.lose,
  goalRateKgWeek: 0.5,
  targetKcal: 1800,
  proteinG: 90,
  carbG: 200,
  fatG: 50,
  locale: 'id-ID',
  createdAt: _created,
  updatedAt: _created,
);

Entry _entry({
  String id = 'entry-1',
  String name = 'Nasi putih',
  double kcal = 195,
  double protein = 4.05,
  double carb = 43.2,
  double fat = 0.45,
  double qtyG = 150,
  String? portionLabel = '1 centong',
  String loggedDate = '2026-12-14',
  double? aiConfidence,
  DateTime? clientCreatedAt,
}) {
  return Entry(
    id: id,
    userId: 'user-1',
    foodType: FoodType.global,
    foodId: 'food-rice',
    nameSnapshot: name,
    kcal: kcal,
    protein: protein,
    carb: carb,
    fat: fat,
    qtyG: qtyG,
    portionLabel: portionLabel,
    meal: Meal.lunch,
    loggedDate: loggedDate,
    source: EntrySource.manual,
    aiConfidence: aiConfidence,
    clientCreatedAt: clientCreatedAt,
    createdAt: _created,
    updatedAt: _created,
  );
}

WeightLog _weight({
  String id = 'weight-1',
  double kg = 68.4,
  String loggedDate = '2026-12-14',
}) {
  return WeightLog(
    id: id,
    userId: 'user-1',
    weightKg: kg,
    loggedDate: loggedDate,
    createdAt: _created,
    updatedAt: _created,
  );
}

FoodUser _food() => FoodUser(
  id: 'food-user-1',
  userId: 'user-1',
  name: 'Nasi uduk rumahan',
  barcode: null,
  kcal_100g: 180,
  protein_100g: 4,
  carb_100g: 30,
  fat_100g: 5,
  fiber_100g: 0.8,
  servings: '[{"label":"centong","grams":100}]',
  createdAt: _created,
  updatedAt: _created,
);

Activity _activity() => Activity(
  id: 'activity-1',
  userId: 'user-1',
  activityName: 'Lari',
  met: 8,
  durationMin: 30,
  weightKg: 70,
  kcalBurned: 280,
  loggedDate: '2026-12-14',
  createdAt: _created,
  updatedAt: _created,
);

ExportSnapshot _snapshot({
  DateTime? exportedAt,
  Profile? profile,
  bool includeProfile = true,
  List<Entry>? entries,
  List<WeightLog>? weightLogs,
  List<FoodUser>? foodsUser,
  List<Activity>? activities,
}) {
  return ExportSnapshot(
    userId: 'user-1',
    exportedAt: exportedAt ?? DateTime.utc(2026, 12, 15, 3),
    profile: includeProfile ? (profile ?? _profile()) : null,
    entries: entries ?? [_entry()],
    weightLogs: weightLogs ?? [_weight()],
    foodsUser: foodsUser ?? [_food()],
    activities: activities ?? [_activity()],
  );
}

int _column(List<String> headers, String name) {
  final index = headers.indexOf(name);
  expect(index, isNot(-1), reason: 'missing column $name');
  return index;
}

void main() {
  group('escapeCsvField', () {
    test('leaves plain fields untouched', () {
      expect(escapeCsvField('Nasi putih'), 'Nasi putih');
      expect(escapeCsvField('150'), '150');
      expect(escapeCsvField(''), '');
    });

    test('quotes fields with commas', () {
      expect(escapeCsvField('Nasi, putih'), '"Nasi, putih"');
    });

    test('doubles embedded quotes', () {
      expect(escapeCsvField('Kopi "tubruk"'), '"Kopi ""tubruk"""');
    });

    test('quotes fields with newlines and carriage returns', () {
      expect(escapeCsvField('Baris1\nBaris2'), '"Baris1\nBaris2"');
      expect(escapeCsvField('Baris1\r\nBaris2'), '"Baris1\r\nBaris2"');
    });

    test('combines comma, quote and newline escaping', () {
      expect(
        escapeCsvField('Nasi, "spesial"\npedas'),
        '"Nasi, ""spesial""\npedas"',
      );
    });
  });

  group('entries CSV', () {
    test('has English headers, one row per entry and ISO dates', () {
      final csv = buildEntriesCsv([
        _entry(clientCreatedAt: DateTime.utc(2026, 12, 14, 1, 2, 3)),
        _entry(
          id: 'entry-2',
          name: 'Ayam goreng',
          kcal: 250.5,
          loggedDate: '2026-12-15',
          portionLabel: null,
          aiConfidence: 0.92,
        ),
      ]);

      final rows = parseCsv(csv);
      expect(rows, hasLength(3));
      expect(rows.first, entriesCsvHeaders);
      expect(entriesCsvHeaders.first, 'id');
      expect(entriesCsvHeaders, contains('logged_date'));
      expect(entriesCsvHeaders, contains('created_at'));
      expect(entriesCsvHeaders, contains('deleted_at'));

      final first = rows[1];
      String cell(String column) => first[_column(entriesCsvHeaders, column)];
      expect(cell('id'), 'entry-1');
      expect(cell('user_id'), 'user-1');
      expect(cell('food_type'), 'global');
      expect(cell('food_id'), 'food-rice');
      expect(cell('name_snapshot'), 'Nasi putih');
      expect(cell('kcal'), '195');
      expect(cell('protein'), '4.05');
      expect(cell('carb'), '43.2');
      expect(cell('fat'), '0.45');
      expect(cell('qty_g'), '150');
      expect(cell('portion_label'), '1 centong');
      expect(cell('meal'), 'lunch');
      expect(cell('logged_date'), '2026-12-14');
      expect(cell('source'), 'manual');
      expect(cell('ai_confidence'), '');
      expect(cell('client_created_at'), '2026-12-14T01:02:03.000Z');
      expect(cell('created_at'), '2026-12-01T08:30:00.000Z');
      expect(cell('updated_at'), '2026-12-01T08:30:00.000Z');
      expect(cell('deleted_at'), '');

      final second = rows[2];
      String cell2(String column) =>
          second[_column(entriesCsvHeaders, column)];
      expect(cell2('name_snapshot'), 'Ayam goreng');
      expect(cell2('kcal'), '250.5');
      expect(cell2('portion_label'), '');
      expect(cell2('ai_confidence'), '0.92');
      expect(cell2('client_created_at'), '');
      expect(cell2('logged_date'), '2026-12-15');
    });

    test('escapes commas, quotes and newlines so cells round-trip', () {
      const tricky = 'Nasi, "spesial"\npedas';
      final csv = buildEntriesCsv([_entry(name: tricky)]);

      expect(csv, contains('"Nasi, ""spesial""\npedas"'));
      final rows = parseCsv(csv);
      expect(rows, hasLength(2));
      expect(
        rows[1][_column(entriesCsvHeaders, 'name_snapshot')],
        tricky,
      );
    });

    test('empty list produces only the header row', () {
      final csv = buildEntriesCsv(const <Entry>[]);
      final rows = parseCsv(csv);
      expect(rows, hasLength(1));
      expect(rows.single, entriesCsvHeaders);
      expect(csv, endsWith('\r\n'));
    });
  });

  group('weights CSV', () {
    test('has English headers, ISO dates and plain numbers', () {
      final csv = buildWeightsCsv([
        _weight(kg: 68.4, loggedDate: '2026-12-14'),
        _weight(id: 'weight-2', kg: 70.0, loggedDate: '2026-12-15'),
      ]);

      final rows = parseCsv(csv);
      expect(rows, hasLength(3));
      expect(rows.first, weightsCsvHeaders);
      String cell(int row, String column) =>
          rows[row][_column(weightsCsvHeaders, column)];

      expect(cell(1, 'id'), 'weight-1');
      expect(cell(1, 'user_id'), 'user-1');
      expect(cell(1, 'weight_kg'), '68.4');
      expect(cell(1, 'logged_date'), '2026-12-14');
      expect(cell(1, 'created_at'), '2026-12-01T08:30:00.000Z');
      expect(cell(1, 'updated_at'), '2026-12-01T08:30:00.000Z');
      expect(cell(1, 'deleted_at'), '');

      expect(cell(2, 'weight_kg'), '70');
      expect(cell(2, 'logged_date'), '2026-12-15');
    });

    test('empty list produces only the header row', () {
      final rows = parseCsv(buildWeightsCsv(const <WeightLog>[]));
      expect(rows, hasLength(1));
      expect(rows.single, weightsCsvHeaders);
    });
  });

  group('foods CSV', () {
    test('escapes the servings JSON array', () {
      final csv = buildFoodsCsv([_food()]);
      expect(csv, contains('""label"":""centong""'));

      final rows = parseCsv(csv);
      expect(rows, hasLength(2));
      expect(rows.first, foodsCsvHeaders);
      String cell(String column) =>
          rows[1][_column(foodsCsvHeaders, column)];
      expect(cell('id'), 'food-user-1');
      expect(cell('name'), 'Nasi uduk rumahan');
      expect(cell('barcode'), '');
      expect(cell('kcal_100g'), '180');
      expect(cell('protein_100g'), '4');
      expect(cell('carb_100g'), '30');
      expect(cell('fat_100g'), '5');
      expect(cell('fiber_100g'), '0.8');
      expect(cell('servings'), '[{"label":"centong","grams":100}]');
    });
  });

  group('JSON export', () {
    test('has exactly the documented top-level keys', () {
      final map = buildExportJsonMap(_snapshot());
      expect(
        map.keys.toList(),
        <String>[
          'exported_at',
          'profile',
          'entries',
          'weight_logs',
          'foods_user',
          'activities',
        ],
      );
      expect(map['exported_at'], '2026-12-15T03:00:00.000Z');
    });

    test('serializes the profile with snake_case fields and ISO dates', () {
      final map = buildExportJsonMap(_snapshot());
      final profile = map['profile'] as Map<String, Object?>;
      expect(profile['id'], 'user-1');
      expect(profile['sex'], 'female');
      expect(profile['birth_date'], '1998-01-01');
      expect(profile['height_cm'], 160);
      expect(profile['activity_level'], 'light');
      expect(profile['goal_type'], 'lose');
      expect(profile['goal_rate_kg_week'], 0.5);
      expect(profile['target_kcal'], 1800);
      expect(profile['protein_g'], 90);
      expect(profile['carb_g'], 200);
      expect(profile['fat_g'], 50);
      expect(profile['locale'], 'id-ID');
      expect(profile['created_at'], '2026-12-01T08:30:00.000Z');
      expect(profile['updated_at'], '2026-12-01T08:30:00.000Z');
      expect(profile['deleted_at'], isNull);
    });

    test('profile is null when the user has none; lists may be empty', () {
      final map = buildExportJsonMap(
        _snapshot(
          includeProfile: false,
          entries: const <Entry>[],
          weightLogs: const <WeightLog>[],
          foodsUser: const <FoodUser>[],
          activities: const <Activity>[],
        ),
      );
      expect(map['profile'], isNull);
      expect(map['entries'], isEmpty);
      expect(map['weight_logs'], isEmpty);
      expect(map['foods_user'], isEmpty);
      expect(map['activities'], isEmpty);
    });

    test('serializes entries, weight logs and foods with ISO timestamps', () {
      final map = buildExportJsonMap(
        _snapshot(
          entries: [
            _entry(
              aiConfidence: 0.8,
              clientCreatedAt: DateTime.utc(2026, 12, 14, 1, 2, 3),
            ),
          ],
        ),
      );

      final entries = map['entries'] as List<Object?>;
      expect(entries, hasLength(1));
      final entry = entries.single as Map<String, Object?>;
      expect(entry['id'], 'entry-1');
      expect(entry['user_id'], 'user-1');
      expect(entry['food_type'], 'global');
      expect(entry['food_id'], 'food-rice');
      expect(entry['name_snapshot'], 'Nasi putih');
      expect(entry['kcal'], 195);
      expect(entry['protein'], 4.05);
      expect(entry['carb'], 43.2);
      expect(entry['fat'], 0.45);
      expect(entry['qty_g'], 150);
      expect(entry['portion_label'], '1 centong');
      expect(entry['meal'], 'lunch');
      expect(entry['logged_date'], '2026-12-14');
      expect(entry['source'], 'manual');
      expect(entry['ai_confidence'], 0.8);
      expect(entry['client_created_at'], '2026-12-14T01:02:03.000Z');
      expect(entry['created_at'], '2026-12-01T08:30:00.000Z');
      expect(entry['updated_at'], '2026-12-01T08:30:00.000Z');
      expect(entry['deleted_at'], isNull);

      final weights = map['weight_logs'] as List<Object?>;
      expect(weights, hasLength(1));
      final weight = weights.single as Map<String, Object?>;
      expect(weight['id'], 'weight-1');
      expect(weight['user_id'], 'user-1');
      expect(weight['weight_kg'], 68.4);
      expect(weight['logged_date'], '2026-12-14');
      expect(weight['created_at'], '2026-12-01T08:30:00.000Z');
      expect(weight['updated_at'], '2026-12-01T08:30:00.000Z');
      expect(weight['deleted_at'], isNull);

      final foods = map['foods_user'] as List<Object?>;
      expect(foods, hasLength(1));
      final food = foods.single as Map<String, Object?>;
      expect(food['id'], 'food-user-1');
      expect(food['user_id'], 'user-1');
      expect(food['name'], 'Nasi uduk rumahan');
      expect(food['barcode'], isNull);
      expect(food['kcal_100g'], 180);
      expect(food['protein_100g'], 4);
      expect(food['carb_100g'], 30);
      expect(food['fat_100g'], 5);
      expect(food['fiber_100g'], 0.8);
      expect(food['servings'], [
        {'label': 'centong', 'grams': 100},
      ]);
      expect(food['created_at'], '2026-12-01T08:30:00.000Z');

      final activities = map['activities'] as List<Object?>;
      expect(activities, hasLength(1));
      final activity = activities.single as Map<String, Object?>;
      expect(activity['id'], 'activity-1');
      expect(activity['user_id'], 'user-1');
      expect(activity['activity_name'], 'Lari');
      expect(activity['met'], 8);
      expect(activity['duration_min'], 30);
      expect(activity['weight_kg'], 70);
      expect(activity['kcal_burned'], 280);
      expect(activity['logged_date'], '2026-12-14');
      expect(activity['created_at'], '2026-12-01T08:30:00.000Z');
      expect(activity['deleted_at'], isNull);
    });

    test('encodeExportJson is valid UTF-8 JSON matching the map', () {
      final snapshot = _snapshot(entries: [_entry(name: 'Soto "Padang", jumbo')]);
      final decoded = jsonDecode(encodeExportJson(snapshot));
      expect(decoded, buildExportJsonMap(snapshot));
      expect(
        (decoded as Map<String, dynamic>)['entries'],
        isA<List<dynamic>>(),
      );
    });

    test('profile + foods JSON used by the CSV bundle', () {
      final decoded =
          jsonDecode(encodeProfileAndFoodsJson(_snapshot()))
              as Map<String, dynamic>;
      expect(decoded.keys.toList(), <String>[
        'exported_at',
        'profile',
        'foods_user',
      ]);
      expect((decoded['profile'] as Map<String, dynamic>)['id'], 'user-1');
      expect(decoded['foods_user'], hasLength(1));
      expect(decoded['exported_at'], '2026-12-15T03:00:00.000Z');
    });
  });

  group('export files', () {
    test('JSON export is a single file named after the local date', () {
      final snapshot = _snapshot(exportedAt: DateTime(2026, 12, 15, 10));
      final files = buildExportFiles(snapshot, ExportFormat.json);

      expect(files, hasLength(1));
      expect(files.single.name, 'kaloriku-export-2026-12-15.json');
      expect(files.single.mimeType, 'application/json');
      final decoded = jsonDecode(files.single.content);
      expect(decoded, buildExportJsonMap(snapshot));
    });

    test(
      'CSV export produces entries, weights, activities CSV and profile JSON',
      () {
        final snapshot = _snapshot(exportedAt: DateTime(2026, 12, 15, 10));
        final files = buildExportFiles(snapshot, ExportFormat.csv);

        expect(files.map((file) => file.name).toList(), <String>[
          'kaloriku-entries-2026-12-15.csv',
          'kaloriku-weights-2026-12-15.csv',
          'kaloriku-activities-2026-12-15.csv',
          'kaloriku-profile-2026-12-15.json',
        ]);
        expect(files[0].mimeType, 'text/csv');
        expect(files[1].mimeType, 'text/csv');
        expect(files[2].mimeType, 'text/csv');
        expect(files[3].mimeType, 'application/json');

        final entryRows = parseCsv(files[0].content);
        expect(entryRows, hasLength(2));
        expect(entryRows.first, entriesCsvHeaders);
        expect(
          entryRows[1][_column(entriesCsvHeaders, 'name_snapshot')],
          'Nasi putih',
        );

        final weightRows = parseCsv(files[1].content);
        expect(weightRows, hasLength(2));
        expect(weightRows.first, weightsCsvHeaders);

        final activityRows = parseCsv(files[2].content);
        expect(activityRows, hasLength(2));
        expect(activityRows.first, activitiesCsvHeaders);
        expect(
          activityRows[1][_column(activitiesCsvHeaders, 'activity_name')],
          'Lari',
        );
        expect(
          activityRows[1][_column(activitiesCsvHeaders, 'kcal_burned')],
          '280',
        );

        final profileJson =
            jsonDecode(files[3].content) as Map<String, dynamic>;
        final profile = profileJson['profile'] as Map<String, dynamic>;
        expect(profile['id'], 'user-1');
        expect(profileJson['foods_user'], hasLength(1));
      },
    );

    test('exportDateStamp uses the local calendar day', () {
      expect(exportDateStamp(DateTime(2026, 12, 15, 23, 59)), '2026-12-15');
      expect(exportDateStamp(DateTime(2026, 1, 5, 0, 1)), '2026-01-05');
    });
  });
}
