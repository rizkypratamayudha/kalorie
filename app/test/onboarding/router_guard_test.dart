import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/app/app.dart';
import 'package:kalori/app/router.dart';
import 'package:kalori/core/auth/auth_providers.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String _userA = '00000000-0000-4000-8000-00000000000a';
const String _userB = '00000000-0000-4000-8000-00000000000b';

Session _fakeSession(String userId) {
  return Session(
    accessToken: 'token-$userId',
    tokenType: 'bearer',
    user: User(
      id: userId,
      appMetadata: const <String, dynamic>{},
      userMetadata: const <String, dynamic>{},
      aud: 'authenticated',
      createdAt: '2026-01-01T00:00:00Z',
    ),
  );
}

Future<void> _insertProfile(AppDatabase db, String userId) async {
  await db.profileDao.upsertProfile(
    ProfilesCompanion.insert(
      id: userId,
      sex: Sex.female,
      birthDate: '1998-01-01',
      heightCm: 160,
      activityLevel: ActivityLevel.light,
      goalType: GoalType.maintain,
      targetKcal: 1800,
      proteinG: 90,
      carbG: 200,
      fatG: 50,
    ),
  );
}

class _DelayedProfileController extends ProfileController {
  _DelayedProfileController(this.completer);

  final Completer<Profile?> completer;

  @override
  Future<Profile?> build() => completer.future;
}

class _AppHarness {
  _AppHarness({Session? session}) {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    sessions = ValueNotifier<Session?>(session);
    container = ProviderContainer(
      overrides: [
        authGuardEnabledProvider.overrideWithValue(true),
        sessionNotifierProvider.overrideWithValue(sessions),
        appDatabaseProvider.overrideWithValue(db),
        onboardingSyncTriggerProvider.overrideWithValue(() {}),
      ],
    );
  }

  late final AppDatabase db;
  late final ValueNotifier<Session?> sessions;
  late final ProviderContainer container;

  Widget build() {
    return UncontrolledProviderScope(
      container: container,
      child: const KaloriApp(),
    );
  }

  Future<void> dispose() async {
    container.dispose();
    sessions.dispose();
    await db.close();
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('guard enabled: signed-in user without a profile goes to onboarding', (
    tester,
  ) async {
    final harness = _AppHarness(session: _fakeSession(_userA));
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('onboarding-page')), findsOneWidget);
    expect(find.byKey(const Key('home-page')), findsNothing);
  });

  testWidgets('guard enabled: signed-in user with a profile stays on home', (
    tester,
  ) async {
    final harness = _AppHarness(session: _fakeSession(_userA));
    addTearDown(harness.dispose);
    await _insertProfile(harness.db, _userA);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('home-page')), findsOneWidget);
    expect(find.byKey(const Key('onboarding-page')), findsNothing);
  });

  testWidgets('guard enabled: signed-out users are sent from onboarding to login', (
    tester,
  ) async {
    final harness = _AppHarness();
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-page')), findsOneWidget);

    harness.container.read(routerProvider).go('/onboarding');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('login-page')), findsOneWidget);
    expect(find.byKey(const Key('onboarding-page')), findsNothing);
  });

  testWidgets(
    'guard enabled: user with a profile is redirected from onboarding and login to home',
    (tester) async {
      final harness = _AppHarness(session: _fakeSession(_userA));
      addTearDown(harness.dispose);
      await _insertProfile(harness.db, _userA);

      await tester.pumpWidget(harness.build());
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-page')), findsOneWidget);

      harness.container.read(routerProvider).go('/onboarding');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-page')), findsOneWidget);
      expect(find.byKey(const Key('onboarding-page')), findsNothing);

      harness.container.read(routerProvider).go('/masuk');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-page')), findsOneWidget);
      expect(find.byKey(const Key('login-page')), findsNothing);
    },
  );

  testWidgets('guard enabled: signed-in user keeps the from target for /masuk', (
    tester,
  ) async {
    final harness = _AppHarness(session: _fakeSession(_userA));
    addTearDown(harness.dispose);
    await _insertProfile(harness.db, _userA);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    harness.container.read(routerProvider).go('/masuk?from=%2Friwayat');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('history-page')), findsOneWidget);
  });

  testWidgets('saving the profile while on onboarding redirects to home', (
    tester,
  ) async {
    final harness = _AppHarness(session: _fakeSession(_userA));
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('onboarding-page')), findsOneWidget);

    await _insertProfile(harness.db, _userA);
    await harness.container.read(profileProvider.notifier).reload();
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('home-page')), findsOneWidget);
    expect(find.byKey(const Key('onboarding-page')), findsNothing);
  });

  testWidgets('while the profile is loading the current location is kept', (
    tester,
  ) async {
    final completer = Completer<Profile?>();
    final harness = _AppHarness(session: _fakeSession(_userA));
    addTearDown(harness.dispose);

    // Rebuild the container with the delayed profile controller.
    final container = ProviderContainer(
      overrides: [
        authGuardEnabledProvider.overrideWithValue(true),
        sessionNotifierProvider.overrideWithValue(harness.sessions),
        appDatabaseProvider.overrideWithValue(harness.db),
        onboardingSyncTriggerProvider.overrideWithValue(() {}),
        profileProvider.overrideWith(() => _DelayedProfileController(completer)),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const KaloriApp()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Still on `/` because the profile is loading.
    expect(find.byKey(const Key('home-page')), findsOneWidget);
    expect(find.byKey(const Key('onboarding-page')), findsNothing);

    completer.complete(null);
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('onboarding-page')), findsOneWidget);
  });

  testWidgets('switching to a user without a profile redirects to onboarding', (
    tester,
  ) async {
    final harness = _AppHarness(session: _fakeSession(_userA));
    addTearDown(harness.dispose);
    await _insertProfile(harness.db, _userA);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-page')), findsOneWidget);

    harness.sessions.value = _fakeSession(_userB);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('onboarding-page')), findsOneWidget);

    harness.sessions.value = _fakeSession(_userA);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-page')), findsOneWidget);
  });

  testWidgets('guard disabled bypasses profile checks entirely', (tester) async {
    final sessions = ValueNotifier<Session?>(_fakeSession(_userA));
    var databaseRead = false;
    final container = ProviderContainer(
      overrides: [
        authGuardEnabledProvider.overrideWithValue(false),
        sessionNotifierProvider.overrideWithValue(sessions),
        appDatabaseProvider.overrideWith((ref) {
          databaseRead = true;
          throw StateError('database must not be read when the guard is off');
        }),
      ],
    );
    addTearDown(() async {
      container.dispose();
      sessions.dispose();
    });

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const KaloriApp()),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('home-page')), findsOneWidget);
    expect(databaseRead, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('completing onboarding in the app saves the profile and lands on home', (
    tester,
  ) async {
    final harness = _AppHarness(session: _fakeSession(_userA));
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('onboarding-page')), findsOneWidget);

    await _tap(tester, find.byKey(const Key('onboarding-sex-male')));
    await _tap(tester, find.byKey(const Key('onboarding-next')));

    await tester.enterText(find.byKey(const Key('onboarding-age')), '30');
    await tester.pump();
    await _tap(tester, find.byKey(const Key('onboarding-next')));

    await tester.enterText(find.byKey(const Key('onboarding-height')), '175');
    await tester.enterText(find.byKey(const Key('onboarding-weight')), '75');
    await tester.pump();
    await _tap(tester, find.byKey(const Key('onboarding-next')));

    await _tap(tester, find.byKey(const Key('onboarding-activity-moderate')));
    await _tap(tester, find.byKey(const Key('onboarding-next')));

    await _tap(tester, find.byKey(const Key('onboarding-goal-maintain')));
    await _tap(tester, find.byKey(const Key('onboarding-next')));
    expect(find.text('Langkah 6 dari 6'), findsOneWidget);

    await _tap(tester, find.byKey(const Key('onboarding-disclaimer-checkbox')));
    await _tap(tester, find.byKey(const Key('onboarding-finish')));

    expect(find.byKey(const Key('home-page')), findsOneWidget);
    expect(find.byKey(const Key('onboarding-page')), findsNothing);

    final profile = await harness.db.profileDao.getProfile(_userA);
    expect(profile, isNotNull);
    expect(profile!.sex, Sex.male);
    expect(profile.activityLevel, ActivityLevel.moderate);
    expect(profile.goalType, GoalType.maintain);
    expect(profile.goalRateKgWeek, isNull);
    expect(profile.targetKcal, 2633);
    expect(
      await harness.db.weightDao.weightForDate(_userA, DateTime.now()),
      isNotNull,
    );
  });
}
