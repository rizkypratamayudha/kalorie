import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../supabase/supabase_providers.dart';
import 'auth_repository.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return SupabaseAuthRepository(ref.watch(supabaseClientProvider));
});

/// Session source of truth for the router and account UI.
final sessionNotifierProvider = Provider<ValueNotifier<Session?>>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final notifier = ValueNotifier<Session?>(client.auth.currentSession);

  final subscription = client.auth.onAuthStateChange.listen((state) {
    notifier.value = state.session;
  });

  ref.onDispose(() {
    subscription.cancel();
    notifier.dispose();
  });

  return notifier;
});

/// Test seam: widget tests disable the auth redirect guard.
final authGuardEnabledProvider = Provider<bool>((ref) => true);
