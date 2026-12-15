import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/sync/sync_writer.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:kalori/features/foods/food_providers.dart';
import 'package:kalori/features/foods/presentation/custom_food_page.dart';
import 'package:kalori/features/foods/presentation/food_search_page.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';

const String foodsTestUserId = '00000000-0000-4000-8000-0000000000aa';
const String riceId = 'food-rice';
const String chickenId = 'food-chicken';
const String userFoodId = 'food-user-1';

/// Catalog used by the foods tests:
/// * Nasi putih (TKPI): 130 kkal/100 g, P 2,7, K 28,2, L 0,3; 1 centong = 100 g.
/// * Ayam goreng (TKPI): 300 kkal/100 g.
Future<void> seedCatalog(AppDatabase db) {
  return db.foodDao.upsertGlobalFoods([
    FoodsGlobalCompanion.insert(
      id: riceId,
      name: 'Nasi putih',
      kcal_100g: 130,
      protein_100g: const Value(2.7),
      carb_100g: const Value(28.2),
      fat_100g: const Value(0.3),
      servings: const Value('[{"label":"centong","grams":100}]'),
      source: FoodSource.tkpi,
    ),
    FoodsGlobalCompanion.insert(
      id: chickenId,
      name: 'Ayam goreng',
      kcal_100g: 300,
      protein_100g: const Value(25),
      carb_100g: const Value(0),
      fat_100g: const Value(20),
      source: FoodSource.tkpi,
    ),
  ]);
}

Future<FoodUser> seedUserFood(
  AppDatabase db, {
  String id = userFoodId,
  String userId = foodsTestUserId,
  String name = 'Nasi uduk rumahan',
  double kcal100g = 180,
  String servings = '[]',
}) {
  return db.foodDao.upsertUserFood(
    FoodsUserCompanion.insert(
      id: id,
      userId: userId,
      name: name,
      kcal_100g: kcal100g,
      protein_100g: const Value(4),
      carb_100g: const Value(30),
      fat_100g: const Value(5),
      servings: Value(servings),
    ),
  );
}

/// Search page hosted on a minimal router with the custom-food route.
class SearchHarness {
  SearchHarness({this.userId = foodsTestUserId}) {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  }

  final String? userId;
  late final AppDatabase db;
  int syncTriggers = 0;
  GoRouter? _router;

  SyncWriter get writer => SyncWriter(db);

  Widget build({Meal? meal, DateTime? date, DateTime Function()? clock}) {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => FoodSearchPage(
            initialMeal: meal,
            initialDate: date,
            clock: clock,
          ),
        ),
        GoRoute(
          path: '/catat/custom',
          builder: (context, state) {
            final params = state.uri.queryParameters;
            return CustomFoodPage(
              foodId: params['id'],
              initialName: params['name'],
              initialBarcode: params['barcode'],
              initialKcal: params['kcal'],
              initialProtein: params['protein'],
              initialCarb: params['carb'],
              initialFat: params['fat'],
              initialFiber: params['fiber'],
            );
          },
        ),
      ],
    );
    _router = router;

    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(userId),
        postWriteSyncTriggerProvider.overrideWithValue(() => syncTriggers++),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: router,
        locale: const Locale('id', 'ID'),
        supportedLocales: const [Locale('id', 'ID')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
      ),
    );
  }

  Future<void> dispose() async {
    _router?.dispose();
    await db.close();
  }
}

/// Custom food page pushed on top of a host page so `pop` returns to the host.
class CustomFoodHarness {
  CustomFoodHarness({this.userId = foodsTestUserId}) {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  }

  final String? userId;
  late final AppDatabase db;
  int syncTriggers = 0;
  GoRouter? _router;

  Widget build() {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(userId),
        postWriteSyncTriggerProvider.overrideWithValue(() => syncTriggers++),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                key: const Key('open-custom'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const CustomFoodPage(),
                  ),
                ),
                child: const Text('Buka'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Opens `/catat/custom` through a router that parses the same query
  /// parameters as the app router, starting at [location].
  Widget buildAt(String location) {
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(
            key: Key('custom-food-host'),
            body: Center(child: Text('Host')),
          ),
        ),
        GoRoute(
          path: '/catat/custom',
          builder: (context, state) {
            final params = state.uri.queryParameters;
            return CustomFoodPage(
              foodId: params['id'],
              initialName: params['name'],
              initialBarcode: params['barcode'],
              initialKcal: params['kcal'],
              initialProtein: params['protein'],
              initialCarb: params['carb'],
              initialFat: params['fat'],
              initialFiber: params['fiber'],
            );
          },
        ),
      ],
    );
    _router = router;
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(userId),
        postWriteSyncTriggerProvider.overrideWithValue(() => syncTriggers++),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: router,
        locale: const Locale('id', 'ID'),
        supportedLocales: const [Locale('id', 'ID')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
      ),
    );
  }

  /// Pushes a location on the router created by [buildAt].
  void push(String location) {
    _router?.push(location);
  }

  Future<void> dispose() async {
    _router?.dispose();
    await db.close();
  }
}

Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Enters [text] in the search field and lets the 200 ms debounce fire.
Future<void> searchFor(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const Key('food-search-field')), text);
  await tester.pump(const Duration(milliseconds: 250));
  await tester.pumpAndSettle();
}

void useTallSurface(WidgetTester tester, {double height = 1800}) {
  tester.view.physicalSize = Size(800, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}
