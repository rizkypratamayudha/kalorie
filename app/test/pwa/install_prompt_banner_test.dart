import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/app/app.dart';
import 'package:kalori/core/auth/auth_providers.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/pwa/install_prompt_banner.dart';
import 'package:kalori/core/pwa/install_service.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeInstallService extends InstallService {
  _FakeInstallService({
    this.canInstall = false,
    this.isIOS = false,
    this.isStandalone = false,
    this.outcome = InstallPromptOutcome.accepted,
    this.clearOnPrompt = false,
  });

  @override
  bool canInstall;

  @override
  bool isIOS;

  @override
  bool isStandalone;

  InstallPromptOutcome outcome;
  bool clearOnPrompt;
  int promptCalls = 0;

  void update({bool? canInstall, bool? isIOS, bool? isStandalone}) {
    if (canInstall != null) this.canInstall = canInstall;
    if (isIOS != null) this.isIOS = isIOS;
    if (isStandalone != null) this.isStandalone = isStandalone;
    notifyListeners();
  }

  @override
  Future<InstallPromptOutcome> promptInstall() async {
    promptCalls++;
    if (clearOnPrompt) {
      // Mirrors WebInstallService clearing `_promptEvent` before awaiting.
      canInstall = false;
      notifyListeners();
    }
    return outcome;
  }
}

Widget _wrapBanner({
  required InstallService service,
  AppDatabase? db,
  ThemeData? theme,
}) {
  return ProviderScope(
    overrides: [
      installServiceProvider.overrideWithValue(service),
      if (db != null) appDatabaseProvider.overrideWithValue(db),
    ],
    child: MaterialApp(
      theme: theme ?? AppTheme.light,
      locale: const Locale('id', 'ID'),
      supportedLocales: const [Locale('id', 'ID')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: InstallPromptBanner(),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  test('dismiss persists in meta and loadFromDb restores it', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);

    expect(container.read(installBannerDismissedProvider), isFalse);
    await container.read(installBannerDismissedProvider.notifier).dismiss();
    expect(container.read(installBannerDismissedProvider), isTrue);
    expect(await db.syncDao.getMeta(installBannerDismissedMetaKey), '1');

    final restored = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    addTearDown(restored.dispose);
    await restored.read(installBannerDismissedProvider.notifier).loadFromDb();
    expect(restored.read(installBannerDismissedProvider), isTrue);
  });

  testWidgets('hidden when unavailable or standalone', (tester) async {
    final unavailable = _FakeInstallService();
    addTearDown(unavailable.dispose);
    await tester.pumpWidget(_wrapBanner(service: unavailable));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('install-prompt-banner')), findsNothing);

    final standalone = _FakeInstallService(
      canInstall: true,
      isIOS: true,
      isStandalone: true,
    );
    addTearDown(standalone.dispose);
    await tester.pumpWidget(_wrapBanner(service: standalone));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('install-prompt-banner')), findsNothing);
  });

  testWidgets(
    'shows banner when installable and snackbar survives prompt clearing',
    (tester) async {
      final service = _FakeInstallService(
        canInstall: true,
        clearOnPrompt: true,
      );
      addTearDown(service.dispose);

      await tester.pumpWidget(_wrapBanner(service: service));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('install-prompt-banner')), findsOneWidget);
      expect(find.text('Pasang aplikasi?'), findsOneWidget);
      expect(find.text('Aplikasi Kaloriku'), findsOneWidget);
      expect(find.text('Pasang'), findsOneWidget);

      await tester.tap(find.byKey(const Key('install-prompt-banner-button')));
      await tester.pumpAndSettle();

      expect(service.promptCalls, 1);
      expect(find.byKey(const Key('install-prompt-banner')), findsNothing);
      expect(
        find.text('Kaloriku siap dipasang di layar utama.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('dismissed native prompt does not show accepted snackbar', (
    tester,
  ) async {
    final service = _FakeInstallService(
      canInstall: true,
      outcome: InstallPromptOutcome.dismissed,
      clearOnPrompt: true,
    );
    addTearDown(service.dispose);

    await tester.pumpWidget(_wrapBanner(service: service));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('install-prompt-banner-button')));
    await tester.pumpAndSettle();

    expect(service.promptCalls, 1);
    expect(find.byKey(const Key('install-prompt-banner')), findsNothing);
    expect(find.text('Kaloriku siap dipasang di layar utama.'), findsNothing);
  });

  testWidgets('iOS opens shared manual instructions sheet and closes cleanly', (
    tester,
  ) async {
    final service = _FakeInstallService(isIOS: true);
    addTearDown(service.dispose);

    await tester.pumpWidget(_wrapBanner(service: service));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('install-prompt-banner')), findsOneWidget);
    await tester.tap(find.byKey(const Key('install-prompt-banner-button')));
    await tester.pumpAndSettle();

    expect(service.promptCalls, 0);
    expect(find.byKey(const Key('ios-install-sheet')), findsOneWidget);

    await tester.tap(find.byKey(const Key('ios-install-sheet-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ios-install-sheet')), findsNothing);
  });

  testWidgets('close button hides banner and persists dismissal', (
    tester,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final service = _FakeInstallService(canInstall: true);
    addTearDown(() async {
      service.dispose();
      await db.close();
    });

    await tester.pumpWidget(_wrapBanner(service: service, db: db));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('install-prompt-banner')), findsOneWidget);

    await tester.tap(find.byKey(const Key('install-prompt-banner-dismiss')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('install-prompt-banner')), findsNothing);
    expect(await db.syncDao.getMeta(installBannerDismissedMetaKey), '1');
  });

  testWidgets('renders cleanly at 360px width in light and dark themes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final service = _FakeInstallService(canInstall: true);
    addTearDown(service.dispose);

    await tester.pumpWidget(_wrapBanner(service: service, theme: AppTheme.light));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('install-prompt-banner')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(_wrapBanner(service: service, theme: AppTheme.dark));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('install-prompt-banner')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AppShell shows banner on Hari Ini and hides it on Akun', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final service = _FakeInstallService(canInstall: true);
    final sessions = ValueNotifier<Session?>(null);
    addTearDown(() {
      service.dispose();
      sessions.dispose();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authGuardEnabledProvider.overrideWithValue(false),
          sessionNotifierProvider.overrideWithValue(sessions),
          installServiceProvider.overrideWithValue(service),
        ],
        child: const KaloriApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('home-page')), findsOneWidget);
    expect(find.byKey(const Key('install-prompt-banner')), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('app-shell-nav-account')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('install-prompt-banner')), findsNothing);

    await tester.tap(find.byKey(const Key('app-shell-nav-home')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('install-prompt-banner')), findsOneWidget);
  });

  testWidgets('AppShell desktop renders banner without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final service = _FakeInstallService(canInstall: true);
    final sessions = ValueNotifier<Session?>(null);
    addTearDown(() {
      service.dispose();
      sessions.dispose();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authGuardEnabledProvider.overrideWithValue(false),
          sessionNotifierProvider.overrideWithValue(sessions),
          installServiceProvider.overrideWithValue(service),
        ],
        child: const KaloriApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('app-shell-rail')), findsOneWidget);
    expect(find.byKey(const Key('install-prompt-banner')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
