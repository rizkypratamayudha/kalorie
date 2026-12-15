import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/app/app.dart';
import 'package:kalori/core/auth/auth_providers.dart';
import 'package:kalori/core/auth/auth_repository.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/pwa/install_service.dart';
import 'package:kalori/core/sync/sync_controller.dart';
import 'package:kalori/core/sync/sync_providers.dart';
import 'package:kalori/core/sync/sync_state.dart';
import 'package:kalori/features/account/delete_account/delete_account_service.dart';
import 'package:kalori/features/foods/food_providers.dart';
import 'package:kalori/features/legal/legal_content.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'account_test_support.dart';

const Map<String, LegalDocument> _docsById = <String, LegalDocument>{
  'privacy': legalPrivacyDocument,
  'terms': legalTermsDocument,
  'disclaimer': legalDisclaimerDocument,
  'licenses': legalLicensesDocument,
};

class _AvailableInstallService extends InstallService {
  @override
  bool get canInstall => true;

  @override
  bool get isIOS => false;

  @override
  bool get isStandalone => false;

  @override
  Future<InstallPromptOutcome> promptInstall() async {
    return InstallPromptOutcome.accepted;
  }
}

class _FakeDeleteAccountService implements DeleteAccountService {
  int calls = 0;

  @override
  Future<DeleteAccountResult> deleteAccount() async {
    calls++;
    return const DeleteAccountSuccess();
  }
}

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository(this.sessions);

  final ValueNotifier<Session?> sessions;
  int signOutCalls = 0;

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {}

  @override
  Future<SignUpResult> signUp({
    required String email,
    required String password,
  }) async {
    return const SignUpResult(needsEmailConfirmation: false);
  }

  @override
  Future<void> signInWithGoogle() async {}

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {}

  @override
  Future<void> updatePassword({required String password}) async {}

  @override
  Future<void> signOut() async {
    signOutCalls++;
    sessions.value = null;
  }
}

class _FakeSyncController extends SyncController {
  int clearCalls = 0;

  @override
  SyncState build() => const SyncState();

  @override
  Future<void> clearUserData() async {
    clearCalls++;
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

  testWidgets('installable browser shows Aplikasi, Legal and delete sections', (
    tester,
  ) async {
    final install = _AvailableInstallService();
    addTearDown(install.dispose);
    final harness = AccountHarness(
      exporter: FakeDataExporter(),
      installService: install,
    );
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    // Existing content stays.
    expect(find.byKey(const Key('account-page')), findsOneWidget);
    expect(find.text('Data & privasi'), findsOneWidget);
    expect(find.byKey(const Key('account-data-section')), findsOneWidget);
    expect(find.byKey(const Key('export-json-button')), findsOneWidget);
    expect(find.byKey(const Key('export-csv-button')), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Keluar'), findsOneWidget);

    // Aplikasi section with install tile.
    expect(find.text('Aplikasi'), findsOneWidget);
    expect(find.byKey(const Key('account-app-section')), findsOneWidget);
    expect(find.byKey(const Key('install-app-tile')), findsOneWidget);
    expect(find.byKey(const Key('install-app-button')), findsOneWidget);

    // Legal section with all four links.
    expect(find.text('Legal'), findsOneWidget);
    expect(find.byKey(const Key('legal-links')), findsOneWidget);
    for (final id in _docsById.keys) {
      expect(find.byKey(Key('legal-link-$id')), findsOneWidget);
    }
    expect(find.text('Kebijakan Privasi'), findsOneWidget);
    expect(find.text('Ketentuan Layanan'), findsOneWidget);
    expect(find.text('Disclaimer'), findsOneWidget);
    expect(find.text('Lisensi & Atribusi'), findsOneWidget);

    // Delete account tile sits at the bottom, built after Keluar.
    expect(find.byKey(const Key('delete-account-button')), findsOneWidget);
    expect(find.text('Hapus akun'), findsOneWidget);
    final signOutY = tester
        .getTopLeft(find.widgetWithText(FilledButton, 'Keluar'))
        .dy;
    final deleteY = tester
        .getTopLeft(find.byKey(const Key('delete-account-button')))
        .dy;
    expect(deleteY, greaterThan(signOutY));
  });

  testWidgets('unsupported browser hides Aplikasi but keeps Legal and delete', (
    tester,
  ) async {
    final harness = AccountHarness(exporter: FakeDataExporter());
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    expect(find.text('Aplikasi'), findsNothing);
    expect(find.byKey(const Key('account-app-section')), findsNothing);
    expect(find.byKey(const Key('install-app-tile')), findsNothing);
    expect(find.byKey(const Key('legal-links')), findsOneWidget);
    expect(find.byKey(const Key('delete-account-button')), findsOneWidget);
  });

  testWidgets('iOS browser also shows the Aplikasi install entry', (
    tester,
  ) async {
    final install = _IosInstallService();
    addTearDown(install.dispose);
    final harness = AccountHarness(
      exporter: FakeDataExporter(),
      installService: install,
    );
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    expect(find.text('Aplikasi'), findsOneWidget);
    expect(find.byKey(const Key('install-app-tile')), findsOneWidget);
  });

  testWidgets(
    'legal links and delete flow navigate through the real app router',
    (tester) async {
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
      final install = _AvailableInstallService();
      addTearDown(install.dispose);
      final deleteService = _FakeDeleteAccountService();
      final auth = _FakeAuthRepository(sessions);
      final syncController = _FakeSyncController();

      final container = ProviderContainer(
        overrides: [
          sessionNotifierProvider.overrideWithValue(sessions),
          appDatabaseProvider.overrideWithValue(db),
          onboardingSyncTriggerProvider.overrideWithValue(() {}),
          postWriteSyncTriggerProvider.overrideWithValue(() {}),
          installServiceProvider.overrideWithValue(install),
          deleteAccountServiceProvider.overrideWithValue(deleteService),
          authRepositoryProvider.overrideWithValue(auth),
          syncControllerProvider.overrideWith(() => syncController),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const KaloriApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-page')), findsOneWidget);

      await tester.tap(find.byKey(const Key('app-shell-nav-account')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('account-page')), findsOneWidget);

      for (final entry in _docsById.entries) {
        await _tap(tester, find.byKey(Key('legal-link-${entry.key}')));
        expect(find.byKey(Key(entry.value.pageKeyName)), findsOneWidget);
        expect(find.text(entry.value.title), findsWidgets);

        await _tap(tester, find.byKey(const Key('legal-back')));
        expect(find.byKey(const Key('account-page')), findsOneWidget);
      }

      await _tap(tester, find.byKey(const Key('delete-account-button')));
      expect(find.byKey(const Key('delete-account-dialog')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('delete-account-input')),
        'HAPUS',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('delete-account-confirm')));
      await tester.pumpAndSettle();

      expect(deleteService.calls, 1);
      expect(syncController.clearCalls, 1);
      expect(auth.signOutCalls, 1);
      expect(sessions.value, isNull);
      expect(find.byKey(const Key('login-page')), findsOneWidget);
    },
  );
}

class _IosInstallService extends InstallService {
  @override
  bool get canInstall => false;

  @override
  bool get isIOS => true;

  @override
  bool get isStandalone => false;

  @override
  Future<InstallPromptOutcome> promptInstall() async {
    return InstallPromptOutcome.unavailable;
  }
}
