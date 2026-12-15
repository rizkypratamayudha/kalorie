import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/auth/auth_retry.dart';
import '../../../core/config/app_config.dart';
import '../../../core/supabase/supabase_providers.dart';

/// Result of asking the `delete-account` Edge Function to delete the account.
sealed class DeleteAccountResult {
  const DeleteAccountResult();

  /// `null` on success, otherwise a user-facing Indonesian message.
  String? get errorMessage;

  bool get isSuccess => errorMessage == null;
}

final class DeleteAccountSuccess extends DeleteAccountResult {
  const DeleteAccountSuccess();

  @override
  String? get errorMessage => null;
}

final class DeleteAccountUnauthorized extends DeleteAccountResult {
  const DeleteAccountUnauthorized();

  static const String message =
      'Sesi tidak valid atau sudah berakhir. Masuk lagi lalu coba hapus akun.';

  @override
  String get errorMessage => message;
}

final class DeleteAccountFailure extends DeleteAccountResult {
  const DeleteAccountFailure([this.message = defaultMessage]);

  static const String defaultMessage = 'Gagal menghapus akun. Coba lagi.';
  static const String networkMessage =
      'Tidak bisa terhubung. Periksa koneksi lalu coba lagi.';

  final String message;

  @override
  String get errorMessage => message;
}

/// Deletes the signed-in user's account and all server-side data.
abstract interface class DeleteAccountService {
  Future<DeleteAccountResult> deleteAccount();
}

/// HTTP implementation of [DeleteAccountService] calling the
/// `delete-account` Edge Function with the current user's bearer token.
///
/// Expected failures are mapped to sealed results; nothing here throws.
///
/// A 401 triggers the shared recovery flow ([AuthHttpRetrier]): refresh the
/// session once, retry once, and sign out when recovery fails; the final 401
/// maps to [DeleteAccountUnauthorized].
class HttpDeleteAccountService implements DeleteAccountService {
  HttpDeleteAccountService({
    required this.client,
    required this.baseUrl,
    required this.publishableKey,
    required this.accessToken,
    AuthRecovery? authRecovery,
    this.timeout = const Duration(seconds: 15),
  }) : authRecovery = authRecovery ?? const AuthRecovery();

  final http.Client client;
  final String baseUrl;
  final String publishableKey;
  final String? Function() accessToken;
  final AuthRecovery authRecovery;
  final Duration timeout;

  Uri get _endpoint => Uri.parse('$baseUrl/functions/v1/delete-account');

  @override
  Future<DeleteAccountResult> deleteAccount() async {
    final retrier = AuthHttpRetrier(
      accessToken: accessToken,
      recovery: authRecovery,
    );

    final http.Response response;
    try {
      response = await retrier.send((token) {
        final headers = <String, String>{
          'apikey': publishableKey,
          'Content-Type': 'application/json',
          if (token != null && token.isNotEmpty)
            'Authorization': 'Bearer $token',
        };
        return client
            .post(_endpoint, headers: headers, body: '{}')
            .timeout(timeout);
      });
    } on TimeoutException {
      return const DeleteAccountFailure(DeleteAccountFailure.networkMessage);
    } on Object {
      return const DeleteAccountFailure(DeleteAccountFailure.networkMessage);
    }

    switch (response.statusCode) {
      case 200:
        return const DeleteAccountSuccess();
      case 401:
        return const DeleteAccountUnauthorized();
      default:
        // 5xx (`delete_failed` / `internal_error`) and any other unexpected
        // status: keep local data intact and let the user retry.
        return const DeleteAccountFailure();
    }
  }
}

/// Service used by the delete-account UI. Override in tests with a fake so no
/// network or Supabase session is required.
final deleteAccountServiceProvider = Provider<DeleteAccountService>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  final supabase = ref.watch(supabaseClientProvider);
  return HttpDeleteAccountService(
    client: client,
    baseUrl: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabasePublishableKey,
    accessToken: () => supabase.auth.currentSession?.accessToken,
    authRecovery: AuthRecovery.forClient(supabase),
  );
});
