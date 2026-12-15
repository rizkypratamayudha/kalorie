import 'dart:convert';

import '../../../core/db/app_database.dart';
import '../../../core/db/db_dates.dart';
import 'export_file.dart';

/// Export format offered in the "Data & privasi" section.
enum ExportFormat {
  json(label: 'JSON'),
  csv(label: 'CSV');

  const ExportFormat({required this.label});

  /// Short label shown on the export buttons.
  final String label;
}

/// Snapshot of everything exported for one user at one instant.
class ExportSnapshot {
  const ExportSnapshot({
    required this.userId,
    required this.exportedAt,
    required this.profile,
    required this.entries,
    required this.weightLogs,
    required this.foodsUser,
    this.activities = const <Activity>[],
  });

  final String userId;

  /// Instant the export was generated (stored in UTC).
  final DateTime exportedAt;

  final Profile? profile;
  final List<Entry> entries;
  final List<WeightLog> weightLogs;
  final List<FoodUser> foodsUser;
  final List<Activity> activities;
}

const String _jsonMimeType = 'application/json';
const String _csvMimeType = 'text/csv';

String _iso(DateTime value) => value.toUtc().toIso8601String();

String? _isoOrNull(DateTime? value) => value == null ? null : _iso(value);

// ---------------------------------------------------------------------------
// Row serializers (snake_case, mirroring the local / remote schema)
// ---------------------------------------------------------------------------

/// Profile row as a JSON map; timestamps are ISO 8601 UTC strings.
Map<String, Object?> exportProfileJson(Profile row) => <String, Object?>{
  'id': row.id,
  'sex': row.sex.name,
  'birth_date': row.birthDate,
  'height_cm': row.heightCm,
  'activity_level': row.activityLevel.name,
  'goal_type': row.goalType.name,
  'goal_rate_kg_week': row.goalRateKgWeek,
  'target_kcal': row.targetKcal,
  'protein_g': row.proteinG,
  'carb_g': row.carbG,
  'fat_g': row.fatG,
  'locale': row.locale,
  'created_at': _iso(row.createdAt),
  'updated_at': _iso(row.updatedAt),
  'deleted_at': _isoOrNull(row.deletedAt),
};

/// Diary entry row as a JSON map (`logged_date` stays `yyyy-MM-dd`).
Map<String, Object?> exportEntryJson(Entry row) => <String, Object?>{
  'id': row.id,
  'user_id': row.userId,
  'food_type': row.foodType.name,
  'food_id': row.foodId,
  'name_snapshot': row.nameSnapshot,
  'kcal': row.kcal,
  'protein': row.protein,
  'carb': row.carb,
  'fat': row.fat,
  'qty_g': row.qtyG,
  'portion_label': row.portionLabel,
  'meal': row.meal.name,
  'logged_date': row.loggedDate,
  'source': row.source.name,
  'ai_confidence': row.aiConfidence,
  'client_created_at': _isoOrNull(row.clientCreatedAt),
  'created_at': _iso(row.createdAt),
  'updated_at': _iso(row.updatedAt),
  'deleted_at': _isoOrNull(row.deletedAt),
};

/// Weight log row as a JSON map.
Map<String, Object?> exportWeightLogJson(WeightLog row) => <String, Object?>{
  'id': row.id,
  'user_id': row.userId,
  'weight_kg': row.weightKg,
  'logged_date': row.loggedDate,
  'created_at': _iso(row.createdAt),
  'updated_at': _iso(row.updatedAt),
  'deleted_at': _isoOrNull(row.deletedAt),
};

/// Activity row as a JSON map.
Map<String, Object?> exportActivityJson(Activity row) => <String, Object?>{
  'id': row.id,
  'user_id': row.userId,
  'activity_name': row.activityName,
  'met': row.met,
  'duration_min': row.durationMin,
  'weight_kg': row.weightKg,
  'kcal_burned': row.kcalBurned,
  'logged_date': row.loggedDate,
  'created_at': _iso(row.createdAt),
  'updated_at': _iso(row.updatedAt),
  'deleted_at': _isoOrNull(row.deletedAt),
};

Object _decodeServings(String raw) {
  try {
    final decoded = jsonDecode(raw);
    if (decoded is List) return decoded;
  } on FormatException {
    // Fall through to an empty list for corrupt local data.
  }
  return const <Object?>[];
}

/// Custom food row as a JSON map; `servings` is emitted as a JSON array.
Map<String, Object?> exportFoodUserJson(FoodUser row) => <String, Object?>{
  'id': row.id,
  'user_id': row.userId,
  'name': row.name,
  'barcode': row.barcode,
  'kcal_100g': row.kcal_100g,
  'protein_100g': row.protein_100g,
  'carb_100g': row.carb_100g,
  'fat_100g': row.fat_100g,
  'fiber_100g': row.fiber_100g,
  'servings': _decodeServings(row.servings),
  'created_at': _iso(row.createdAt),
  'updated_at': _iso(row.updatedAt),
  'deleted_at': _isoOrNull(row.deletedAt),
};

// ---------------------------------------------------------------------------
// JSON export
// ---------------------------------------------------------------------------

/// Single-file JSON export:
/// `{ exported_at, profile, entries, weight_logs, foods_user, activities }`.
Map<String, Object?> buildExportJsonMap(ExportSnapshot snapshot) {
  final profile = snapshot.profile;
  return <String, Object?>{
    'exported_at': _iso(snapshot.exportedAt),
    'profile': profile == null ? null : exportProfileJson(profile),
    'entries': <Object?>[
      for (final entry in snapshot.entries) exportEntryJson(entry),
    ],
    'weight_logs': <Object?>[
      for (final log in snapshot.weightLogs) exportWeightLogJson(log),
    ],
    'foods_user': <Object?>[
      for (final food in snapshot.foodsUser) exportFoodUserJson(food),
    ],
    'activities': <Object?>[
      for (final activity in snapshot.activities) exportActivityJson(activity),
    ],
  };
}

/// Pretty-printed UTF-8 JSON of [snapshot].
String encodeExportJson(ExportSnapshot snapshot) =>
    const JsonEncoder.withIndent('  ').convert(buildExportJsonMap(snapshot));

/// JSON that accompanies the CSV files: `{ exported_at, profile, foods_user }`.
String encodeProfileAndFoodsJson(ExportSnapshot snapshot) {
  final profile = snapshot.profile;
  return const JsonEncoder.withIndent('  ').convert(<String, Object?>{
    'exported_at': _iso(snapshot.exportedAt),
    'profile': profile == null ? null : exportProfileJson(profile),
    'foods_user': <Object?>[
      for (final food in snapshot.foodsUser) exportFoodUserJson(food),
    ],
  });
}

// ---------------------------------------------------------------------------
// CSV export
// ---------------------------------------------------------------------------

const List<String> entriesCsvHeaders = <String>[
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
];

const List<String> weightsCsvHeaders = <String>[
  'id',
  'user_id',
  'weight_kg',
  'logged_date',
  'created_at',
  'updated_at',
  'deleted_at',
];

const List<String> activitiesCsvHeaders = <String>[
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
];

const List<String> foodsCsvHeaders = <String>[
  'id',
  'user_id',
  'name',
  'barcode',
  'kcal_100g',
  'protein_100g',
  'carb_100g',
  'fat_100g',
  'fiber_100g',
  'servings',
  'created_at',
  'updated_at',
  'deleted_at',
];

/// Escapes one CSV field per RFC 4180: fields containing a comma, double
/// quote, CR or LF are wrapped in double quotes and embedded quotes are
/// doubled. Everything else is emitted as-is.
String escapeCsvField(String value) {
  final needsQuotes =
      value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r');
  if (!needsQuotes) return value;
  return '"${value.replaceAll('"', '""')}"';
}

String _csvRow(List<String> fields) => fields.map(escapeCsvField).join(',');

String _csvNumber(double? value) {
  if (value == null) return '';
  if (value == value.truncateToDouble()) return value.toInt().toString();
  return value.toString();
}

String _csvText(String? value) => value ?? '';

String _encodeCsv(List<String> headers, Iterable<List<String>> rows) {
  final buffer = StringBuffer()..write(_csvRow(headers));
  for (final row in rows) {
    buffer
      ..write('\r\n')
      ..write(_csvRow(row));
  }
  // Trailing CRLF so the last row is terminated like every other one.
  buffer.write('\r\n');
  return buffer.toString();
}

/// CSV of all exported entries: English headers, `yyyy-MM-dd` for
/// `logged_date` and ISO 8601 UTC timestamps for the audit columns.
String buildEntriesCsv(Iterable<Entry> entries) {
  return _encodeCsv(entriesCsvHeaders, <List<String>>[
    for (final row in entries)
      <String>[
        row.id,
        row.userId,
        row.foodType.name,
        _csvText(row.foodId),
        row.nameSnapshot,
        _csvNumber(row.kcal),
        _csvNumber(row.protein),
        _csvNumber(row.carb),
        _csvNumber(row.fat),
        _csvNumber(row.qtyG),
        _csvText(row.portionLabel),
        row.meal.name,
        row.loggedDate,
        row.source.name,
        _csvNumber(row.aiConfidence),
        _csvText(_isoOrNull(row.clientCreatedAt)),
        _iso(row.createdAt),
        _iso(row.updatedAt),
        _csvText(_isoOrNull(row.deletedAt)),
      ],
  ]);
}

/// CSV of all exported weight logs.
String buildWeightsCsv(Iterable<WeightLog> logs) {
  return _encodeCsv(weightsCsvHeaders, <List<String>>[
    for (final row in logs)
      <String>[
        row.id,
        row.userId,
        _csvNumber(row.weightKg),
        row.loggedDate,
        _iso(row.createdAt),
        _iso(row.updatedAt),
        _csvText(_isoOrNull(row.deletedAt)),
      ],
  ]);
}

/// CSV of all exported activities.
String buildActivitiesCsv(Iterable<Activity> activities) {
  return _encodeCsv(activitiesCsvHeaders, <List<String>>[
    for (final row in activities)
      <String>[
        row.id,
        row.userId,
        row.activityName,
        _csvNumber(row.met),
        row.durationMin.toString(),
        _csvNumber(row.weightKg),
        row.kcalBurned.toString(),
        row.loggedDate,
        _iso(row.createdAt),
        _iso(row.updatedAt),
        _csvText(_isoOrNull(row.deletedAt)),
      ],
  ]);
}

/// CSV of all exported custom foods (`servings` is the JSON array as text).
String buildFoodsCsv(Iterable<FoodUser> foods) {
  return _encodeCsv(foodsCsvHeaders, <List<String>>[
    for (final row in foods)
      <String>[
        row.id,
        row.userId,
        row.name,
        _csvText(row.barcode),
        _csvNumber(row.kcal_100g),
        _csvNumber(row.protein_100g),
        _csvNumber(row.carb_100g),
        _csvNumber(row.fat_100g),
        _csvNumber(row.fiber_100g),
        row.servings,
        _iso(row.createdAt),
        _iso(row.updatedAt),
        _csvText(_isoOrNull(row.deletedAt)),
      ],
  ]);
}

// ---------------------------------------------------------------------------
// Files
// ---------------------------------------------------------------------------

/// Calendar-day stamp used in file names, based on the local date of the
/// export (`2026-12-15`).
String exportDateStamp(DateTime exportedAt) => dayKey(exportedAt.toLocal());

/// Builds the files of one export:
///
/// * [ExportFormat.json]: a single `kaloriku-export-<date>.json` with
///   `{ exported_at, profile, entries, weight_logs, foods_user, activities }`.
/// * [ExportFormat.csv]: `kaloriku-entries-<date>.csv`,
///   `kaloriku-weights-<date>.csv`, `kaloriku-activities-<date>.csv` and
///   `kaloriku-profile-<date>.json`
///   (`{ exported_at, profile, foods_user }`, since foods have no CSV of their
///   own in this bundle).
List<ExportFile> buildExportFiles(ExportSnapshot snapshot, ExportFormat format) {
  final stamp = exportDateStamp(snapshot.exportedAt);
  switch (format) {
    case ExportFormat.json:
      return <ExportFile>[
        ExportFile(
          name: 'kaloriku-export-$stamp.json',
          content: encodeExportJson(snapshot),
          mimeType: _jsonMimeType,
        ),
      ];
    case ExportFormat.csv:
      return <ExportFile>[
        ExportFile(
          name: 'kaloriku-entries-$stamp.csv',
          content: buildEntriesCsv(snapshot.entries),
          mimeType: _csvMimeType,
        ),
        ExportFile(
          name: 'kaloriku-weights-$stamp.csv',
          content: buildWeightsCsv(snapshot.weightLogs),
          mimeType: _csvMimeType,
        ),
        ExportFile(
          name: 'kaloriku-activities-$stamp.csv',
          content: buildActivitiesCsv(snapshot.activities),
          mimeType: _csvMimeType,
        ),
        ExportFile(
          name: 'kaloriku-profile-$stamp.json',
          content: encodeProfileAndFoodsJson(snapshot),
          mimeType: _jsonMimeType,
        ),
      ];
  }
}
