import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/auth/auth_providers.dart';
import 'package:kalori/core/auth/auth_repository.dart';
import 'package:kalori/features/auth/presentation/login_page.dart';
import 'package:material_ui/material_ui.dart';

class _FakeAuthRepository implements AuthRepository {
  int signInCalls = 0;
  AuthFailure? failure;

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
  Future<void> signOut() async {}
}

Widget _buildPage(_FakeAuthRepository repository) {
  return ProviderScope(
    overrides: [authRepositoryProvider.overrideWithValue(repository)],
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
}
