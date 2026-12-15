/// Mapping helpers between the remote PostgREST JSON shape (snake_case,
/// timestamptz ISO strings, jsonb arrays) and the local Drift rows/companions.
///
/// Dates without time (`birth_date`, `logged_date`) are plain `yyyy-MM-dd`
/// strings on both sides. Timestamps are UTC [DateTime] locally and ISO strings
/// with an explicit UTC designator remotely.
library;

import 'dart:convert';

import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../db/enums.dart';

// ---------------------------------------------------------------------------
// Timestamps and primitives
// ---------------------------------------------------------------------------

/// Formats [value] as a UTC ISO-8601 string accepted by Postgres timestamptz.
String formatTimestamp(DateTime value) => value.toUtc().toIso8601String();

String? formatTimestampOrNull(DateTime? value) =>
    value == null ? null : formatTimestamp(value);

/// Parses a remote timestamptz string into a UTC [DateTime].
DateTime parseTimestamp(Object? value, String field) {
  if (value is DateTime) return value.toUtc();
  if (value is String) {
    final parsed = DateTime.tryParse(value);
    if (parsed != null) return parsed.toUtc();
  }
  throw FormatException('Expected a timestamp for $field', value);
}

DateTime? parseTimestampOrNull(Object? value, String field) =>
    value == null ? null : parseTimestamp(value, field);

String _requireString(Object? value, String field) {
  if (value is String) return value;
  throw FormatException('Expected a string for $field', value);
}

String? _optionalString(Object? value) => value is String ? value : null;

bool _optionalBool(Object? value, String field) {
  if (value == null) return false;
  if (value is bool) return value;
  throw FormatException('Expected a boolean for $field', value);
}

int _requireInt(Object? value, String field) {
  if (value is num) return value.toInt();
  if (value is String) {
    final parsed = int.tryParse(value);
    if (parsed != null) return parsed;
  }
  throw FormatException('Expected an integer for $field', value);
}

double _requireDouble(Object? value, String field) {
  if (value is num) return value.toDouble();
  if (value is String) {
    final parsed = double.tryParse(value);
    if (parsed != null) return parsed;
  }
  throw FormatException('Expected a number for $field', value);
}

double? _optionalDouble(Object? value) =>
    value == null ? null : _requireDouble(value, 'number');

T _requireEnum<T extends Enum>(List<T> values, Object? raw, String field) {
  if (raw is String) {
    for (final value in values) {
      if (value.name == raw) return value;
    }
  }
  throw FormatException('Unknown value for $field', raw);
}

/// Decodes the local TEXT `servings` column into the JSON array Postgres
/// expects for its `jsonb` column.
Object decodeServingsForRemote(String raw) {
  try {
    final decoded = jsonDecode(raw);
    if (decoded is List) return decoded;
  } on FormatException {
    // Fall through to an empty list for corrupt local data.
  }
  return const <Object?>[];
}

/// Encodes the remote `servings` jsonb value into the local TEXT column.
String encodeServingsFromRemote(Object? raw, String field) {
  if (raw == null) return '[]';
  if (raw is String) return raw;
  if (raw is List || raw is Map) return jsonEncode(raw);
  throw FormatException('Expected a JSON value for $field', raw);
}

// ---------------------------------------------------------------------------
// Local rows -> remote JSON (outbox payloads)
// ---------------------------------------------------------------------------
//
// `updated_at` is intentionally absent from every payload: it is server-owned.
// Postgres fills the default `now()` on INSERT and the `set_updated_at` trigger
// stamps it on UPDATE, so client clock skew can never make a new row look older
// than another device's pull cursor. `created_at` stays client-supplied so
// offline creations keep their original time (the column also has a server
// default for safety).

/// Writable `profiles` row as PostgREST expects it (no `updated_at`).
Map<String, dynamic> profileToRemoteJson(Profile row) => {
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
  'created_at': formatTimestamp(row.createdAt),
  'deleted_at': formatTimestampOrNull(row.deletedAt),
};

/// Writable `foods_user` row as PostgREST expects it (`servings` as a JSON
/// array, no `updated_at`).
Map<String, dynamic> foodUserToRemoteJson(FoodUser row) => {
  'id': row.id,
  'user_id': row.userId,
  'name': row.name,
  'barcode': row.barcode,
  'kcal_100g': row.kcal_100g,
  'protein_100g': row.protein_100g,
  'carb_100g': row.carb_100g,
  'fat_100g': row.fat_100g,
  'fiber_100g': row.fiber_100g,
  'servings': decodeServingsForRemote(row.servings),
  'created_at': formatTimestamp(row.createdAt),
  'deleted_at': formatTimestampOrNull(row.deletedAt),
};

/// Writable `entries` row as PostgREST expects it (no `updated_at`).
Map<String, dynamic> entryToRemoteJson(Entry row) => {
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
  'client_created_at': formatTimestampOrNull(row.clientCreatedAt),
  'created_at': formatTimestamp(row.createdAt),
  'deleted_at': formatTimestampOrNull(row.deletedAt),
};

/// Writable `weight_logs` row as PostgREST expects it (no `updated_at`).
Map<String, dynamic> weightLogToRemoteJson(WeightLog row) => {
  'id': row.id,
  'user_id': row.userId,
  'weight_kg': row.weightKg,
  'logged_date': row.loggedDate,
  'created_at': formatTimestamp(row.createdAt),
  'deleted_at': formatTimestampOrNull(row.deletedAt),
};

/// Writable `activities` row as PostgREST expects it (no `updated_at`).
Map<String, dynamic> activityToRemoteJson(Activity row) => {
  'id': row.id,
  'user_id': row.userId,
  'activity_name': row.activityName,
  'met': row.met,
  'duration_min': row.durationMin,
  'weight_kg': row.weightKg,
  'kcal_burned': row.kcalBurned,
  'logged_date': row.loggedDate,
  'created_at': formatTimestamp(row.createdAt),
  'deleted_at': formatTimestampOrNull(row.deletedAt),
};

/// Full `favorites` row as PostgREST expects it.
Map<String, dynamic> favoriteToRemoteJson(Favorite row) => {
  'user_id': row.userId,
  'food_type': row.foodType.name,
  'food_id': row.foodId,
  'created_at': formatTimestamp(row.createdAt),
};

/// Key-only `favorites` payload used by hard deletes.
Map<String, dynamic> favoriteKeyToRemoteJson({
  required String userId,
  required FoodType foodType,
  required String foodId,
}) => {'user_id': userId, 'food_type': foodType.name, 'food_id': foodId};

// ---------------------------------------------------------------------------
// Remote JSON -> Drift companions (pull)
// ---------------------------------------------------------------------------

ProfilesCompanion profileCompanionFromRemote(Map<String, dynamic> json) {
  return ProfilesCompanion(
    id: Value(_requireString(json['id'], 'profiles.id')),
    sex: Value(_requireEnum(Sex.values, json['sex'], 'profiles.sex')),
    birthDate: Value(_requireString(json['birth_date'], 'profiles.birth_date')),
    heightCm: Value(_requireInt(json['height_cm'], 'profiles.height_cm')),
    activityLevel: Value(
      _requireEnum(
        ActivityLevel.values,
        json['activity_level'],
        'profiles.activity_level',
      ),
    ),
    goalType: Value(
      _requireEnum(GoalType.values, json['goal_type'], 'profiles.goal_type'),
    ),
    goalRateKgWeek: Value(_optionalDouble(json['goal_rate_kg_week'])),
    targetKcal: Value(_requireInt(json['target_kcal'], 'profiles.target_kcal')),
    proteinG: Value(_requireInt(json['protein_g'], 'profiles.protein_g')),
    carbG: Value(_requireInt(json['carb_g'], 'profiles.carb_g')),
    fatG: Value(_requireInt(json['fat_g'], 'profiles.fat_g')),
    locale: Value(_optionalString(json['locale']) ?? 'id-ID'),
    createdAt: Value(parseTimestamp(json['created_at'], 'profiles.created_at')),
    updatedAt: Value(parseTimestamp(json['updated_at'], 'profiles.updated_at')),
    deletedAt: Value(
      parseTimestampOrNull(json['deleted_at'], 'profiles.deleted_at'),
    ),
  );
}

/// Maps a remote `foods_global` row into the local read-only catalog mirror.
///
/// Catalog rows are only ever pulled (remote -> local); the client never
/// writes them, so there is no matching outbox payload builder.
FoodsGlobalCompanion foodGlobalCompanionFromRemote(Map<String, dynamic> json) {
  return FoodsGlobalCompanion(
    id: Value(_requireString(json['id'], 'foods_global.id')),
    name: Value(_requireString(json['name'], 'foods_global.name')),
    brand: Value(_optionalString(json['brand'])),
    barcode: Value(_optionalString(json['barcode'])),
    kcal_100g: Value(
      _requireDouble(json['kcal_100g'], 'foods_global.kcal_100g'),
    ),
    protein_100g: Value(_optionalDouble(json['protein_100g']) ?? 0),
    carb_100g: Value(_optionalDouble(json['carb_100g']) ?? 0),
    fat_100g: Value(_optionalDouble(json['fat_100g']) ?? 0),
    fiber_100g: Value(_optionalDouble(json['fiber_100g'])),
    servings: Value(
      encodeServingsFromRemote(json['servings'], 'foods_global.servings'),
    ),
    category: Value(_optionalString(json['category'])),
    source: Value(
      _requireEnum(FoodSource.values, json['source'], 'foods_global.source'),
    ),
    verified: Value(_optionalBool(json['verified'], 'foods_global.verified')),
    createdAt: Value(
      parseTimestamp(json['created_at'], 'foods_global.created_at'),
    ),
    updatedAt: Value(
      parseTimestamp(json['updated_at'], 'foods_global.updated_at'),
    ),
    deletedAt: Value(
      parseTimestampOrNull(json['deleted_at'], 'foods_global.deleted_at'),
    ),
    imageUrl: Value(_optionalString(json['image_url'])),
  );
}

FoodsUserCompanion foodUserCompanionFromRemote(Map<String, dynamic> json) {
  return FoodsUserCompanion(
    id: Value(_requireString(json['id'], 'foods_user.id')),
    userId: Value(_requireString(json['user_id'], 'foods_user.user_id')),
    name: Value(_requireString(json['name'], 'foods_user.name')),
    barcode: Value(_optionalString(json['barcode'])),
    kcal_100g: Value(_requireDouble(json['kcal_100g'], 'foods_user.kcal_100g')),
    protein_100g: Value(_optionalDouble(json['protein_100g']) ?? 0),
    carb_100g: Value(_optionalDouble(json['carb_100g']) ?? 0),
    fat_100g: Value(_optionalDouble(json['fat_100g']) ?? 0),
    fiber_100g: Value(_optionalDouble(json['fiber_100g'])),
    servings: Value(
      encodeServingsFromRemote(json['servings'], 'foods_user.servings'),
    ),
    createdAt: Value(
      parseTimestamp(json['created_at'], 'foods_user.created_at'),
    ),
    updatedAt: Value(
      parseTimestamp(json['updated_at'], 'foods_user.updated_at'),
    ),
    deletedAt: Value(
      parseTimestampOrNull(json['deleted_at'], 'foods_user.deleted_at'),
    ),
  );
}

EntriesCompanion entryCompanionFromRemote(Map<String, dynamic> json) {
  return EntriesCompanion(
    id: Value(_requireString(json['id'], 'entries.id')),
    userId: Value(_requireString(json['user_id'], 'entries.user_id')),
    foodType: Value(
      _requireEnum(FoodType.values, json['food_type'], 'entries.food_type'),
    ),
    foodId: Value(_optionalString(json['food_id'])),
    nameSnapshot: Value(
      _requireString(json['name_snapshot'], 'entries.name_snapshot'),
    ),
    kcal: Value(_requireDouble(json['kcal'], 'entries.kcal')),
    protein: Value(_optionalDouble(json['protein']) ?? 0),
    carb: Value(_optionalDouble(json['carb']) ?? 0),
    fat: Value(_optionalDouble(json['fat']) ?? 0),
    qtyG: Value(_requireDouble(json['qty_g'], 'entries.qty_g')),
    portionLabel: Value(_optionalString(json['portion_label'])),
    meal: Value(_requireEnum(Meal.values, json['meal'], 'entries.meal')),
    loggedDate: Value(
      _requireString(json['logged_date'], 'entries.logged_date'),
    ),
    source: Value(
      _requireEnum(EntrySource.values, json['source'], 'entries.source'),
    ),
    aiConfidence: Value(_optionalDouble(json['ai_confidence'])),
    clientCreatedAt: Value(
      parseTimestampOrNull(
        json['client_created_at'],
        'entries.client_created_at',
      ),
    ),
    createdAt: Value(parseTimestamp(json['created_at'], 'entries.created_at')),
    updatedAt: Value(parseTimestamp(json['updated_at'], 'entries.updated_at')),
    deletedAt: Value(
      parseTimestampOrNull(json['deleted_at'], 'entries.deleted_at'),
    ),
  );
}

WeightLogsCompanion weightLogCompanionFromRemote(Map<String, dynamic> json) {
  return WeightLogsCompanion(
    id: Value(_requireString(json['id'], 'weight_logs.id')),
    userId: Value(_requireString(json['user_id'], 'weight_logs.user_id')),
    weightKg: Value(_requireDouble(json['weight_kg'], 'weight_logs.weight_kg')),
    loggedDate: Value(
      _requireString(json['logged_date'], 'weight_logs.logged_date'),
    ),
    createdAt: Value(
      parseTimestamp(json['created_at'], 'weight_logs.created_at'),
    ),
    updatedAt: Value(
      parseTimestamp(json['updated_at'], 'weight_logs.updated_at'),
    ),
    deletedAt: Value(
      parseTimestampOrNull(json['deleted_at'], 'weight_logs.deleted_at'),
    ),
  );
}

ActivitiesCompanion activityCompanionFromRemote(Map<String, dynamic> json) {
  return ActivitiesCompanion(
    id: Value(_requireString(json['id'], 'activities.id')),
    userId: Value(_requireString(json['user_id'], 'activities.user_id')),
    activityName: Value(
      _requireString(json['activity_name'], 'activities.activity_name'),
    ),
    met: Value(_requireDouble(json['met'], 'activities.met')),
    durationMin: Value(
      _requireInt(json['duration_min'], 'activities.duration_min'),
    ),
    weightKg: Value(
      _requireDouble(json['weight_kg'], 'activities.weight_kg'),
    ),
    kcalBurned: Value(
      _requireInt(json['kcal_burned'], 'activities.kcal_burned'),
    ),
    loggedDate: Value(
      _requireString(json['logged_date'], 'activities.logged_date'),
    ),
    createdAt: Value(
      parseTimestamp(json['created_at'], 'activities.created_at'),
    ),
    updatedAt: Value(
      parseTimestamp(json['updated_at'], 'activities.updated_at'),
    ),
    deletedAt: Value(
      parseTimestampOrNull(json['deleted_at'], 'activities.deleted_at'),
    ),
  );
}

EntitlementsCompanion entitlementCompanionFromRemote(
  Map<String, dynamic> json,
) {
  return EntitlementsCompanion(
    userId: Value(_requireString(json['user_id'], 'entitlements.user_id')),
    tier: Value(
      _requireEnum(EntitlementTier.values, json['tier'], 'entitlements.tier'),
    ),
    expiresAt: Value(
      parseTimestampOrNull(json['expires_at'], 'entitlements.expires_at'),
    ),
    provider: Value(_optionalString(json['provider'])),
    createdAt: Value(
      parseTimestamp(json['created_at'], 'entitlements.created_at'),
    ),
    updatedAt: Value(
      parseTimestamp(json['updated_at'], 'entitlements.updated_at'),
    ),
  );
}

FavoritesCompanion favoriteCompanionFromRemote(Map<String, dynamic> json) {
  return FavoritesCompanion(
    userId: Value(_requireString(json['user_id'], 'favorites.user_id')),
    foodType: Value(
      _requireEnum(FoodType.values, json['food_type'], 'favorites.food_type'),
    ),
    foodId: Value(_requireString(json['food_id'], 'favorites.food_id')),
    createdAt: Value(
      parseTimestamp(json['created_at'], 'favorites.created_at'),
    ),
  );
}
