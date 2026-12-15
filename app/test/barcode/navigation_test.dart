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
import 'package:kalori/features/ai_photo/ai_photo_providers.dart';
import 'package:kalori/features/ai_photo/presentation/ai_photo_page.dart';
import 'package:kalori/features/barcode/barcode_providers.dart';
import 'package:kalori/features/barcode/presentation/barcode_scan_page.dart';
import 'package:kalori/features/foods/food_providers.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../ai_photo/ai_photo_test_support.dart' as ai;
import '../diary/diary_test_support.dart';
import 'barcode_test_support.dart' as bc;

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

class _NavigationHarness {
  _NavigationHarness({Session? session}) {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    sessions = ValueNotifier<Session?>(session);
    container = ProviderContainer(
      overrides: [
        authGuardEnabledProvider.overrideWithValue(true),
        sessionNotifierProvider.overrideWithValue(sessions),
        appDatabaseProvider.overrideWithValue(db),
        onboardingSyncTriggerProvider.overrideWithValue(() {}),
        postWriteSyncTriggerProvider.overrideWithValue(() {}),
        barcodeServiceProvider.overrideWithValue(bc.FakeBarcodeService()),
        visionServiceProvider.overrideWithValue(ai.FakeVisionService()),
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

  testWidgets('FAB opens the Catat chooser with all three logging options', (
    tester,
  ) async {
    final harness = _NavigationHarness(session: _fakeSession(testUserId));
    addTearDown(harness.dispose);
    await seedProfile(harness.db, userId: testUserId);
    await seedFoods(harness.db);
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-page')), findsOneWidget);

    await _tap(tester, find.byKey(const Key('app-shell-catat-fab')));
    expect(find.text('Cari makanan'), findsOneWidget);
    expect(find.text('Scan barcode'), findsOneWidget);
    expect(find.text('Foto AI'), findsOneWidget);
    expect(find.byKey(const Key('food-search-page')), findsOneWidget);

    // Choosing search closes the chooser and focuses the search page.
    await _tap(tester, find.byKey(const Key('catat-option-search')));
    expect(find.byKey(const Key('catat-option-scan')), findsNothing);
    expect(find.byKey(const Key('food-search-page')), findsOneWidget);
    await _tap(tester, find.byKey(const Key('food-search-back')));
    expect(find.byKey(const Key('home-page')), findsOneWidget);

    // Choosing scan replaces the chooser route; back returns to the shell.
    await _tap(tester, find.byKey(const Key('app-shell-catat-fab')));
    await _tap(tester, find.byKey(const Key('catat-option-scan')));
    expect(find.byKey(const Key('barcode-page')), findsOneWidget);
    expect(find.text('Scan barcode'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('barcode-back')));
    expect(find.byKey(const Key('home-page')), findsOneWidget);

    // Choosing photo AI replaces the chooser route; back returns to the shell.
    await _tap(tester, find.byKey(const Key('app-shell-catat-fab')));
    await _tap(tester, find.byKey(const Key('catat-option-photo')));
    expect(find.byKey(const Key('ai-photo-page')), findsOneWidget);
    expect(find.text('Foto makanan'), findsOneWidget);
    await _tap(tester, find.byKey(const Key('ai-photo-back')));
    expect(find.byKey(const Key('home-page')), findsOneWidget);
  });

  testWidgets('search app bar actions open scan and photo preserving meal/date', (
    tester,
  ) async {
    final harness = _NavigationHarness(session: _fakeSession(testUserId));
    addTearDown(harness.dispose);
    await seedProfile(harness.db, userId: testUserId);
    await seedFoods(harness.db);
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    final router = harness.container.read(routerProvider);
    unawaited(router.push('/catat/cari?meal=dinner&date=2026-12-10'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('food-search-page')), findsOneWidget);

    await _tap(tester, find.byKey(const Key('food-search-scan')));
    expect(find.byKey(const Key('barcode-page')), findsOneWidget);
    final scanPage = tester.widget<BarcodeScanPage>(
      find.byType(BarcodeScanPage),
    );
    expect(scanPage.initialMeal, Meal.dinner);
    expect(scanPage.initialDate, DateTime(2026, 12, 10));
    await _tap(tester, find.byKey(const Key('barcode-back')));
    expect(find.byKey(const Key('food-search-page')), findsOneWidget);

    await _tap(tester, find.byKey(const Key('food-search-photo')));
    expect(find.byKey(const Key('ai-photo-page')), findsOneWidget);
    final photoPage = tester.widget<AiPhotoPage>(find.byType(AiPhotoPage));
    expect(photoPage.initialMeal, Meal.dinner);
    expect(photoPage.initialDate, DateTime(2026, 12, 10));
    await _tap(tester, find.byKey(const Key('ai-photo-back')));
    expect(find.byKey(const Key('food-search-page')), findsOneWidget);
  });

  testWidgets('scan and photo routes are guarded when signed out', (
    tester,
  ) async {
    final harness = _NavigationHarness();
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-page')), findsOneWidget);

    final router = harness.container.read(routerProvider);
    router.go('/catat/scan');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-page')), findsOneWidget);
    expect(find.byKey(const Key('barcode-page')), findsNothing);

    router.go('/catat/foto');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-page')), findsOneWidget);
    expect(find.byKey(const Key('ai-photo-page')), findsNothing);
  });

  testWidgets('scan and photo routes redirect to onboarding without a profile', (
    tester,
  ) async {
    final harness = _NavigationHarness(session: _fakeSession(testUserId));
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('onboarding-page')), findsOneWidget);

    final router = harness.container.read(routerProvider);
    router.go('/catat/scan');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('onboarding-page')), findsOneWidget);
    expect(find.byKey(const Key('barcode-page')), findsNothing);

    router.go('/catat/foto');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('onboarding-page')), findsOneWidget);
    expect(find.byKey(const Key('ai-photo-page')), findsNothing);
  });
}
