import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

/// Refreshes the auth session once. Returns `true` when a fresh session with
/// a usable access token was obtained.
typedef RefreshSession = Future<bool> Function();

/// Clears the local auth session so `sessionNotifierProvider` becomes `null`
/// and the router redirects to `/masuk?from=...`.
typedef SignOut = Future<void> Function();

/// Shared 401 recovery used by the HTTP services and the sync engine:
/// refresh the session once, retry the request once, and otherwise sign out.
///
/// Callbacks are injectable so unit tests never need a live Supabase client.
/// When they are omitted, the default implementation resolves
/// `Supabase.instance.client` lazily (only when a 401 actually happens), which
/// is the same client `supabaseClientProvider` exposes in production. Every
/// failure in recovery is swallowed: refresh reports `false` and sign-out is
/// best effort, so callers can still return their own unauthorized result.
class AuthRecovery {
  const AuthRecovery({this.refreshSession, this.signOut});

  /// Recovery backed by the given [client]'s auth API.
  factory AuthRecovery.forClient(SupabaseClient client) {
    return AuthRecovery(
      refreshSession: () async {
        final response = await client.auth.refreshSession();
        return _hasUsableSession(response.session);
      },
      signOut: () => client.auth.signOut(),
    );
  }

  final RefreshSession? refreshSession;
  final SignOut? signOut;

  /// Tries to obtain a fresh session. Never throws.
  Future<bool> refresh() async {
    try {
      final callback = refreshSession;
      if (callback != null) return await callback();
      final response = await Supabase.instance.client.auth.refreshSession();
      return _hasUsableSession(response.session);
    } catch (_) {
      return false;
    }
  }

  /// Clears the local session after recovery failed. Never throws.
  Future<void> signOutSafely() async {
    try {
      final callback = signOut;
      if (callback != null) {
        await callback();
      } else {
        await Supabase.instance.client.auth.signOut();
      }
    } catch (_) {
      // Best effort: the caller still returns its unauthorized result and the
      // next protected request will try recovery again.
    }
  }
}

bool _hasUsableSession(Session? session) {
  final token = session?.accessToken;
  return token != null && token.isNotEmpty;
}

/// Runs an HTTP request with the shared 401 flow on behalf of the Edge
/// Function services.
///
/// [send] receives the bearer token for the current attempt (fetched per
/// attempt, so the retry picks up the refreshed token) and returns the HTTP
/// response. On a 401 it calls `refreshSession()` once and retries once when
/// a new session was obtained. If the refresh fails or the retry is still a
/// 401, the session is signed out and the 401 response is returned so the
/// service maps it to its normal unauthorized result.
///
/// Non-401 responses are returned untouched. Network exceptions and timeouts
/// from [send] propagate to the caller unchanged.
class AuthHttpRetrier {
  const AuthHttpRetrier({required this.accessToken, required this.recovery});

  final String? Function() accessToken;
  final AuthRecovery recovery;

  Future<http.Response> send(
    Future<http.Response> Function(String? token) send,
  ) async {
    final response = await send(accessToken());
    if (response.statusCode != 401) return response;

    if (await recovery.refresh()) {
      final retried = await send(accessToken());
      if (retried.statusCode != 401) return retried;
      await recovery.signOutSafely();
      return retried;
    }

    await recovery.signOutSafely();
    return response;
  }
}
