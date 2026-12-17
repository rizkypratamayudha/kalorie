import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/app/app.dart';
import 'package:kalori/core/auth/auth_providers.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/theme/app_tokens.dart';
import 'package:kalori/features/foods/food_providers.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../diary/diary_test_support.dart';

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

class _ShellHarness {
  _ShellHarness() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    sessions = ValueNotifier<Session?>(_fakeSession(_userA));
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

Widget _guardOffApp() {
  return ProviderScope(
    overrides: [
      authGuardEnabledProvider.overrideWithValue(false),
      sessionNotifierProvider.overrideWithValue(ValueNotifier<Session?>(null)),
    ],
    child: const KaloriApp(),
  );
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('Fuel bottom nav renders five slots and the lime add button', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_guardOffApp());
    await tester.pumpAndSettle();

    // Five slots: four text tabs plus the circular center `+`.
    expect(find.text('Hari Ini'), findsOneWidget);
    expect(find.text('Riwayat'), findsOneWidget);
    expect(find.text('Berat'), findsOneWidget);
    expect(find.text('Akun'), findsOneWidget);
    expect(find.byKey(const Key('app-shell-nav-home')), findsOneWidget);
    expect(find.byKey(const Key('app-shell-nav-history')), findsOneWidget);
    expect(find.byKey(const Key('app-shell-nav-weight')), findsOneWidget);
    expect(find.byKey(const Key('app-shell-nav-account')), findsOneWidget);
    expect(find.byKey(const Key('app-shell-catat-fab')), findsOneWidget);

    // No Material NavigationBar / extended FAB left behind.
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('Catat'), findsNothing);

    final fab = find.byKey(const Key('app-shell-catat-fab'));
    expect(tester.getSize(fab), const Size(56, 56));
    final material = tester.widget<Material>(fab);
    expect(material.color, AppPalette.light.primary);
    expect(material.shape, const CircleBorder());
    expect(tester.takeException(), isNull);

    // Tabs are tappable and switch branches.
    await tester.tap(find.text('Riwayat'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('history-page')), findsOneWidget);

    await tester.tap(find.text('Hari Ini'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-page')), findsOneWidget);
  });

  testWidgets('center add button pushes /catat/cari?chooser=1 above shell', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final harness = _ShellHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db, userId: _userA);
    await seedFoods(harness.db);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-page')), findsOneWidget);

    await tester.tap(find.byKey(const Key('app-shell-catat-fab')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('food-search-page')), findsOneWidget);
    // The chooser sheet opens over search and the shell nav is covered.
    expect(find.text('Cari makanan'), findsOneWidget);
    expect(find.byKey(const Key('catat-option-activity')), findsOneWidget);
    expect(find.byKey(const Key('catat-chooser-close')), findsOneWidget);
    expect(find.byKey(const Key('app-shell-catat-fab')), findsNothing);
    expect(find.text('Hari Ini'), findsNothing);

    await tester.tap(find.byKey(const Key('food-search-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-page')), findsOneWidget);
    expect(find.text('Hari Ini'), findsOneWidget);
  });

  testWidgets('desktop width (>= 900px) renders left navigation rail cleanly', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_guardOffApp());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('app-shell-rail')), findsOneWidget);
    expect(find.byKey(const Key('app-shell-catat-fab')), findsOneWidget);
    expect(find.text('Kaloriku'), findsOneWidget);

    await tester.tap(find.byKey(const Key('app-shell-nav-weight')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('weight-page')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
