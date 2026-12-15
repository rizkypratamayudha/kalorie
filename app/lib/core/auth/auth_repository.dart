import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

class SignUpResult {
  const SignUpResult({required this.needsEmailConfirmation});

  final bool needsEmailConfirmation;
}

abstract interface class AuthRepository {
  Future<void> signIn({required String email, required String password});

  Future<SignUpResult> signUp({
    required String email,
    required String password,
  });

  Future<void> signInWithGoogle();

  Future<void> sendPasswordResetEmail({required String email});

  Future<void> updatePassword({required String password});

  Future<void> signOut();
}

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(
    this._client, {
    String? redirectUrl,
  }) : _redirectUrl = redirectUrl ?? AppConfig.authRedirectUrl;

  final SupabaseClient _client;
  final String _redirectUrl;

  @override
  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    try {
      await _client.auth.signInWithPassword(
        email: email,
        password: password,
      );
    } on AuthException catch (error) {
      throw AuthFailure(_messageFor(error));
    } catch (_) {
      throw const AuthFailure(
        'Tidak bisa terhubung. Periksa koneksi lalu coba lagi.',
      );
    }
  }

  @override
  Future<SignUpResult> signUp({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.auth.signUp(
        email: email,
        password: password,
      );
      return SignUpResult(needsEmailConfirmation: response.session == null);
    } on AuthException catch (error) {
      throw AuthFailure(_messageFor(error));
    } catch (_) {
      throw const AuthFailure(
        'Tidak bisa terhubung. Periksa koneksi lalu coba lagi.',
      );
    }
  }

  @override
  Future<void> signInWithGoogle() async {
    try {
      final launched = await _client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: _redirectUrl,
      );
      if (!launched) {
        throw const AuthFailure(
          'Tidak bisa membuka halaman masuk Google. Coba lagi.',
        );
      }
    } on AuthFailure {
      rethrow;
    } on AuthException catch (error) {
      throw AuthFailure(_messageFor(error));
    } catch (_) {
      throw const AuthFailure(
        'Tidak bisa terhubung. Periksa koneksi lalu coba lagi.',
      );
    }
  }

  @override
  Future<void> sendPasswordResetEmail({required String email}) async {
    try {
      await _client.auth.resetPasswordForEmail(
        email,
        redirectTo: _redirectUrl,
      );
    } on AuthException catch (error) {
      throw AuthFailure(_messageFor(error));
    } catch (_) {
      throw const AuthFailure(
        'Tidak bisa terhubung. Periksa koneksi lalu coba lagi.',
      );
    }
  }

  @override
  Future<void> updatePassword({required String password}) async {
    try {
      await _client.auth.updateUser(UserAttributes(password: password));
    } on AuthException catch (error) {
      throw AuthFailure(_messageFor(error));
    } catch (_) {
      throw const AuthFailure(
        'Tidak bisa mengubah password. Coba lagi.',
      );
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _client.auth.signOut();
    } catch (_) {
      throw const AuthFailure('Gagal keluar. Coba lagi.');
    }
  }

  String _messageFor(AuthException error) {
    final message = error.message.toLowerCase();

    if (message.contains('invalid login credentials')) {
      return 'Email atau password salah.';
    }
    if (message.contains('already registered') ||
        message.contains('already been registered')) {
      return 'Email sudah terdaftar. Coba masuk.';
    }
    if (message.contains('email not confirmed')) {
      return 'Email belum dikonfirmasi. Cek kotak masuk.';
    }
    if (message.contains('invalid email')) {
      return 'Format email tidak valid.';
    }
    if (message.contains('password') &&
        (message.contains('at least') || message.contains('weak'))) {
      return 'Password minimal 6 karakter.';
    }
    if (message.contains('same password') ||
        message.contains('different from the old')) {
      return 'Password baru harus berbeda dari password lama.';
    }
    if (message.contains('provider is not enabled') ||
        message.contains('unsupported provider')) {
      return 'Masuk dengan Google belum tersedia.';
    }
    if (message.contains('session missing') ||
        message.contains('auth session missing')) {
      return 'Sesi tidak valid. Minta link reset baru.';
    }
    if (message.contains('expired') ||
        (message.contains('token') &&
            (message.contains('invalid') || message.contains('malformed')))) {
      return 'Link sudah tidak berlaku. Minta link baru.';
    }
    if (message.contains('rate limit') ||
        message.contains('too many requests')) {
      return 'Terlalu banyak percobaan. Tunggu sebentar.';
    }
    return 'Terjadi kesalahan. Coba lagi.';
  }
}
