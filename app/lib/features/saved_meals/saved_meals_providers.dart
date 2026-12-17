import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/db/app_database.dart';
import '../../core/db/db_providers.dart';
import '../../core/db/enums.dart';
import '../../core/sync/sync_providers.dart';
import '../../core/sync/sync_writer.dart';
import '../onboarding/onboarding_providers.dart';
import '../water/water_providers.dart';
import 'saved_meals.dart';

const int maxSavedMeals = 30;

/// User-scoped meta key storing the user's saved meal presets (cleared on
/// sign-out via the `user:` prefix in `clearLocalUserData`).
String savedMealsMetaKey(String userId) => 'user:$userId:saved_meals';

/// Reactive list of the signed-in user's saved meal presets, newest first.
final savedMealsProvider = FutureProvider.autoDispose<List<SavedMeal>>((
  ref,
) async {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) return const <SavedMeal>[];

  ref.watch(metaTableUpdatesProvider);
  final db = ref.watch(appDatabaseProvider);
  final raw = await db.syncDao.getMeta(savedMealsMetaKey(userId));
  return decodeSavedMeals(raw);
});

/// Local persistence and 1-tap logging for [SavedMeal] presets.
class SavedMealsRepository {
  const SavedMealsRepository(this._db, this._writer);

  static const Uuid _uuid = Uuid();

  final AppDatabase _db;
  final SyncWriter _writer;

  Future<SavedMeal> saveFromEntries({
    required String userId,
    required String name,
    required List<Entry> entries,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Saved meal name cannot be empty.');
    }
    final items = <SavedMealItem>[
      for (final entry in entries)
        if (entry.qtyG > 0) SavedMealItem.fromEntry(entry),
    ];
    if (items.isEmpty) {
      throw ArgumentError('Saved meal requires at least one entry.');
    }

    final existing = decodeSavedMeals(
      await _db.syncDao.getMeta(savedMealsMetaKey(userId)),
    );
    final created = SavedMeal(
      id: _uuid.v4(),
      name: trimmed,
      items: items,
      createdAt: DateTime.now().toUtc(),
    );
    final next = <SavedMeal>[
      created,
      ...existing.take(maxSavedMeals - 1),
    ];
    await _db.syncDao.setMeta(
      savedMealsMetaKey(userId),
      encodeSavedMeals(next),
    );
    return created;
  }

  Future<void> deleteMeal({
    required String userId,
    required String mealId,
  }) async {
    final existing = decodeSavedMeals(
      await _db.syncDao.getMeta(savedMealsMetaKey(userId)),
    );
    final next = [
      for (final meal in existing)
        if (meal.id != mealId) meal,
    ];
    await _db.syncDao.setMeta(
      savedMealsMetaKey(userId),
      encodeSavedMeals(next),
    );
  }

  /// Logs every item in [savedMeal] into [meal] on [loggedDate] via
  /// [SyncWriter.addEntry], returning the created entries so callers can
  /// support batch Undo.
  Future<List<Entry>> logSavedMeal({
    required String userId,
    required SavedMeal savedMeal,
    required Meal meal,
    required DateTime loggedDate,
  }) async {
    final created = <Entry>[];
    for (final item in savedMeal.items) {
      if (item.qtyG <= 0) continue;
      final factor = 100 / item.qtyG;
      final entry = await _writer.addEntry(
        userId: userId,
        name: item.name,
        kcal100g: item.kcal * factor,
        protein100g: item.protein * factor,
        carb100g: item.carb * factor,
        fat100g: item.fat * factor,
        qtyG: item.qtyG,
        meal: meal,
        loggedDate: loggedDate,
        foodType: item.foodType,
        foodId: item.foodId,
        portionLabel: item.portionLabel,
        source: EntrySource.manual,
      );
      created.add(entry);
    }
    return created;
  }
}

final savedMealsRepositoryProvider = Provider<SavedMealsRepository>((ref) {
  return SavedMealsRepository(
    ref.watch(appDatabaseProvider),
    ref.watch(syncWriterProvider),
  );
});
