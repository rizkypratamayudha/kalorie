import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kalori/app/app.dart';
import 'package:kalori/app/router.dart';
import 'package:kalori/core/auth/auth_providers.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/nutrition/nutrition.dart';
import 'package:kalori/core/pwa/install_service.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:kalori/features/account/presentation/edit_profile_page.dart';
import 'package:kalori/features/foods/food_providers.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:kalori/features/onboarding/presentation/onboarding_copy.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'account_test_support.dart';

const String _userId = '00000000-0000-4000-8000-0000000000ee';
final DateTime _fixedNow = DateTime(2026, 12, 15, 9, 30);

class _EditProfileHarness {
  _EditProfileHarness() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(_userId),
        onboardingSyncTriggerProvider.overrideWithValue(() => syncTriggers++),
      ],
    );
  }

  late final AppDatabase db;
  late final ProviderContainer container;
  int syncTriggers = 0;
  GoRouter? _router;

  Future<Profile> seedProfile({
    GoalType goalType = GoalType.lose,
    double? goalRateKgWeek = 0.5,
    DateTime? createdAt,
    int targetKcal = 1900,
  }) {
    return db.profileDao.upsertProfile(
      ProfilesCompanion.insert(
        id: _userId,
        sex: Sex.female,
        birthDate: '1998-01-01',
        heightCm: 160,
        activityLevel: ActivityLevel.light,
        goalType: goalType,
        goalRateKgWeek: Value(goalRateKgWeek),
        targetKcal: targetKcal,
        proteinG: 96,
        carbG: 200,
        fatG: 55,
        createdAt: createdAt == null ? const Value.absent() : Value(createdAt),
      ),
    );
  }

  Widget build() {
    final router = GoRouter(
      initialLocation: '/akun',
      routes: [
        GoRoute(
          path: '/akun',
          builder: (context, state) => Scaffold(
            key: const Key('akun-host'),
            body: Center(
              child: Builder(
                builder: (context) => ElevatedButton(
                  key: const Key('open-edit-profile'),
                  onPressed: () => context.push('/akun/profil'),
                  child: const Text('Ubah profil'),
                ),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/akun/profil',
          builder: (context, state) => EditProfilePage(clock: () => _fixedNow),
        ),
      ],
    );
    _router = router;

    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: router,
        locale: const Locale('id', 'ID'),
        supportedLocales: const [Locale('id', 'ID')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
      ),
    );
  }

  Future<void> openEditor(WidgetTester tester) async {
    await tester.pumpWidget(build());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('open-edit-profile')));
    await tester.pumpAndSettle();
  }

  Future<void> dispose() async {
    _router?.dispose();
    container.dispose();
    await db.close();
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

String _fieldText(WidgetTester tester, Key key) {
  return tester.widget<TextField>(find.byKey(key)).controller!.text;
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets(
    'prefills from profile and latest weight, recalculates, saves maintain profile only',
    (tester) async {
      final harness = _EditProfileHarness();
      addTearDown(harness.dispose);
      final seeded = await harness.seedProfile(
        createdAt: DateTime.utc(2026, 1, 1, 8),
      );
      await harness.db.weightDao.upsertWeight(
        userId: _userId,
        loggedDate: DateTime(2026, 12, 10),
        weightKg: 70,
      );
      await harness.db.weightDao.upsertWeight(
        userId: _userId,
        loggedDate: DateTime(2026, 12, 12),
        weightKg: 75.5,
      );

      await harness.openEditor(tester);
      expect(find.byKey(const Key('onboarding-page')), findsOneWidget);
      expect(find.text('Ubah profil'), findsWidgets);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('onboarding-step-label')))
            .data,
        'Langkah 1 dari 6',
      );

      // Sex is prefilled as female, so next moves straight to the age step.
      await _tap(tester, find.byKey(const Key('onboarding-next')));
      expect(_fieldText(tester, const Key('onboarding-age')), '28');
      await _tap(tester, find.byKey(const Key('onboarding-next')));

      expect(_fieldText(tester, const Key('onboarding-height')), '160');
      expect(_fieldText(tester, const Key('onboarding-weight')), '75,5');
      await _tap(tester, find.byKey(const Key('onboarding-next')));

      // Activity and goal are prefilled; go back to goal step and pick maintain.
      await _tap(tester, find.byKey(const Key('onboarding-next')));
      await _tap(tester, find.byKey(const Key('onboarding-goal-maintain')));
      await _tap(tester, find.byKey(const Key('onboarding-next')));

      final expected = calculateNutrition(
        const NutritionInput(
          sex: Sex.female,
          age: 28,
          heightCm: 160,
          weightKg: 75.5,
          activityLevel: ActivityLevel.light,
          goalType: GoalType.maintain,
        ),
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('onboarding-result-kcal')))
            .data,
        formatKcal(expected.targetKcal),
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('onboarding-result-weekly')))
            .data,
        'menjaga berat badan',
      );
      final weightNote = find.byKey(const Key('edit-profile-weight-note'));
      expect(weightNote, findsOneWidget);
      expect(tester.widget<Text>(weightNote).data, contains('75,5 kg'));

      await _tap(
        tester,
        find.byKey(const Key('onboarding-disclaimer-checkbox')),
      );
      await _tap(tester, find.byKey(const Key('onboarding-finish')));

      // Returned to /akun.
      expect(find.byKey(const Key('akun-host')), findsOneWidget);
      expect(find.byKey(const Key('onboarding-page')), findsNothing);

      final profile = (await harness.db.profileDao.getProfile(_userId))!;
      expect(profile.sex, Sex.female);
      expect(profile.birthDate, '1998-12-15');
      expect(profile.heightCm, 160);
      expect(profile.activityLevel, ActivityLevel.light);
      expect(profile.goalType, GoalType.maintain);
      expect(profile.goalRateKgWeek, isNull);
      expect(profile.targetKcal, expected.targetKcal);
      expect(profile.proteinG, expected.proteinG);
      expect(profile.carbG, expected.carbG);
      expect(profile.fatG, expected.fatG);
      expect(profile.createdAt, seeded.createdAt);

      // No new weight log was created.
      expect(
        await harness.db.select(harness.db.weightLogs).get(),
        hasLength(2),
      );
      expect(
        await harness.db.weightDao.weightForDate(_userId, _fixedNow),
        isNull,
      );

      // Profile update went through the outbox; no weight rows.
      final outbox = await harness.db.select(harness.db.outbox).get();
      expect(outbox, hasLength(1));
      expect(outbox.single.table_name, 'profiles');
      expect(outbox.single.op, OutboxOp.update);
      expect(outbox.single.payload, contains('"goal_rate_kg_week":null'));
      expect(harness.syncTriggers, 1);

      // profileProvider was refreshed with the saved targets.
      final published = harness.container.read(profileProvider).value;
      expect(published, isNotNull);
      expect(published!.targetKcal, expected.targetKcal);
      expect(published.goalType, GoalType.maintain);
      expect(published.goalRateKgWeek, isNull);
    },
  );

  testWidgets('cancel leaves without saving and without sync', (tester) async {
    final harness = _EditProfileHarness();
    addTearDown(harness.dispose);
    await harness.seedProfile(targetKcal: 1900);

    await harness.openEditor(tester);
    await _tap(tester, find.byKey(const Key('onboarding-next')));
    expect(_fieldText(tester, const Key('onboarding-age')), '28');

    await _tap(tester, find.byKey(const Key('edit-profile-cancel')));

    expect(find.byKey(const Key('akun-host')), findsOneWidget);
    expect(find.byKey(const Key('onboarding-page')), findsNothing);
    final profile = (await harness.db.profileDao.getProfile(_userId))!;
    expect(profile.goalType, GoalType.lose);
    expect(profile.goalRateKgWeek, 0.5);
    expect(profile.targetKcal, 1900);
    expect(await harness.db.select(harness.db.outbox).get(), isEmpty);
    expect(harness.syncTriggers, 0);
  });

  testWidgets('falls back to 60 kg when there is no weight log', (
    tester,
  ) async {
    final harness = _EditProfileHarness();
    addTearDown(harness.dispose);
    await harness.seedProfile();

    await harness.openEditor(tester);
    await _tap(tester, find.byKey(const Key('onboarding-next')));
    await _tap(tester, find.byKey(const Key('onboarding-next')));
    expect(_fieldText(tester, const Key('onboarding-weight')), '60');
    await _tap(tester, find.byKey(const Key('onboarding-next')));
    await _tap(tester, find.byKey(const Key('onboarding-next')));
    await _tap(tester, find.byKey(const Key('onboarding-next')));

    expect(
      tester
          .widget<Text>(find.byKey(const Key('edit-profile-weight-note')))
          .data,
      contains('60 kg'),
    );
  });

  testWidgets('Akun edit-profile-button opens the guarded /akun/profil route', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await db.profileDao.upsertProfile(
      ProfilesCompanion.insert(
        id: accountTestUserId,
        sex: Sex.female,
        birthDate: '1998-01-01',
        heightCm: 160,
        activityLevel: ActivityLevel.light,
        goalType: GoalType.maintain,
        targetKcal: 2000,
        proteinG: 100,
        carbG: 250,
        fatG: 60,
      ),
    );

    final sessions = ValueNotifier<Session?>(fakeAccountSession());
    addTearDown(sessions.dispose);
    final container = ProviderContainer(
      overrides: [
        authGuardEnabledProvider.overrideWithValue(true),
        sessionNotifierProvider.overrideWithValue(sessions),
        appDatabaseProvider.overrideWithValue(db),
        onboardingSyncTriggerProvider.overrideWithValue(() {}),
        postWriteSyncTriggerProvider.overrideWithValue(() {}),
        installServiceProvider.overrideWithValue(_NoInstallService()),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const KaloriApp()),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-page')), findsOneWidget);

    await _tap(tester, find.byKey(const Key('app-shell-nav-account')));
    expect(find.byKey(const Key('account-page')), findsOneWidget);
    await _tap(tester, find.byKey(const Key('edit-profile-button')));

    expect(find.byKey(const Key('onboarding-page')), findsOneWidget);
    expect(find.text('Ubah profil'), findsWidgets);
  });

  testWidgets('/akun/profil is guarded for signed-out users', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final sessions = ValueNotifier<Session?>(null);
    addTearDown(sessions.dispose);
    final container = ProviderContainer(
      overrides: [
        authGuardEnabledProvider.overrideWithValue(true),
        sessionNotifierProvider.overrideWithValue(sessions),
        appDatabaseProvider.overrideWithValue(db),
        onboardingSyncTriggerProvider.overrideWithValue(() {}),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const KaloriApp()),
    );
    await tester.pumpAndSettle();

    container.read(routerProvider).go('/akun/profil');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-page')), findsOneWidget);
    expect(find.byKey(const Key('onboarding-page')), findsNothing);
  });
}

class _NoInstallService extends InstallService {
  @override
  bool get canInstall => false;

  @override
  bool get isIOS => false;

  @override
  bool get isStandalone => false;

  @override
  Future<InstallPromptOutcome> promptInstall() async {
    return InstallPromptOutcome.unavailable;
  }
}
