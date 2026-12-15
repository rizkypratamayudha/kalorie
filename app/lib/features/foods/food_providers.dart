import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/app_database.dart';
import '../../core/db/db_providers.dart';
import '../onboarding/onboarding_providers.dart';
import 'food_groups.dart';
import 'food_models.dart';
import 'food_repository.dart';

/// Family key for [foodSearchProvider]: a query string plus the active group
/// chip. Value equality lets Riverpod cache each (query, group) pair.
class FoodSearchQuery {
  const FoodSearchQuery({required this.query, this.group = FoodGroup.all});

  final String query;
  final FoodGroup group;

  @override
  bool operator ==(Object other) {
    return other is FoodSearchQuery &&
        other.query == query &&
        other.group == group;
  }

  @override
  int get hashCode => Object.hash(query, group);
}

/// Local read repository for foods, favorites and recent entries.
final foodRepositoryProvider = Provider<FoodRepository>((ref) {
  return FoodRepository(ref.watch(appDatabaseProvider));
});

/// Fires the post-write sync without blocking the UI.
///
/// Defaults to the same behaviour as [onboardingSyncTriggerProvider]:
/// refreshes the pending count and calls `syncNow()`, fire-and-forget, so a
/// failure stays in the sync controller state. Widget tests override this
/// provider with a no-op so they never construct the Supabase-backed engine.
final postWriteSyncTriggerProvider = Provider<void Function()>((ref) {
  return ref.watch(onboardingSyncTriggerProvider);
});

/// Emits a new revision number whenever any of [tables] changes (local write
/// or sync pull).
///
/// Uses Drift's `tableUpdates()` (a plain broadcast stream) instead of cached
/// `select(...).watch()` query streams: those schedule a timer when their last
/// listener detaches, which deadlocks widget tests that dispose the container
/// and close the database in fake async. Distinct integers are emitted so
/// Riverpod's `AsyncData` equality sees every update.
Stream<int> _tableChanges(
  Ref ref,
  List<ResultSetImplementation<dynamic, dynamic>> Function(AppDatabase db)
  tables,
) {
  final db = ref.watch(appDatabaseProvider);
  var revision = 0;
  return db
      .tableUpdates(TableUpdateQuery.onAllTables(tables(db)))
      .map((_) => ++revision);
}

final _foodTableUpdatesProvider = StreamProvider.autoDispose<int>((ref) {
  return _tableChanges(
    ref,
    (db) => <ResultSetImplementation<dynamic, dynamic>>[
      db.foodsGlobal,
      db.foodsUser,
    ],
  );
});

final _favoriteKeyUpdatesProvider = StreamProvider.autoDispose<int>((ref) {
  return _tableChanges(
    ref,
    (db) => <ResultSetImplementation<dynamic, dynamic>>[db.favorites],
  );
});

final _favoriteFoodUpdatesProvider = StreamProvider.autoDispose<int>((ref) {
  return _tableChanges(
    ref,
    (db) => <ResultSetImplementation<dynamic, dynamic>>[
      db.favorites,
      db.foodsGlobal,
      db.foodsUser,
    ],
  );
});

final _recentFoodUpdatesProvider = StreamProvider.autoDispose<int>((ref) {
  return _tableChanges(
    ref,
    (db) => <ResultSetImplementation<dynamic, dynamic>>[
      db.entries,
      db.foodsGlobal,
      db.foodsUser,
    ],
  );
});

/// Debounced search results for [query] over `foods_global` + `foods_user`,
/// optionally narrowed to a category [FoodGroup].
final foodSearchProvider = FutureProvider.autoDispose
    .family<List<FoodItem>, FoodSearchQuery>((ref, query) async {
      final userId = ref.watch(currentUserIdProvider);
      final trimmed = query.query.trim();
      if (userId == null || trimmed.isEmpty) return const [];

      ref.watch(_foodTableUpdatesProvider);
      return ref
          .watch(foodRepositoryProvider)
          .search(userId: userId, query: trimmed, group: query.group);
    });

/// Alphabetical list of foods in [group] for an empty search query.
final foodGroupFoodsProvider = FutureProvider.autoDispose
    .family<List<FoodItem>, FoodGroup>((ref, group) async {
      final userId = ref.watch(currentUserIdProvider);
      if (userId == null || group.isAll) return const [];

      ref.watch(_foodTableUpdatesProvider);
      return ref
          .watch(foodRepositoryProvider)
          .foodsInGroup(userId: userId, group: group);
    });

/// Set of favorite keys (`global:<id>` / `user:<id>`) of the current user.
final favoriteKeysProvider = FutureProvider.autoDispose<Set<String>>((
  ref,
) async {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) return const <String>{};

  ref.watch(_favoriteKeyUpdatesProvider);
  return ref.watch(foodRepositoryProvider).favoriteKeys(userId);
});

/// Favorites resolved against the current foods.
final favoriteFoodsProvider = FutureProvider.autoDispose<List<FoodItem>>((
  ref,
) async {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) return const <FoodItem>[];

  ref.watch(_favoriteFoodUpdatesProvider);
  return ref.watch(foodRepositoryProvider).favorites(userId);
});

/// Distinct foods from the current user's latest entries.
final recentFoodsProvider = FutureProvider.autoDispose<List<FoodItem>>((
  ref,
) async {
  final userId = ref.watch(currentUserIdProvider);
  if (userId == null) return const <FoodItem>[];

  ref.watch(_recentFoodUpdatesProvider);
  return ref.watch(foodRepositoryProvider).recentFoods(userId);
});
