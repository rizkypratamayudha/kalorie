import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import '../supabase/supabase_providers.dart';
import 'auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return SupabaseAuthRepository(ref.watch(supabaseClientProvider));
});

/// Whether the Google sign-in button is shown (enabled by build define once the
/// Google provider is configured in Supabase).
final googleOAuthEnabledProvider = Provider<bool>((ref) {
  return AppConfig.googleOAuthEnabled;
});

/// Session notifier that also tracks whether the current session came from a
/// password-recovery link, so the router can show the reset-password screen
/// before any other route.
class AuthSessionNotifier extends ValueNotifier<Session?> {
  AuthSessionNotifier(super.value);

  bool _isPasswordRecovery = false;

  bool get isPasswordRecovery => _isPasswordRecovery;

  void setPasswordRecovery(bool value) {
    if (_isPasswordRecovery == value) {
      return;
    }
    _isPasswordRecovery = value;
    notifyListeners();
  }
}

/// Session source of truth for the router and account UI.
final sessionNotifierProvider = Provider<ValueNotifier<Session?>>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final notifier = AuthSessionNotifier(client.auth.currentSession);

  final subscription = client.auth.onAuthStateChange.listen((state) {
    if (state.event == AuthChangeEvent.passwordRecovery) {
      notifier.setPasswordRecovery(true);
    } else if (state.event == AuthChangeEvent.signedOut) {
      notifier.setPasswordRecovery(false);
    }
    notifier.value = state.session;
  }, onError: (Object _, StackTrace _) {
    // Refresh/network failures are surfaced by the sync/services UI; keep the
    // session stream alive so a later successful refresh still updates it.
  });

  ref.onDispose(() {
    subscription.cancel();
    notifier.dispose();
  });

  return notifier;
});

/// Test seam: widget tests disable the auth redirect guard.
final authGuardEnabledProvider = Provider<bool>((ref) => true);
