import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/db_dates.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:kalori/features/foods/food_providers.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:kalori/features/weight/presentation/weight_page.dart';
import 'package:material_ui/material_ui.dart';

const String weightTestUserId = '00000000-0000-4000-8000-0000000000bb';

Widget wrapWeightApp(Widget home) {
  return MaterialApp(
    theme: AppTheme.light,
    locale: const Locale('id', 'ID'),
    supportedLocales: const [Locale('id', 'ID')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: home,
  );
}

class WeightHarness {
  WeightHarness({this.userId = weightTestUserId}) {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  }

  final String? userId;
  late final AppDatabase db;
  int syncTriggers = 0;

  Future<WeightLog> seedWeight({
    required DateTime date,
    required double kg,
    String? userIdOverride,
  }) {
    return db.weightDao.upsertWeight(
      userId: userIdOverride ?? weightTestUserId,
      loggedDate: date,
      weightKg: kg,
    );
  }

  Widget buildWeight() {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(userId),
        postWriteSyncTriggerProvider.overrideWithValue(() => syncTriggers++),
      ],
      child: wrapWeightApp(const WeightPage()),
    );
  }

  Future<void> dispose() async {
    await db.close();
  }
}

/// Makes the test viewport tall enough to build every section of the weight
/// `ListView` without scrolling.
void useTallWeightSurface(WidgetTester tester, {double height = 1800}) {
  tester.view.physicalSize = Size(800, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

DateTime weightToday() => dayOnly(DateTime.now());

DateTime weightDaysAgo(DateTime today, int days) =>
    DateTime(today.year, today.month, today.day - days);
