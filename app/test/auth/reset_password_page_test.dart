import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/auth/auth_providers.dart';
import 'package:kalori/core/auth/auth_repository.dart';
import 'package:kalori/features/auth/presentation/reset_password_page.dart';
import 'package:material_ui/material_ui.dart';

class _FakeAuthRepository implements AuthRepository {
  int updateCalls = 0;
  int signOutCalls = 0;
  String? lastPassword;
  AuthFailure? updateFailure;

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
  Future<void> updatePassword({required String password}) async {
    updateCalls++;
    lastPassword = password;
    final error = updateFailure;
    if (error != null) {
      throw error;
    }
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
  }
}

class _Harness {
  _Harness() {
    notifier = AuthSessionNotifier(null)..setPasswordRecovery(true);
  }

  final repository = _FakeAuthRepository();
  late final AuthSessionNotifier notifier;

  Widget build() {
    return ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(repository),
        sessionNotifierProvider.overrideWithValue(notifier),
      ],
      child: const MaterialApp(home: ResetPasswordPage()),
    );
  }
}

Future<void> _submit(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('reset-password-submit')));
  await tester.tap(find.byKey(const Key('reset-password-submit')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('validates password length and confirmation before saving', (
    tester,
  ) async {
    final harness = _Harness();
    await tester.pumpWidget(harness.build());

    await tester.enterText(
      find.byKey(const Key('reset-password-new')),
      '123',
    );
    await tester.enterText(
      find.byKey(const Key('reset-password-confirm')),
      '123',
    );
    await _submit(tester);

    expect(find.text('Password minimal 6 karakter.'), findsOneWidget);
    expect(harness.repository.updateCalls, 0);

    await tester.enterText(
      find.byKey(const Key('reset-password-new')),
      'rahasia123',
    );
    await tester.enterText(
      find.byKey(const Key('reset-password-confirm')),
      'rahasia124',
    );
    await _submit(tester);

    expect(find.text('Konfirmasi password tidak sama.'), findsOneWidget);
    expect(harness.repository.updateCalls, 0);
  });

  testWidgets('updates the password and clears the recovery flag', (
    tester,
  ) async {
    final harness = _Harness();
    await tester.pumpWidget(harness.build());

    await tester.enterText(
      find.byKey(const Key('reset-password-new')),
      'passwordbaru',
    );
    await tester.enterText(
      find.byKey(const Key('reset-password-confirm')),
      'passwordbaru',
    );
    await _submit(tester);

    expect(harness.repository.updateCalls, 1);
    expect(harness.repository.lastPassword, 'passwordbaru');
    expect(harness.notifier.isPasswordRecovery, isFalse);
  });

  testWidgets('shows update failure and keeps the recovery flag', (
    tester,
  ) async {
    final harness = _Harness();
    harness.repository.updateFailure = const AuthFailure(
      'Sesi tidak valid. Minta link reset baru.',
    );
    await tester.pumpWidget(harness.build());

    await tester.enterText(
      find.byKey(const Key('reset-password-new')),
      'passwordbaru',
    );
    await tester.enterText(
      find.byKey(const Key('reset-password-confirm')),
      'passwordbaru',
    );
    await _submit(tester);

    expect(
      find.text('Sesi tidak valid. Minta link reset baru.'),
      findsOneWidget,
    );
    expect(harness.notifier.isPasswordRecovery, isTrue);
  });

  testWidgets('back button signs out and clears recovery', (tester) async {
    final harness = _Harness();
    await tester.pumpWidget(harness.build());

    await tester.tap(find.byKey(const Key('reset-password-back')));
    await tester.pumpAndSettle();

    expect(harness.repository.signOutCalls, 1);
    expect(harness.notifier.isPasswordRecovery, isFalse);
  });

  testWidgets('auth session notifier notifies listeners on recovery changes', (
    tester,
  ) async {
    final notifier = AuthSessionNotifier(null);
    var notifications = 0;
    notifier.addListener(() => notifications++);

    notifier.setPasswordRecovery(true);
    notifier.setPasswordRecovery(true);
    expect(notifier.isPasswordRecovery, isTrue);
    expect(notifications, 1);

    notifier.value = null;
    expect(notifier.value, isNull);
    notifier.dispose();
  });
}
