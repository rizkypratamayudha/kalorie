import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/auth/auth_providers.dart';
import 'package:kalori/core/auth/auth_repository.dart';
import 'package:kalori/features/auth/presentation/login_page.dart';
import 'package:material_ui/material_ui.dart';

class _FakeAuthRepository implements AuthRepository {
  int signInCalls = 0;
  int googleCalls = 0;
  int resetCalls = 0;
  String? lastResetEmail;
  AuthFailure? failure;
  AuthFailure? resetFailure;

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    signInCalls++;
    final error = failure;
    if (error != null) {
      throw error;
    }
  }

  @override
  Future<SignUpResult> signUp({
    required String email,
    required String password,
  }) async {
    return const SignUpResult(needsEmailConfirmation: false);
  }

  @override
  Future<void> signInWithGoogle() async {
    googleCalls++;
    final error = failure;
    if (error != null) {
      throw error;
    }
  }

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {
    resetCalls++;
    lastResetEmail = email;
    final error = resetFailure;
    if (error != null) {
      throw error;
    }
  }

  @override
  Future<void> updatePassword({required String password}) async {}

  @override
  Future<void> signOut() async {}
}

Widget _buildPage(
  _FakeAuthRepository repository, {
  bool googleEnabled = false,
}) {
  return ProviderScope(
    overrides: [
      authRepositoryProvider.overrideWithValue(repository),
      googleOAuthEnabledProvider.overrideWithValue(googleEnabled),
    ],
    child: const MaterialApp(home: LoginPage()),
  );
}

Future<void> _submit(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('login-submit')));
  await tester.tap(find.byKey(const Key('login-submit')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('signs in with email and password', (tester) async {
    final repository = _FakeAuthRepository();
    await tester.pumpWidget(_buildPage(repository));

    await tester.enterText(
      find.byKey(const Key('login-email')),
      'rina@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('login-password')),
      'rahasia123',
    );
    await _submit(tester);

    expect(repository.signInCalls, 1);
    expect(find.text('Email atau password salah.'), findsNothing);
  });

  testWidgets('shows the repository error message', (tester) async {
    final repository = _FakeAuthRepository()
      ..failure = const AuthFailure('Email atau password salah.');
    await tester.pumpWidget(_buildPage(repository));

    await tester.enterText(
      find.byKey(const Key('login-email')),
      'rina@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('login-password')),
      'salah123',
    );
    await _submit(tester);

    expect(find.text('Email atau password salah.'), findsOneWidget);
  });

  testWidgets('rejects invalid email before calling the repository', (
    tester,
  ) async {
    final repository = _FakeAuthRepository();
    await tester.pumpWidget(_buildPage(repository));

    await tester.enterText(
      find.byKey(const Key('login-email')),
      'bukan-email',
    );
    await tester.enterText(
      find.byKey(const Key('login-password')),
      'rahasia123',
    );
    await _submit(tester);

    expect(find.text('Format email tidak valid.'), findsOneWidget);
    expect(repository.signInCalls, 0);
  });

  testWidgets('sends a password reset link from the forgot password dialog', (
    tester,
  ) async {
    final repository = _FakeAuthRepository();
    await tester.pumpWidget(_buildPage(repository));

    await tester.enterText(
      find.byKey(const Key('login-email')),
      'rina@example.com',
    );
    await tester.tap(find.byKey(const Key('login-forgot-password')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('forgot-email')), findsOneWidget);
    await tester.tap(find.byKey(const Key('forgot-submit')));
    await tester.pumpAndSettle();

    expect(repository.resetCalls, 1);
    expect(repository.lastResetEmail, 'rina@example.com');
    expect(
      find.text(
        'Link reset password sudah dikirim ke rina@example.com. '
        'Cek kotak masukmu.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('validates email inside the forgot password dialog', (
    tester,
  ) async {
    final repository = _FakeAuthRepository();
    await tester.pumpWidget(_buildPage(repository));

    await tester.tap(find.byKey(const Key('login-forgot-password')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('forgot-email')), 'salah');
    await tester.tap(find.byKey(const Key('forgot-submit')));
    await tester.pumpAndSettle();

    expect(find.text('Format email tidak valid.'), findsOneWidget);
    expect(repository.resetCalls, 0);
  });

  testWidgets('shows a reset failure inside the dialog', (tester) async {
    final repository = _FakeAuthRepository()
      ..resetFailure = const AuthFailure(
        'Terlalu banyak percobaan. Tunggu sebentar.',
      );
    await tester.pumpWidget(_buildPage(repository));

    await tester.tap(find.byKey(const Key('login-forgot-password')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('forgot-email')),
      'rina@example.com',
    );
    await tester.tap(find.byKey(const Key('forgot-submit')));
    await tester.pumpAndSettle();

    expect(
      find.text('Terlalu banyak percobaan. Tunggu sebentar.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('forgot-email')), findsOneWidget);
  });

  testWidgets('cancels the forgot password dialog without sending', (
    tester,
  ) async {
    final repository = _FakeAuthRepository();
    await tester.pumpWidget(_buildPage(repository));

    await tester.tap(find.byKey(const Key('login-forgot-password')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('forgot-cancel')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('forgot-email')), findsNothing);
    expect(repository.resetCalls, 0);
  });

  testWidgets('hides the Google button until OAuth is enabled', (
    tester,
  ) async {
    final repository = _FakeAuthRepository();
    await tester.pumpWidget(_buildPage(repository));
    expect(find.byKey(const Key('login-google')), findsNothing);

    await tester.pumpWidget(_buildPage(repository, googleEnabled: true));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-google')), findsOneWidget);

    await tester.tap(find.byKey(const Key('login-google')));
    await tester.pumpAndSettle();
    expect(repository.googleCalls, 1);
  });
}
