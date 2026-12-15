import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/app/app.dart';
import 'package:kalori/core/auth/auth_providers.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/theme/theme_mode_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../account/account_test_support.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  test('maps stored theme values to ThemeMode and back', () {
    expect(parseThemeMode(null), ThemeMode.system);
    expect(parseThemeMode('system'), ThemeMode.system);
    expect(parseThemeMode('light'), ThemeMode.light);
    expect(parseThemeMode('dark'), ThemeMode.dark);
    expect(parseThemeMode('unknown'), ThemeMode.system);

    expect(themeModeToStorage(ThemeMode.system), 'system');
    expect(themeModeToStorage(ThemeMode.light), 'light');
    expect(themeModeToStorage(ThemeMode.dark), 'dark');
  });

  test('setMode persists in meta and loadFromDb restores it', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);

    expect(container.read(themeModeProvider), ThemeMode.system);
    await container.read(themeModeProvider.notifier).setMode(ThemeMode.dark);
    expect(container.read(themeModeProvider), ThemeMode.dark);
    expect(await db.syncDao.getMeta(themeModeMetaKey), 'dark');

    final restored = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    addTearDown(restored.dispose);
    await restored.read(themeModeProvider.notifier).loadFromDb();
    expect(restored.read(themeModeProvider), ThemeMode.dark);
  });

  testWidgets('KaloriApp follows the selected theme mode', (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final sessions = ValueNotifier<Session?>(null);
    final container = ProviderContainer(
      overrides: [
        authGuardEnabledProvider.overrideWithValue(false),
        sessionNotifierProvider.overrideWithValue(sessions),
        appDatabaseProvider.overrideWithValue(db),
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

    MaterialApp app() =>
        tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app().themeMode, ThemeMode.system);

    await container.read(themeModeProvider.notifier).setMode(ThemeMode.dark);
    await tester.pumpAndSettle();
    expect(app().themeMode, ThemeMode.dark);

    await container.read(themeModeProvider.notifier).setMode(ThemeMode.light);
    await tester.pumpAndSettle();
    expect(app().themeMode, ThemeMode.light);
  });

  testWidgets('Akun theme switch toggles dark mode and can return to system', (
    tester,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final harness = AccountHarness(db: db);
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    final switchFinder = find.byKey(const Key('theme-mode-switch'));
    expect(switchFinder, findsOneWidget);
    expect(find.byKey(const Key('theme-mode-system')), findsNothing);

    await tester.ensureVisible(switchFinder);
    await tester.tap(switchFinder);
    await tester.pumpAndSettle();
    expect(await db.syncDao.getMeta(themeModeMetaKey), 'dark');

    await tester.ensureVisible(find.byKey(const Key('theme-mode-system')));
    await tester.tap(find.byKey(const Key('theme-mode-system')));
    await tester.pumpAndSettle();
    expect(await db.syncDao.getMeta(themeModeMetaKey), 'system');
    expect(find.byKey(const Key('theme-mode-system')), findsNothing);
  });
}
