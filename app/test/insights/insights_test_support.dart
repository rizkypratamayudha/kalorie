import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/db_dates.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:kalori/features/foods/food_providers.dart';
import 'package:kalori/features/insights/presentation/history_page.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';

const String insightsTestUserId = '00000000-0000-4000-8000-0000000000aa';

Widget wrapInsightsApp(Widget home) {
  return MaterialApp(
    theme: AppTheme.light,
    locale: const Locale('id', 'ID'),
    supportedLocales: const [Locale('id', 'ID')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: home,
  );
}

class InsightsHarness {
  InsightsHarness({this.userId = insightsTestUserId}) {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  }

  final String? userId;
  late final AppDatabase db;
  int syncTriggers = 0;
  final List<GoRouter> _routers = [];

  Future<void> seedProfile({
    int targetKcal = 2000,
    int proteinG = 100,
    int carbG = 250,
    int fatG = 60,
  }) {
    return db.profileDao.upsertProfile(
      ProfilesCompanion.insert(
        id: insightsTestUserId,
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

  /// Logs [qtyG] = 100 g so per-100 g values equal the entry totals.
  Future<Entry> addEntry({
    required DateTime date,
    required double kcal,
    double protein = 0,
    double carb = 0,
    double fat = 0,
    String name = 'Nasi putih',
    Meal meal = Meal.breakfast,
    String? userIdOverride,
  }) {
    return db.entryDao.addEntry(
      userId: userIdOverride ?? insightsTestUserId,
      name: name,
      kcal100g: kcal,
      protein100g: protein,
      carb100g: carb,
      fat100g: fat,
      qtyG: 100,
      meal: meal,
      loggedDate: date,
    );
  }

  Widget buildHistory() {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(userId),
        postWriteSyncTriggerProvider.overrideWithValue(() => syncTriggers++),
      ],
      child: wrapInsightsApp(const HistoryPage()),
    );
  }

  Widget buildHistoryWithRouter() {
    final router = GoRouter(
      initialLocation: '/riwayat',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(
            body: Center(child: Text('home-marker')),
          ),
        ),
        GoRoute(
          path: '/riwayat',
          builder: (context, state) => const HistoryPage(),
        ),
      ],
    );
    _routers.add(router);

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
    for (final router in _routers) {
      router.dispose();
    }
    await db.close();
  }
}

/// Makes the test viewport tall enough to build every section of the Riwayat
/// `ListView` without scrolling.
void useTallInsightsSurface(WidgetTester tester, {double height = 1800}) {
  tester.view.physicalSize = Size(800, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

DateTime insightsToday() => dayOnly(DateTime.now());

DateTime daysAgo(DateTime today, int days) =>
    DateTime(today.year, today.month, today.day - days);
