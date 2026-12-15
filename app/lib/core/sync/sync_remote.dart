import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'sync_tables.dart';

/// Normalized remote failure shared by the remote implementations and the
/// sync engine.
@immutable
class SyncRemoteException implements Exception {
  const SyncRemoteException(
    this.message, {
    required this.retryable,
    this.statusCode,
    this.code,
    this.authFailure = false,
  });

  final String message;

  /// Whether retrying the same request later can succeed (network error, 5xx,
  /// 429, transient database error).
  final bool retryable;

  /// HTTP status when one could be recovered.
  final int? statusCode;

  /// Postgres SQLSTATE or PostgREST error code, when present.
  final String? code;

  /// Whether the request failed because the access token was missing, expired
  /// or invalid (HTTP 401, PostgREST `PGRST301`/`PGRST303`).
  ///
  /// Auth failures are distinct from permanent 4xx rejections: the sync engine
  /// refreshes the session and retries once, and never drops outbox rows.
  final bool authFailure;

  @override
  String toString() =>
      'SyncRemoteException($message, statusCode: $statusCode, '
      'code: $code, retryable: $retryable'
      '${authFailure ? ', authFailure: true' : ''})';
}

/// The remote surface used by the sync engine: PostgREST upsert/delete plus
/// delta and full-set selects.
///
/// RLS scopes every call to the signed-in user, so none of the read methods
/// take a user id. `favorites` has no `updated_at` and is pulled as a full set
/// and reconciled locally instead of by cursor.
abstract interface class SyncRemote {
  /// Upserts [rows] into [table], resolving conflicts on [onConflict].
  Future<void> upsert(
    String table,
    List<Map<String, dynamic>> rows, {
    required String onConflict,
  });

  /// Hard-deletes one favorite row. `favorites` is the only synced table
  /// without `deleted_at`.
  Future<void> deleteFavorite({
    required String userId,
    required String foodType,
    required String foodId,
  });

  /// Rows of [table] with `updated_at > cursor`, oldest `updated_at` first.
  ///
  /// [cursor] is `null` on the first sync of a table. The returned maps keep
  /// `updated_at` exactly as the server formatted it.
  Future<List<Map<String, dynamic>>> pullDelta(
    String table, {
    String? cursor,
    required int limit,
  });

  /// One page of the current user's favorite rows, used for full-set
  /// reconciliation.
  Future<List<Map<String, dynamic>>> pullAllFavorites({
    required int limit,
    int offset = 0,
  });
}

/// Supabase/PostgREST implementation of [SyncRemote].
class SupabaseSyncRemote implements SyncRemote {
  SupabaseSyncRemote(this._client);

  final SupabaseClient _client;

  @override
  Future<void> upsert(
    String table,
    List<Map<String, dynamic>> rows, {
    required String onConflict,
  }) async {
    if (rows.isEmpty) return;
    try {
      await _client.from(table).upsert(rows, onConflict: onConflict);
    } catch (error) {
      throw toSyncRemoteException(error);
    }
  }

  @override
  Future<void> deleteFavorite({
    required String userId,
    required String foodType,
    required String foodId,
  }) async {
    try {
      await _client
          .from(SyncTables.favorites)
          .delete()
          .eq('user_id', userId)
          .eq('food_type', foodType)
          .eq('food_id', foodId);
    } catch (error) {
      throw toSyncRemoteException(error);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> pullDelta(
    String table, {
    String? cursor,
    required int limit,
  }) async {
    try {
      var query = _client.from(table).select();
      if (cursor != null) {
        query = query.gt('updated_at', cursor);
      }
      final rows = await query
          .order('updated_at', ascending: true)
          .limit(limit);
      return [for (final row in rows) Map<String, dynamic>.from(row)];
    } catch (error) {
      throw toSyncRemoteException(error);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> pullAllFavorites({
    required int limit,
    int offset = 0,
  }) async {
    try {
      final rows = await _client
          .from(SyncTables.favorites)
          .select()
          .order('food_type', ascending: true)
          .order('food_id', ascending: true)
          .range(offset, offset + limit - 1);
      return [for (final row in rows) Map<String, dynamic>.from(row)];
    } catch (error) {
      throw toSyncRemoteException(error);
    }
  }
}

/// Converts any error thrown by a remote call into a [SyncRemoteException]
/// with a retryable flag and, for token problems, [SyncRemoteException.authFailure].
///
/// Network failures, timeouts, HTTP 5xx/408/429, `AuthRetryableFetchException`
/// and transient Postgres SQLSTATE classes are retryable. HTTP 401 (and
/// PostgREST `PGRST301`/`PGRST303` JWT errors) are auth failures: not
/// retryable as-is, but handled by the engine's refresh/retry/sign-out flow
/// instead of being dropped as permanent. Other client errors (permission/RLS
/// 403, constraint violations, bad requests, malformed payloads) are permanent.
SyncRemoteException toSyncRemoteException(Object error) {
  if (error is SyncRemoteException) return error;

  if (error is AuthRetryableFetchException) {
    return SyncRemoteException(
      _short(error.message),
      retryable: true,
      code: error.code,
    );
  }

  if (error is AuthException) {
    final status = int.tryParse(error.statusCode ?? '');
    return SyncRemoteException(
      _short(error.message),
      retryable: _isRetryableStatus(status),
      statusCode: status,
      code: error.code,
      authFailure: status == 401,
    );
  }

  if (error is PostgrestException) {
    final code = error.code;
    final status = _statusFromPostgrestCode(code);
    return SyncRemoteException(
      _short(error.message),
      retryable: _isRetryablePostgrestCode(code, error.message),
      statusCode: status,
      code: code,
      authFailure: _isAuthFailureCode(code, status),
    );
  }

  if (error is TimeoutException) {
    return SyncRemoteException(_short(error.toString()), retryable: true);
  }

  if (error is FormatException || error is TypeError) {
    return SyncRemoteException(_short(error.toString()), retryable: false);
  }

  // SocketException, http.ClientException and other transport level errors are
  // not imported here so this file keeps compiling for the web target. Anything
  // we don't recognize is treated as a transient network failure.
  return SyncRemoteException(_short(error.toString()), retryable: true);
}

bool _isRetryableStatus(int? status) {
  if (status == null) return false;
  return status == 408 || status == 429 || (status >= 500 && status < 600);
}

int? _statusFromPostgrestCode(String? code) {
  if (code == null) return null;
  if (code.length == 3) return int.tryParse(code);
  if (code.startsWith('23')) return 409;
  if (code == '42501') return 403;
  if (code == 'PGRST301' || code == 'PGRST303') return 401;
  return null;
}

/// HTTP 401 and PostgREST JWT errors (PGRST301 expired JWT, PGRST303 invalid
/// JWT claim) mean the access token must be refreshed or the session cleared.
bool _isAuthFailureCode(String? code, int? status) {
  if (status == 401) return true;
  return code == 'PGRST301' || code == 'PGRST303';
}

bool _isRetryablePostgrestCode(String? code, String message) {
  if (code == null) return _looksLikeTransport(message);

  // HTTP status codes as strings ("429", "500", ...).
  if (code.length == 3) {
    final status = int.tryParse(code);
    if (status != null) return _isRetryableStatus(status);
  }

  // Postgres SQLSTATE classes that clear on their own:
  //   08 connection exception, 40 transaction rollback (serialization,
  //   deadlock), 53 insufficient resources, 57 operator intervention (query
  //   canceled), 58 system error, XX internal error.
  if (RegExp(r'^[0-9A-Z]{5}$').hasMatch(code)) {
    final klass = code.substring(0, 2);
    return klass == '08' ||
        klass == '40' ||
        klass == '53' ||
        klass == '57' ||
        klass == '58' ||
        klass == 'XX';
  }

  // PostgREST infrastructure errors: cannot connect to the database, lost
  // connection, schema cache unavailable, pool timeout.
  if (code == 'PGRST000' ||
      code == 'PGRST001' ||
      code == 'PGRST002' ||
      code == 'PGRST003') {
    return true;
  }

  return _looksLikeTransport(message);
}

bool _looksLikeTransport(String message) {
  final lower = message.toLowerCase();
  return lower.contains('timeout') ||
      lower.contains('timed out') ||
      lower.contains('socket') ||
      lower.contains('connection') ||
      lower.contains('network') ||
      lower.contains('failed host lookup') ||
      lower.contains('clientexception');
}

String _short(String message, {int maxLength = 500}) {
  final compact = message.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (compact.length <= maxLength) return compact;
  return compact.substring(0, maxLength);
}
