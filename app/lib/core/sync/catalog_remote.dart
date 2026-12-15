import 'package:supabase_flutter/supabase_flutter.dart';

import 'sync_remote.dart';
import 'sync_tables.dart';

/// Remote surface used by the versioned catalog sync (T1.4,
/// `tech-stack.md` §7.5).
///
/// `foods_global` and `catalog_state` are read-only for clients: the signed-in
/// Supabase client reads them through PostgREST/RLS and never writes.
abstract interface class CatalogRemote {
  /// Reads `catalog_state.version` for the single row `id = 1`.
  Future<int> fetchVersion();

  /// One page of `foods_global` ordered by `(updated_at asc, id asc)`.
  ///
  /// [cursorTs] and [cursorId] must be provided together (or both `null` for
  /// the first page). When present, only rows strictly after the composite
  /// keyset are returned:
  ///
  /// ```text
  /// updated_at > cursorTs OR (updated_at = cursorTs AND id > cursorId)
  /// ```
  ///
  /// The `id` tie-breaker keeps pagination lossless when more rows than
  /// [limit] share the same `updated_at`. Soft-deleted rows (`deleted_at` not
  /// null) are included so deletions propagate to local devices. Returned maps
  /// keep `updated_at` exactly as the server formatted it.
  Future<List<Map<String, dynamic>>> pullFoodsPage({
    String? cursorTs,
    String? cursorId,
    int limit = 500,
  });
}

/// Supabase/PostgREST implementation of [CatalogRemote].
class SupabaseCatalogRemote implements CatalogRemote {
  SupabaseCatalogRemote(this._client);

  final SupabaseClient _client;

  @override
  Future<int> fetchVersion() async {
    try {
      final rows = await _client
          .from(SyncTables.catalogState)
          .select('version')
          .eq('id', 1)
          .limit(1);
      if (rows.isEmpty) {
        throw const FormatException('catalog_state row with id=1 is missing');
      }

      final raw = rows.first['version'];
      if (raw is int) return raw;
      if (raw is num) return raw.toInt();
      if (raw is String) {
        final parsed = int.tryParse(raw);
        if (parsed != null) return parsed;
      }
      throw FormatException('Invalid catalog_state.version', raw);
    } catch (error) {
      throw toSyncRemoteException(error);
    }
  }

  @override
  Future<List<Map<String, dynamic>>> pullFoodsPage({
    String? cursorTs,
    String? cursorId,
    int limit = 500,
  }) async {
    if ((cursorTs == null) != (cursorId == null)) {
      throw ArgumentError('cursorTs and cursorId must be provided together');
    }

    try {
      var query = _client.from(SyncTables.foodsGlobal).select();
      if (cursorTs != null && cursorId != null) {
        // Keyset predicate: updated_at > ts OR (updated_at = ts AND id > id).
        // Nested `and(...)` inside PostgREST's `or=(...)` filter keeps the
        // tie-breaker on the server side, so rows sharing a timestamp are
        // never skipped between pages.
        query = query.or(
          'updated_at.gt.$cursorTs,'
          'and(updated_at.eq.$cursorTs,id.gt.$cursorId)',
        );
      }
      final rows = await query
          .order('updated_at', ascending: true)
          .order('id', ascending: true)
          .limit(limit);
      return [for (final row in rows) Map<String, dynamic>.from(row)];
    } catch (error) {
      throw toSyncRemoteException(error);
    }
  }
}
