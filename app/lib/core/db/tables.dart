import 'package:drift/drift.dart';

import 'db_dates.dart';
import 'enums.dart';

// In drift Dart tables the getter name *is* the SQL column name (camelCase is
// converted to snake_case). The `*_100g` and `table_name` getters below keep
// their SQL spelling so the local schema mirrors `tech-stack.md` §6.1 and §7.1
// byte for byte, which keeps raw SQL and the sync mapping unambiguous.
// ignore_for_file: non_constant_identifier_names

/// Local mirror of `public.profiles` (`tech-stack.md` §6.1).
///
/// `id` is the Supabase `auth.users.id`. Accounts live in Postgres, so local
/// tables never declare foreign keys to them; user scoped queries filter on
/// `user_id` / `id` instead.
///
/// Snake case SQL names are drift's default (`caseFromDartToSql`).
@DataClassName('Profile')
class Profiles extends Table {
  TextColumn get id => text()();

  TextColumn get sex => textEnum<Sex>()();

  /// `date`, stored as `yyyy-MM-dd`.
  TextColumn get birthDate => text()();

  IntColumn get heightCm => integer()();

  TextColumn get activityLevel => textEnum<ActivityLevel>()();

  TextColumn get goalType => textEnum<GoalType>()();

  RealColumn get goalRateKgWeek => real().nullable()();

  IntColumn get targetKcal => integer()();

  IntColumn get proteinG => integer()();

  IntColumn get carbG => integer()();

  IntColumn get fatG => integer()();

  TextColumn get locale => text().withDefault(const Constant('id-ID'))();

  DateTimeColumn get createdAt => dateTime().clientDefault(nowUtc)();

  DateTimeColumn get updatedAt => dateTime().clientDefault(nowUtc)();

  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
    'CHECK (sex IN (\'male\', \'female\'))',
    'CHECK (height_cm BETWEEN 100 AND 250)',
    'CHECK (activity_level IN ('
        '\'sedentary\', \'light\', \'moderate\', \'active\', \'very_active\'))',
    'CHECK (goal_type IN (\'lose\', \'maintain\', \'gain\'))',
    'CHECK (target_kcal > 0)',
  ];
}

/// Read-only food catalog shared by every user (`public.foods_global`).
///
/// `servings` is a JSON array of `{"label": ..., "grams": ...}` objects kept as
/// `TEXT` because SQLite has no `jsonb`.
///
/// Indexes are the local counterparts of `tech-stack.md` §6.2, except that the
/// `barcode` index is not unique here: Postgres can use a partial unique index
/// (`where deleted_at is null`), while soft deleted rows may share a barcode
/// locally.
@DataClassName('FoodGlobal')
@TableIndex(name: 'foods_global_name_idx', columns: {#name})
@TableIndex(name: 'foods_global_barcode_idx', columns: {#barcode})
@TableIndex(name: 'foods_global_updated_idx', columns: {#updatedAt})
class FoodsGlobal extends Table {
  TextColumn get id => text()();

  TextColumn get name => text()();

  TextColumn get brand => text().nullable()();

  TextColumn get barcode => text().nullable()();

  RealColumn get kcal_100g => real()();

  RealColumn get protein_100g => real().withDefault(const Constant(0))();

  RealColumn get carb_100g => real().withDefault(const Constant(0))();

  RealColumn get fat_100g => real().withDefault(const Constant(0))();

  RealColumn get fiber_100g => real().nullable()();

  TextColumn get servings => text().withDefault(const Constant('[]'))();

  TextColumn get category => text().nullable()();

  TextColumn get source => textEnum<FoodSource>()();

  BoolColumn get verified => boolean().withDefault(const Constant(false))();

  DateTimeColumn get createdAt => dateTime().clientDefault(nowUtc)();

  DateTimeColumn get updatedAt => dateTime().clientDefault(nowUtc)();

  DateTimeColumn get deletedAt => dateTime().nullable()();

  /// Optional https product photo URL (Open Food Facts); null for TKPI rows.
  /// Kept last so fresh installs match the `alter table add column` order of
  /// schema v2 migrations.
  TextColumn get imageUrl => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
    'CHECK (source IN (\'tkpi\', \'off\', \'admin\'))',
  ];
}

/// User created foods (`public.foods_user`).
@DataClassName('FoodUser')
@TableIndex(name: 'foods_user_user_name_idx', columns: {#userId, #name})
class FoodsUser extends Table {
  TextColumn get id => text()();

  TextColumn get userId => text()();

  TextColumn get name => text()();

  TextColumn get barcode => text().nullable()();

  RealColumn get kcal_100g => real()();

  RealColumn get protein_100g => real().withDefault(const Constant(0))();

  RealColumn get carb_100g => real().withDefault(const Constant(0))();

  RealColumn get fat_100g => real().withDefault(const Constant(0))();

  RealColumn get fiber_100g => real().nullable()();

  TextColumn get servings => text().withDefault(const Constant('[]'))();

  DateTimeColumn get createdAt => dateTime().clientDefault(nowUtc)();

  DateTimeColumn get updatedAt => dateTime().clientDefault(nowUtc)();

  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Diary entries (`public.entries`).
///
/// Entries keep a copy of the nutrition of the moment they were logged
/// (`name_snapshot`, kcal and macros), so editing or deleting a food never
/// rewrites history.
///
/// The local index covers `(user_id, logged_date)` without the
/// `where deleted_at is null` predicate of the Postgres index; SQLite simply
/// filters the few soft deleted rows out.
@DataClassName('Entry')
@TableIndex(name: 'entries_user_date_idx', columns: {#userId, #loggedDate})
class Entries extends Table {
  TextColumn get id => text()();

  TextColumn get userId => text()();

  TextColumn get foodType => textEnum<FoodType>()();

  /// `null` when the entry was created from a free-text / AI candidate.
  TextColumn get foodId => text().nullable()();

  TextColumn get nameSnapshot => text()();

  RealColumn get kcal => real()();

  RealColumn get protein => real().withDefault(const Constant(0))();

  RealColumn get carb => real().withDefault(const Constant(0))();

  RealColumn get fat => real().withDefault(const Constant(0))();

  RealColumn get qtyG => real()();

  TextColumn get portionLabel => text().nullable()();

  TextColumn get meal => textEnum<Meal>()();

  /// `date`, stored as `yyyy-MM-dd`.
  TextColumn get loggedDate => text()();

  TextColumn get source => textEnum<EntrySource>()();

  RealColumn get aiConfidence => real().nullable()();

  DateTimeColumn get clientCreatedAt => dateTime().nullable()();

  DateTimeColumn get createdAt => dateTime().clientDefault(nowUtc)();

  DateTimeColumn get updatedAt => dateTime().clientDefault(nowUtc)();

  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
    'CHECK (food_type IN (\'global\', \'user\'))',
    'CHECK (meal IN (\'breakfast\', \'lunch\', \'dinner\', \'snack\'))',
    'CHECK (source IN (\'manual\', \'barcode\', \'ai\'))',
    'CHECK (qty_g > 0)',
  ];
}

/// Body weight, at most one row per user and day (`public.weight_logs`).
@DataClassName('WeightLog')
@TableIndex(name: 'weight_user_date_idx', columns: {#userId, #loggedDate})
class WeightLogs extends Table {
  TextColumn get id => text()();

  TextColumn get userId => text()();

  RealColumn get weightKg => real()();

  /// `date`, stored as `yyyy-MM-dd`.
  TextColumn get loggedDate => text()();

  DateTimeColumn get createdAt => dateTime().clientDefault(nowUtc)();

  DateTimeColumn get updatedAt => dateTime().clientDefault(nowUtc)();

  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<Set<Column<Object>>> get uniqueKeys => [
    {userId, loggedDate},
  ];

  @override
  List<String> get customConstraints => [
    'CHECK (weight_kg BETWEEN 20 AND 400)',
  ];
}

/// Logged physical activities (`public.activities`).
///
/// Each row snapshots the activity name, MET value, duration, body weight and
/// computed burned calories, so later edits to presets or weight never rewrite
/// history.
@DataClassName('Activity')
@TableIndex(name: 'activities_user_date_idx', columns: {#userId, #loggedDate})
class Activities extends Table {
  TextColumn get id => text()();

  TextColumn get userId => text()();

  TextColumn get activityName => text()();

  RealColumn get met => real()();

  IntColumn get durationMin => integer()();

  RealColumn get weightKg => real()();

  IntColumn get kcalBurned => integer()();

  /// `date`, stored as `yyyy-MM-dd`.
  TextColumn get loggedDate => text()();

  DateTimeColumn get createdAt => dateTime().clientDefault(nowUtc)();

  DateTimeColumn get updatedAt => dateTime().clientDefault(nowUtc)();

  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
    'CHECK (met > 0)',
    'CHECK (duration_min BETWEEN 1 AND 1440)',
    'CHECK (weight_kg BETWEEN 20 AND 400)',
    'CHECK (kcal_burned >= 0)',
  ];
}

/// Favorite foods (`public.favorites`). Set semantics, no own id.
@DataClassName('Favorite')
class Favorites extends Table {
  TextColumn get userId => text()();

  TextColumn get foodType => textEnum<FoodType>()();

  TextColumn get foodId => text()();

  DateTimeColumn get createdAt => dateTime().clientDefault(nowUtc)();

  @override
  Set<Column<Object>> get primaryKey => {userId, foodType, foodId};

  @override
  List<String> get customConstraints => [
    'CHECK (food_type IN (\'global\', \'user\'))',
  ];
}

/// Server enforced quota counters (`public.usage_daily`). Read only locally.
@DataClassName('UsageDailyRow')
class UsageDaily extends Table {
  TextColumn get userId => text()();

  TextColumn get feature => text()();

  /// `date`, stored as `yyyy-MM-dd`.
  TextColumn get day => text()();

  IntColumn get count => integer().withDefault(const Constant(0))();

  @override
  Set<Column<Object>> get primaryKey => {userId, feature, day};
}

/// Monetization seam (`public.entitlements`). Written by the server; the app
/// only reads it. `tier` intentionally has no client default so callers have to
/// spell out which tier they mirror.
@DataClassName('Entitlement')
class Entitlements extends Table {
  TextColumn get userId => text()();

  TextColumn get tier => textEnum<EntitlementTier>()();

  DateTimeColumn get expiresAt => dateTime().nullable()();

  TextColumn get provider => text().nullable()();

  DateTimeColumn get createdAt => dateTime().clientDefault(nowUtc)();

  DateTimeColumn get updatedAt => dateTime().clientDefault(nowUtc)();

  @override
  Set<Column<Object>> get primaryKey => {userId};

  @override
  List<String> get customConstraints => ['CHECK (tier IN (\'free\', \'pro\'))'];
}

/// Version of the catalog the local rows were pulled from
/// (`public.catalog_state`, exactly one row with `id = 1`).
@DataClassName('CatalogStateRow')
class CatalogState extends Table {
  IntColumn get id => integer()();

  IntColumn get version => integer().withDefault(const Constant(1))();

  DateTimeColumn get updatedAt => dateTime().clientDefault(nowUtc)();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => ['CHECK (id = 1)'];
}

/// Local only: writes waiting to be pushed (`tech-stack.md` §7.1).
///
/// `id` is a UUIDv7 so ordering by `created_at` has a stable tie breaker.
/// `payload` is the JSON body that will be sent to PostgREST.
@DataClassName('OutboxItem')
@TableIndex(name: 'outbox_created_at_idx', columns: {#createdAt})
class Outbox extends Table {
  TextColumn get id => text()();

  /// Remote table name, e.g. `entries`.
  TextColumn get table_name => text()();

  TextColumn get rowId => text()();

  TextColumn get op => textEnum<OutboxOp>()();

  TextColumn get payload => text().withDefault(const Constant('{}'))();

  DateTimeColumn get createdAt => dateTime().clientDefault(nowUtc)();

  IntColumn get attempts => integer().withDefault(const Constant(0))();

  TextColumn get lastError => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Local only: last `updated_at` pulled per remote table (`tech-stack.md` §7.3).
///
/// `cursor_ts` is kept as the server string it came from, so it can be sent back
/// as `updated_at=gt.<cursor>` without any re-formatting.
@DataClassName('SyncCursor')
class SyncCursors extends Table {
  TextColumn get table_name => text()();

  TextColumn get cursorTs => text()();

  @override
  Set<Column<Object>> get primaryKey => {table_name};
}

/// Local only: small key/value store (catalog version, flags, device id).
@DataClassName('MetaEntry')
class Meta extends Table {
  TextColumn get key => text()();

  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}
