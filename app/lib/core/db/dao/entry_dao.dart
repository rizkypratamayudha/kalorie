import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../app_database.dart';
import '../db_dates.dart';
import '../enums.dart';
import '../tables.dart';

part 'entry_dao.g.dart';

/// Aggregated nutrition of every live entry of one day.
class DailyTotals {
  const DailyTotals({
    required this.kcal,
    required this.protein,
    required this.carb,
    required this.fat,
    required this.entryCount,
  });

  static const DailyTotals empty = DailyTotals(
    kcal: 0,
    protein: 0,
    carb: 0,
    fat: 0,
    entryCount: 0,
  );

  final double kcal;
  final double protein;
  final double carb;
  final double fat;
  final int entryCount;

  @override
  bool operator ==(Object other) {
    return other is DailyTotals &&
        other.kcal == kcal &&
        other.protein == protein &&
        other.carb == carb &&
        other.fat == fat &&
        other.entryCount == entryCount;
  }

  @override
  int get hashCode => Object.hash(kcal, protein, carb, fat, entryCount);

  @override
  String toString() =>
      'DailyTotals(kcal: $kcal, protein: $protein, carb: $carb, fat: $fat, '
      'entries: $entryCount)';
}

/// The diary: writing entries, reading a day and computing its totals.
@DriftAccessor(tables: [Entries])
class EntryDao extends DatabaseAccessor<AppDatabase> with _$EntryDaoMixin {
  EntryDao(super.db);

  static const Uuid _uuid = Uuid();

  /// Stores a fully prepared entry, generating a UUIDv7 when none is given.
  Future<Entry> insertEntry(EntriesCompanion entry) async {
    final stored = entry.id.present
        ? entry
        : entry.copyWith(id: Value(_uuid.v7()));
    final id = stored.id.value;

    await into(entries).insert(stored);

    final query = select(entries)..where((row) => row.id.equals(id));
    return query.getSingle();
  }

  /// Logs [qtyG] grams of a food and stores the nutrition snapshot.
  ///
  /// [kcal100g], [protein100g], [carb100g] and [fat100g] are per 100 grams, as
  /// in `foods_global` / `foods_user`. The entry keeps the resulting absolute
  /// values so later edits to the food never rewrite the diary.
  Future<Entry> addEntry({
    required String userId,
    required String name,
    required double kcal100g,
    required double qtyG,
    required Meal meal,
    required DateTime loggedDate,
    double protein100g = 0,
    double carb100g = 0,
    double fat100g = 0,
    FoodType foodType = FoodType.global,
    String? foodId,
    String? portionLabel,
    EntrySource source = EntrySource.manual,
    double? aiConfidence,
    String? id,
    DateTime? clientCreatedAt,
  }) {
    final factor = qtyG / 100;

    return insertEntry(
      EntriesCompanion.insert(
        id: id ?? _uuid.v7(),
        userId: userId,
        foodType: foodType,
        foodId: Value(foodId),
        nameSnapshot: name,
        kcal: kcal100g * factor,
        protein: Value(protein100g * factor),
        carb: Value(carb100g * factor),
        fat: Value(fat100g * factor),
        qtyG: qtyG,
        portionLabel: Value(portionLabel),
        meal: meal,
        loggedDate: dayKey(loggedDate),
        source: source,
        aiConfidence: Value(aiConfidence),
        clientCreatedAt: Value(clientCreatedAt ?? DateTime.now().toUtc()),
      ),
    );
  }

  /// Live (not soft deleted) entries of [loggedDate], oldest first.
  Future<List<Entry>> entriesForDate(String userId, DateTime loggedDate) {
    final key = dayKey(loggedDate);
    return (select(entries)
          ..where(
            (row) =>
                row.userId.equals(userId) &
                row.loggedDate.equals(key) &
                row.deletedAt.isNull(),
          )
          ..orderBy([
            (row) => OrderingTerm.asc(row.createdAt),
            (row) => OrderingTerm.asc(row.id),
          ]))
        .get();
  }

  /// Most recent live entry of [userId] for a food identified by
  /// [foodType] + [foodId], or `null` when that food was never logged.
  Future<Entry?> latestEntryForFood({
    required String userId,
    required FoodType foodType,
    required String foodId,
  }) {
    return (select(entries)
          ..where(
            (row) =>
                row.userId.equals(userId) &
                row.foodType.equalsValue(foodType) &
                row.foodId.equals(foodId) &
                row.deletedAt.isNull(),
          )
          ..orderBy([
            (row) => OrderingTerm.desc(row.createdAt),
            (row) => OrderingTerm.desc(row.id),
          ])
          ..limit(1))
        .getSingleOrNull();
  }

  /// Live entries between [from] and [to] (both inclusive), ordered by day.
  Future<List<Entry>> entriesInRange({
    required String userId,
    required DateTime from,
    required DateTime to,
  }) {
    return (select(entries)
          ..where(
            (row) =>
                row.userId.equals(userId) &
                row.loggedDate.isBetweenValues(dayKey(from), dayKey(to)) &
                row.deletedAt.isNull(),
          )
          ..orderBy([
            (row) => OrderingTerm.asc(row.loggedDate),
            (row) => OrderingTerm.asc(row.createdAt),
            (row) => OrderingTerm.asc(row.id),
          ]))
        .get();
  }

  /// Sum of kcal and macros over the live entries of [loggedDate].
  Future<DailyTotals> dailyTotals(String userId, DateTime loggedDate) async {
    final kcal = entries.kcal.sum();
    final protein = entries.protein.sum();
    final carb = entries.carb.sum();
    final fat = entries.fat.sum();
    final count = entries.id.count();

    final query = selectOnly(entries)
      ..addColumns([kcal, protein, carb, fat, count])
      ..where(
        entries.userId.equals(userId) &
            entries.loggedDate.equals(dayKey(loggedDate)) &
            entries.deletedAt.isNull(),
      );

    final row = await query.getSingle();
    return DailyTotals(
      kcal: row.read(kcal) ?? 0,
      protein: row.read(protein) ?? 0,
      carb: row.read(carb) ?? 0,
      fat: row.read(fat) ?? 0,
      entryCount: row.read(count) ?? 0,
    );
  }

  /// Soft deletes [id]. Returns `false` when it was already deleted or unknown.
  Future<bool> softDeleteEntry(String id) async {
    final now = DateTime.now().toUtc();
    final affected =
        await (update(
          entries,
        )..where((row) => row.id.equals(id) & row.deletedAt.isNull())).write(
          EntriesCompanion(deletedAt: Value(now), updatedAt: Value(now)),
        );
    return affected > 0;
  }
}
