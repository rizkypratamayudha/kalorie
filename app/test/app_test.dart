import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/app/app.dart';
import 'package:kalori/core/auth/auth_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Widget _buildApp({required bool guardEnabled}) {
  return ProviderScope(
    overrides: [
      authGuardEnabledProvider.overrideWithValue(guardEnabled),
      sessionNotifierProvider.overrideWithValue(ValueNotifier<Session?>(null)),
    ],
    child: const KaloriApp(),
  );
}

void main() {
  testWidgets('shows the diary as the initial tab', (tester) async {
    await tester.pumpWidget(_buildApp(guardEnabled: false));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('home-page')), findsOneWidget);
    expect(find.text('Hari Ini'), findsOneWidget);
  });

  testWidgets('navigates to the history tab', (tester) async {
    await tester.pumpWidget(_buildApp(guardEnabled: false));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Riwayat'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('history-page')), findsOneWidget);
  });

  testWidgets('redirects signed-out users to the login page', (tester) async {
    await tester.pumpWidget(_buildApp(guardEnabled: true));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('login-page')), findsOneWidget);
  });
}
