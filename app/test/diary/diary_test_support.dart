import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/db_dates.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/sync/sync_writer.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:kalori/features/diary/presentation/home_page.dart';
import 'package:kalori/features/foods/food_format.dart';
import 'package:kalori/features/foods/food_providers.dart';
import 'package:kalori/features/foods/presentation/custom_food_page.dart';
import 'package:kalori/features/foods/presentation/food_search_page.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';

const String testUserId = '00000000-0000-4000-8000-0000000000aa';
const String riceId = 'food-rice';
const String chickenId = 'food-chicken';

Future<void> seedProfile(
  AppDatabase db, {
  String userId = testUserId,
  int targetKcal = 2000,
  int proteinG = 100,
  int carbG = 250,
  int fatG = 60,
}) {
  return db.profileDao.upsertProfile(
    ProfilesCompanion.insert(
      id: userId,
      sex: Sex.female,
      birthDate: '1998-01-01',
      heightCm: 160,
      activityLevel: ActivityLevel.light,
      goalType: GoalType.maintain,
      targetKcal: targetKcal,
      proteinG: proteinG,
      carbG: carbG,
      fatG: fatG,
    ),
  );
}

/// Test foods with round per-100 g values:
/// * Nasi putih: 100 kkal, P 2 g, K 20 g, L 0 g; 1 centong = 100 g.
/// * Ayam goreng: 200 kkal, P 10 g, K 0 g, L 5 g; no servings.
Future<void> seedFoods(AppDatabase db) {
  return db.foodDao.upsertGlobalFoods([
    FoodsGlobalCompanion.insert(
      id: riceId,
      name: 'Nasi putih',
      kcal_100g: 100,
      protein_100g: const Value(2),
      carb_100g: const Value(20),
      fat_100g: const Value(0),
      servings: const Value('[{"label":"centong","grams":100}]'),
      source: FoodSource.tkpi,
    ),
    FoodsGlobalCompanion.insert(
      id: chickenId,
      name: 'Ayam goreng',
      kcal_100g: 200,
      protein_100g: const Value(10),
      carb_100g: const Value(0),
      fat_100g: const Value(5),
      servings: const Value('[]'),
      source: FoodSource.tkpi,
    ),
  ]);
}

/// Wraps [home] in the same MaterialApp localization setup as the real app so
/// `id_ID` number and date formatting behaves identically.
Widget wrapTestApp(Widget home) {
  return MaterialApp(
    theme: AppTheme.light,
    locale: const Locale('id', 'ID'),
    supportedLocales: const [Locale('id', 'ID')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: home,
  );
}

Widget wrapTestRouter(GoRouter router) {
  return MaterialApp.router(
    theme: AppTheme.light,
    routerConfig: router,
    locale: const Locale('id', 'ID'),
    supportedLocales: const [Locale('id', 'ID')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
  );
}

/// Minimal router with the dashboard and both logging routes.
GoRouter buildDiaryRouter() {
  return GoRouter(
    routes: [
      GoRoute(path: '/', builder: (context, state) => const HomePage()),
      GoRoute(
        path: '/catat/cari',
        builder: (context, state) {
          final params = state.uri.queryParameters;
          DateTime? date;
          final rawDate = params['date'];
          if (rawDate != null) {
            try {
              date = parseDayKey(rawDate);
            } on FormatException {
              date = null;
            }
          }
          return FoodSearchPage(
            initialMeal: mealFromQuery(params['meal']),
            initialDate: date,
          );
        },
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
}

class DiaryHarness {
  DiaryHarness({this.userId = testUserId}) {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    writer = SyncWriter(db);
  }

  final String? userId;
  late final AppDatabase db;
  late final SyncWriter writer;
  int syncTriggers = 0;
  final List<GoRouter> _routers = [];

  Widget buildHome() {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(userId),
        postWriteSyncTriggerProvider.overrideWithValue(() => syncTriggers++),
      ],
      child: wrapTestApp(const HomePage()),
    );
  }

  Widget buildHomeWithRouter() {
    final router = buildDiaryRouter();
    _routers.add(router);
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(userId),
        postWriteSyncTriggerProvider.overrideWithValue(() => syncTriggers++),
      ],
      child: wrapTestRouter(router),
    );
  }

  Future<void> dispose() async {
    for (final router in _routers) {
      router.dispose();
    }
    await db.close();
  }
}

Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Makes the test viewport tall enough to build every meal section of the
/// dashboard `ListView` without scrolling.
void useTallSurface(WidgetTester tester, {double height = 1800}) {
  tester.view.physicalSize = Size(800, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}
