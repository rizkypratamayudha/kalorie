import 'package:supabase_flutter/supabase_flutter.dart';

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

  Future<void> signOut();
}

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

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
    if (message.contains('rate limit') ||
        message.contains('too many requests')) {
      return 'Terlalu banyak percobaan. Tunggu sebentar.';
    }
    return 'Terjadi kesalahan. Coba lagi.';
  }
}
