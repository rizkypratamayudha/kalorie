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
import 'package:kalori/features/foods/food_providers.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'diary_test_support.dart';

const String _userA = '00000000-0000-4000-8000-00000000000a';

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
        postWriteSyncTriggerProvider.overrideWithValue(() {}),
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

  testWidgets('FAB opens /catat/cari above the shell and back returns home', (
    tester,
  ) async {
    final harness = _AppHarness(session: _fakeSession(_userA));
    addTearDown(harness.dispose);
    await seedProfile(harness.db, userId: _userA);
    await seedFoods(harness.db);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-page')), findsOneWidget);

    await _tap(tester, find.byKey(const Key('app-shell-catat-fab')));
    expect(find.byKey(const Key('food-search-page')), findsOneWidget);
    expect(find.byKey(const Key('food-search-field')), findsOneWidget);
    // The shell's navigation bar is covered by the root-level route.
    expect(find.text('Hari Ini'), findsNothing);

    await _tap(tester, find.byKey(const Key('food-search-back')));
    expect(find.byKey(const Key('home-page')), findsOneWidget);
    expect(find.byKey(const Key('food-search-page')), findsNothing);
  });

  testWidgets('/catat/custom is reachable with a profile and back works', (
    tester,
  ) async {
    final harness = _AppHarness(session: _fakeSession(_userA));
    addTearDown(harness.dispose);
    await seedProfile(harness.db, userId: _userA);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    final router = harness.container.read(routerProvider);
    unawaited(router.push('/catat/custom'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('custom-food-page')), findsOneWidget);
    expect(find.text('Tambah makanan'), findsOneWidget);

    await _tap(tester, find.byKey(const Key('custom-food-back')));
    expect(find.byKey(const Key('home-page')), findsOneWidget);
    expect(find.byKey(const Key('custom-food-page')), findsNothing);
  });

  testWidgets('/catat/cari parses meal and date query parameters', (
    tester,
  ) async {
    final harness = _AppHarness(session: _fakeSession(_userA));
    addTearDown(harness.dispose);
    await seedProfile(harness.db, userId: _userA);
    await seedFoods(harness.db);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    final router = harness.container.read(routerProvider);
    unawaited(router.push('/catat/cari?meal=dinner&date=2026-12-10'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('food-search-page')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('food-search-field')), 'nasi');
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Nasi putih'));

    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const Key('portion-meal-dinner')))
          .selected,
      isTrue,
    );
    await _tap(tester, find.byKey(const Key('portion-save')));

    final entries = await harness.db.select(harness.db.entries).get();
    expect(entries, hasLength(1));
    expect(entries.single.meal, Meal.dinner);
    expect(entries.single.loggedDate, '2026-12-10');
  });

  testWidgets('logging routes are guarded when signed out', (tester) async {
    final harness = _AppHarness();
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-page')), findsOneWidget);

    final router = harness.container.read(routerProvider);
    router.go('/catat/cari');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-page')), findsOneWidget);
    expect(find.byKey(const Key('food-search-page')), findsNothing);

    router.go('/catat/custom');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-page')), findsOneWidget);
    expect(find.byKey(const Key('custom-food-page')), findsNothing);
  });

  testWidgets('logging routes redirect to onboarding without a profile', (
    tester,
  ) async {
    final harness = _AppHarness(session: _fakeSession(_userA));
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('onboarding-page')), findsOneWidget);

    final router = harness.container.read(routerProvider);
    router.go('/catat/cari');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('onboarding-page')), findsOneWidget);
    expect(find.byKey(const Key('food-search-page')), findsNothing);
  });
}
