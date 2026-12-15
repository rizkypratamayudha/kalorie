import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kalori/core/auth/auth_providers.dart';
import 'package:kalori/core/auth/auth_repository.dart';
import 'package:kalori/core/sync/sync_controller.dart';
import 'package:kalori/core/sync/sync_providers.dart';
import 'package:kalori/core/sync/sync_state.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:kalori/features/account/delete_account/delete_account_service.dart';
import 'package:kalori/features/account/delete_account/delete_account_tile.dart';
import 'package:material_ui/material_ui.dart';

class _FakeDeleteAccountService implements DeleteAccountService {
  _FakeDeleteAccountService(this.events);

  final List<String> events;
  int calls = 0;
  DeleteAccountResult result = const DeleteAccountSuccess();
  Object? error;
  Completer<DeleteAccountResult>? pending;

  @override
  Future<DeleteAccountResult> deleteAccount() async {
    calls++;
    events.add('deleteAccount');
    final held = pending;
    if (held != null) return held.future;
    final thrown = error;
    if (thrown != null) throw thrown;
    return result;
  }
}

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository(this.events);

  final List<String> events;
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
    events.add('signOut');
  }
}

class _FakeSyncController extends SyncController {
  _FakeSyncController(this.events);

  final List<String> events;

  @override
  SyncState build() => const SyncState();

  @override
  Future<void> clearUserData() async {
    events.add('clearUserData');
  }
}

class _Harness {
  _Harness() {
    service = _FakeDeleteAccountService(events);
    auth = _FakeAuthRepository(events);
    router = GoRouter(
      initialLocation: '/',
      routes: <RouteBase>[
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(
            key: Key('account-test-home'),
            body: SingleChildScrollView(
              padding: EdgeInsets.all(16),
              child: DeleteAccountTile(),
            ),
          ),
        ),
        GoRoute(
          path: '/masuk',
          builder: (context, state) => const Scaffold(
            key: Key('login-route-marker'),
            body: Text('Masuk'),
          ),
        ),
      ],
    );
  }

  final List<String> events = <String>[];
  late final _FakeDeleteAccountService service;
  late final _FakeAuthRepository auth;
  late final GoRouter router;

  Widget build() {
    return ProviderScope(
      overrides: [
        deleteAccountServiceProvider.overrideWithValue(service),
        authRepositoryProvider.overrideWithValue(auth),
        syncControllerProvider.overrideWith(
          () => _FakeSyncController(events),
        ),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: router,
      ),
    );
  }

  void dispose() {
    router.dispose();
  }
}

Future<void> _openDialog(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('delete-account-button')));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('delete-account-dialog')), findsOneWidget);
}

Future<void> _confirm(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('delete-account-confirm')));
  await tester.pump();
}

void main() {
  testWidgets('tile opens dialog and confirm requires typing HAPUS', (
    tester,
  ) async {
    final harness = _Harness();
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('delete-account-button')), findsOneWidget);
    expect(find.text('Hapus akun'), findsOneWidget);

    await _openDialog(tester);
    expect(find.text('Hapus akun?'), findsOneWidget);
    expect(find.textContaining('tidak bisa dibatalkan'), findsOneWidget);
    expect(find.textContaining('Profil dan target kalori'), findsOneWidget);
    expect(find.textContaining('Catatan makanan'), findsOneWidget);
    expect(find.textContaining('Riwayat berat badan'), findsOneWidget);
    expect(find.textContaining('Makanan custom'), findsOneWidget);

    bool confirmEnabled() =>
        tester
            .widget<FilledButton>(
              find.byKey(const Key('delete-account-confirm')),
            )
            .onPressed !=
        null;

    expect(confirmEnabled(), isFalse);

    await tester.enterText(
      find.byKey(const Key('delete-account-input')),
      'HAPUSK',
    );
    await tester.pump();
    expect(confirmEnabled(), isFalse);

    await tester.enterText(
      find.byKey(const Key('delete-account-input')),
      'hapus',
    );
    await tester.pump();
    expect(confirmEnabled(), isFalse);

    await tester.enterText(
      find.byKey(const Key('delete-account-input')),
      'HAPUS',
    );
    await tester.pump();
    expect(confirmEnabled(), isTrue);
  });

  testWidgets('cancel closes the dialog without calling the service', (
    tester,
  ) async {
    final harness = _Harness();
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    await _openDialog(tester);

    await tester.enterText(
      find.byKey(const Key('delete-account-input')),
      'HAPUS',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('delete-account-cancel')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('delete-account-dialog')), findsNothing);
    expect(find.byKey(const Key('account-test-home')), findsOneWidget);
    expect(find.byKey(const Key('login-route-marker')), findsNothing);
    expect(harness.service.calls, 0);
    expect(harness.events, isEmpty);
  });

  testWidgets('success clears local data, signs out and navigates to login', (
    tester,
  ) async {
    final harness = _Harness();
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    await _openDialog(tester);

    await tester.enterText(
      find.byKey(const Key('delete-account-input')),
      'HAPUS',
    );
    await tester.pump();
    await _confirm(tester);
    await tester.pumpAndSettle();

    expect(harness.service.calls, 1);
    expect(harness.events, <String>[
      'deleteAccount',
      'clearUserData',
      'signOut',
    ]);
    expect(harness.auth.signOutCalls, 1);
    expect(find.byKey(const Key('login-route-marker')), findsOneWidget);
    expect(find.byKey(const Key('account-test-home')), findsNothing);
  });

  testWidgets('loading state disables confirm and cancel while deleting', (
    tester,
  ) async {
    final harness = _Harness();
    addTearDown(harness.dispose);
    final pending = Completer<DeleteAccountResult>();
    harness.service.pending = pending;

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    await _openDialog(tester);

    await tester.enterText(
      find.byKey(const Key('delete-account-input')),
      'HAPUS',
    );
    await tester.pump();
    await _confirm(tester);

    expect(find.text('Menghapus…'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const Key('delete-account-confirm')),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('delete-account-cancel')))
          .onPressed,
      isNull,
    );
    expect(
      tester.widget<TextField>(find.byKey(const Key('delete-account-input'))).enabled,
      isFalse,
    );

    pending.complete(const DeleteAccountSuccess());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('login-route-marker')), findsOneWidget);
    expect(harness.events, <String>[
      'deleteAccount',
      'clearUserData',
      'signOut',
    ]);
  });

  testWidgets('service failure shows an error and keeps local data', (
    tester,
  ) async {
    final harness = _Harness();
    addTearDown(harness.dispose);
    harness.service.result = const DeleteAccountFailure(
      'Gagal menghapus akun. Coba lagi.',
    );

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    await _openDialog(tester);

    await tester.enterText(
      find.byKey(const Key('delete-account-input')),
      'HAPUS',
    );
    await tester.pump();
    await _confirm(tester);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('delete-account-error')), findsOneWidget);
    expect(find.text('Gagal menghapus akun. Coba lagi.'), findsOneWidget);
    expect(find.byKey(const Key('delete-account-dialog')), findsOneWidget);
    expect(harness.service.calls, 1);
    expect(harness.events, <String>['deleteAccount']);
    expect(harness.auth.signOutCalls, 0);
    expect(find.byKey(const Key('login-route-marker')), findsNothing);
    expect(find.byKey(const Key('account-test-home')), findsOneWidget);
    expect(find.text('Hapus akun'), findsWidgets);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const Key('delete-account-confirm')),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('unauthorized result surfaces the session message', (
    tester,
  ) async {
    final harness = _Harness();
    addTearDown(harness.dispose);
    harness.service.result = const DeleteAccountUnauthorized();

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    await _openDialog(tester);

    await tester.enterText(
      find.byKey(const Key('delete-account-input')),
      'HAPUS',
    );
    await tester.pump();
    await _confirm(tester);
    await tester.pumpAndSettle();

    expect(find.text(DeleteAccountUnauthorized.message), findsOneWidget);
    expect(harness.events, <String>['deleteAccount']);
    expect(find.byKey(const Key('account-test-home')), findsOneWidget);
  });

  testWidgets('unexpected service exception is caught and reported', (
    tester,
  ) async {
    final harness = _Harness();
    addTearDown(harness.dispose);
    harness.service.error = StateError('boom');

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    await _openDialog(tester);

    await tester.enterText(
      find.byKey(const Key('delete-account-input')),
      'HAPUS',
    );
    await tester.pump();
    await _confirm(tester);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text(DeleteAccountFailure.defaultMessage), findsOneWidget);
    expect(harness.events, <String>['deleteAccount']);
    expect(harness.auth.signOutCalls, 0);
  });
}
