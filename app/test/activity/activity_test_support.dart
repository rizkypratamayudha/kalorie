import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/db_dates.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/sync/sync_writer.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:kalori/features/activity/presentation/activity_page.dart';
import 'package:kalori/features/foods/food_providers.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';

const String activityTestUserId = '00000000-0000-4000-8000-0000000000cc';

class ActivityHarness {
  ActivityHarness({this.userId = activityTestUserId}) {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    writer = SyncWriter(db);
  }

  final String? userId;
  late final AppDatabase db;
  late final SyncWriter writer;
  int syncTriggers = 0;

  Future<void> seedProfile({
    Sex sex = Sex.male,
    String birthDate = '1990-01-01',
    int heightCm = 170,
    ActivityLevel activityLevel = ActivityLevel.light,
  }) {
    return db.profileDao.upsertProfile(
      ProfilesCompanion.insert(
        id: activityTestUserId,
        sex: sex,
        birthDate: birthDate,
        heightCm: heightCm,
        activityLevel: activityLevel,
        goalType: GoalType.maintain,
        targetKcal: 2000,
        proteinG: 100,
        carbG: 250,
        fatG: 60,
      ),
    );
  }

  Future<void> seedWeight({DateTime? date, double kg = 70}) {
    return db.weightDao.upsertWeight(
      userId: activityTestUserId,
      loggedDate: date ?? dayOnly(DateTime.now()),
      weightKg: kg,
    );
  }

  Future<Activity> addActivity({
    String name = 'Jalan santai',
    double met = 3.0,
    int durationMin = 30,
    double weightKg = 70,
    DateTime? date,
  }) {
    return writer.addActivity(
      userId: activityTestUserId,
      activityName: name,
      met: met,
      durationMin: durationMin,
      weightKg: weightKg,
      loggedDate: date ?? dayOnly(DateTime.now()),
    );
  }

  Widget buildActivity() {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(userId),
        postWriteSyncTriggerProvider.overrideWithValue(() => syncTriggers++),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('id', 'ID'),
        supportedLocales: const [Locale('id', 'ID')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const ActivityPage(),
      ),
    );
  }

  Future<void> dispose() async {
    await db.close();
  }
}

void useTallActivitySurface(WidgetTester tester, {double height = 1700}) {
  tester.view.physicalSize = Size(800, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}
