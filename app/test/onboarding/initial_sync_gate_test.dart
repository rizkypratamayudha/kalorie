import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/app/app.dart';
import 'package:kalori/core/auth/auth_providers.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/sync/initial_sync_gate.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String _userId = '00000000-0000-4000-8000-00000000000a';

Session _fakeSession() {
  return Session(
    accessToken: 'token',
    tokenType: 'bearer',
    user: User(
      id: _userId,
      appMetadata: const <String, dynamic>{},
      userMetadata: const <String, dynamic>{},
      aud: 'authenticated',
      createdAt: '2026-01-01T00:00:00Z',
    ),
  );
}

Future<void> _insertProfile(AppDatabase db) {
  return db.profileDao.upsertProfile(
    ProfilesCompanion.insert(
      id: _userId,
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

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  test('gate defaults to ready and can be toggled', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(
      container.read(initialSyncGateProvider),
      InitialSyncGateStatus.ready,
    );
    container.read(initialSyncGateProvider.notifier).start();
    expect(
      container.read(initialSyncGateProvider),
      InitialSyncGateStatus.checking,
    );
    container.read(initialSyncGateProvider.notifier).finish();
    expect(
      container.read(initialSyncGateProvider),
      InitialSyncGateStatus.ready,
    );
  });

  testWidgets(
    'fresh device waits for the initial sync instead of bouncing to onboarding',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final sessions = ValueNotifier<Session?>(_fakeSession());
      final container = ProviderContainer(
        overrides: [
          authGuardEnabledProvider.overrideWithValue(true),
          sessionNotifierProvider.overrideWithValue(sessions),
          appDatabaseProvider.overrideWithValue(db),
          onboardingSyncTriggerProvider.overrideWithValue(() {}),
        ],
      );
      addTearDown(() async {
        container.dispose();
        sessions.dispose();
        await db.close();
      });

      container.read(initialSyncGateProvider.notifier).start();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const KaloriApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('onboarding-page')), findsNothing);
      expect(find.byKey(const Key('home-page')), findsOneWidget);

      // The initial sync pulls the remote profile into the local database.
      await _insertProfile(db);
      container.read(initialSyncGateProvider.notifier).finish();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('onboarding-page')), findsNothing);
      expect(find.byKey(const Key('home-page')), findsOneWidget);
      expect(find.text('Sisa 1.800 kkal hari ini'), findsOneWidget);
    },
  );

  testWidgets(
    'after a completed sync with no profile the guard still opens onboarding',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final sessions = ValueNotifier<Session?>(_fakeSession());
      final container = ProviderContainer(
        overrides: [
          authGuardEnabledProvider.overrideWithValue(true),
          sessionNotifierProvider.overrideWithValue(sessions),
          appDatabaseProvider.overrideWithValue(db),
          onboardingSyncTriggerProvider.overrideWithValue(() {}),
        ],
      );
      addTearDown(() async {
        container.dispose();
        sessions.dispose();
        await db.close();
      });

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const KaloriApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('onboarding-page')), findsOneWidget);
    },
  );
}
