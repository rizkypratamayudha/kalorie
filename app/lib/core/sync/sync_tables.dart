import '../db/enums.dart';

/// Names and keys of the remote tables that take part in user-data sync.
///
/// `foods_global` and `catalog_state` belong to the catalog sync (T1.4) and
/// `usage_daily` is server-only, so none of them appear in the push/pull lists
/// here.
abstract final class SyncTables {
  static const String profiles = 'profiles';
  static const String foodsUser = 'foods_user';
  static const String entries = 'entries';
  static const String weightLogs = 'weight_logs';
  static const String activities = 'activities';
  static const String favorites = 'favorites';

  /// Read-only on the client: pulled but never pushed.
  static const String entitlements = 'entitlements';

  /// Shared catalog tables kept on sign-out.
  static const String foodsGlobal = 'foods_global';
  static const String catalogState = 'catalog_state';

  /// Tables pulled by `updated_at > cursor` delta.
  static const List<String> deltaPullTables = [
    profiles,
    foodsUser,
    entries,
    weightLogs,
    activities,
    entitlements,
  ];

  /// Conflict target for the id-keyed tables (`on_conflict=id`).
  static const String idConflictTarget = 'id';

  /// Conflict target for the composite-key `favorites` table.
  static const String favoritesConflictTarget = 'user_id,food_type,food_id';

  /// Tables that have a `deleted_at` column and are therefore pushed with an
  /// upsert even when the local operation is a delete.
  static const Set<String> softDeleteTables = {
    profiles,
    foodsUser,
    entries,
    weightLogs,
    activities,
  };
}

/// Deterministic `outbox.row_id` for a favorite row.
///
/// `favorites` has no single-column primary key, so the composite key is
/// joined into one string. UUIDs and the `food_type` values never contain `|`.
String favoriteRowId({
  required String userId,
  required FoodType foodType,
  required String foodId,
}) => '$userId|${foodType.name}|$foodId';
