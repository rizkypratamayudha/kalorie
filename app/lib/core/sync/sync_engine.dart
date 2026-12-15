import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../auth/auth_retry.dart';
import '../db/app_database.dart';
import '../db/enums.dart';
import 'local_data_reset.dart';
import 'remote_mappers.dart';
import 'sync_remote.dart';
import 'sync_tables.dart';

/// Returns the signed-in user id, or `null` when there is no session.
typedef CurrentUserId = String? Function();

/// Telemetry hook invoked once per outbox row that failed permanently (4xx).
typedef SyncFailureHandler = void Function(SyncPermanentFailure failure);

/// A queued write the server rejected permanently and that was dropped from
/// the outbox.
@immutable
class SyncPermanentFailure {
  const SyncPermanentFailure({
    required this.table,
    required this.rowId,
    required this.op,
    required this.message,
    this.statusCode,
  });

  final String table;
  final String rowId;
  final OutboxOp op;
  final String message;
  final int? statusCode;

  @override
  String toString() =>
      'SyncPermanentFailure($table/$rowId ${op.name}: $message'
      '${statusCode == null ? '' : ' [$statusCode]'})';
}

/// Raised by [SyncEngine.sync] when a sync run cannot complete.
class SyncException implements Exception {
  const SyncException(
    this.message, {
    required this.retryable,
    this.table,
    this.statusCode,
    this.cause,
  });

  final String message;
  final bool retryable;
  final String? table;
  final int? statusCode;
  final Object? cause;

  @override
  String toString() =>
      'SyncException(retryable: $retryable, table: $table, message: $message)';
}

/// Outcome of one [SyncEngine.sync] call.
@immutable
class SyncRunResult {
  const SyncRunResult({
    required this.didSync,
    required this.pendingCount,
    this.lastSyncedAt,
    this.permanentFailures = const [],
  });

  /// `false` when there was no session and the call was a no-op.
  final bool didSync;

  /// Outbox rows still waiting after the run.
  final int pendingCount;

  /// Completion time of the run (UTC), `null` for a no-op.
  final DateTime? lastSyncedAt;

  /// Rows rejected permanently during the push phase. They were removed from
  /// the outbox; the rest of the sync kept going.
  final List<SyncPermanentFailure> permanentFailures;
}

/// Push/pull sync engine (`tech-stack.md` §7).
///
/// One [sync] call:
///  1. returns immediately when [currentUserId] reports no session;
///  2. pushes outbox rows in FIFO batches (≤ [batchSize], default 50) with
///     PostgREST upserts; retryable failures keep the rows, bump `attempts`,
///     record `last_error` and stop the run; permanent failures drop the rows,
///     report them to [onPermanentFailure] and continue; auth failures (401 /
///     expired JWT) refresh the session once and retry once, and when recovery
///     fails they sign out and surface a retryable error without ever dropping
///     outbox rows;
///  3. pulls `updated_at > cursor` deltas per table and applies them
///     last-write-wins, skipping rows that still have a pending outbox write;
///  4. reconciles `favorites` as a full set (no `updated_at` column).
///
/// The engine is deliberately free of Riverpod and network construction so it
/// can be driven by a fake [SyncRemote] and in-memory [AppDatabase] in tests.
class SyncEngine {
  SyncEngine({
    required this.db,
    required this.remote,
    required this.currentUserId,
    this.onPermanentFailure,
    this.refreshSession,
    this.signOut,
    this.batchSize = 50,
    this.pageSize = 500,
  }) : assert(batchSize > 0),
       assert(pageSize > 0);

  final AppDatabase db;
  final SyncRemote remote;
  final CurrentUserId currentUserId;
  final SyncFailureHandler? onPermanentFailure;

  /// Refreshes an expired access token after an auth failure. Returns `true`
  /// when a fresh session with a usable token was obtained. `null` means no
  /// refresh is attempted (auth failures sign out immediately).
  final RefreshSession? refreshSession;

  /// Clears the local session when auth recovery fails. `null` means the
  /// engine surfaces the retryable auth error without signing out.
  final SignOut? signOut;

  /// Maximum outbox rows pushed per batch (`tech-stack.md` §7.2). Keep ≤ 50.
  final int batchSize;

  /// Page size for delta and favorites pulls (`tech-stack.md` §7.3).
  final int pageSize;

  /// Runs one full push + pull cycle.
  ///
  /// Throws [SyncException] when a retryable failure interrupts the run; the
  /// outbox rows of the failed batch stay queued for the next attempt.
  Future<SyncRunResult> sync() async {
    final userId = currentUserId();
    if (userId == null) {
      return SyncRunResult(didSync: false, pendingCount: await pendingCount());
    }

    final permanentFailures = <SyncPermanentFailure>[];
    try {
      await _pushOutbox(permanentFailures);
      await _withAuthRetry(() => _pullAll(userId));
    } on SyncException {
      rethrow;
    } catch (error) {
      final failure = toSyncRemoteException(error);
      throw SyncException(
        failure.message,
        retryable: failure.retryable,
        statusCode: failure.statusCode,
        cause: error,
      );
    }

    return SyncRunResult(
      didSync: true,
      pendingCount: await pendingCount(),
      lastSyncedAt: DateTime.now().toUtc(),
      permanentFailures: List.unmodifiable(permanentFailures),
    );
  }

  /// Number of rows currently waiting in the outbox.
  Future<int> pendingCount() async {
    final count = db.outbox.id.count();
    final query = db.selectOnly(db.outbox)..addColumns([count]);
    final row = await query.getSingle();
    return row.read(count) ?? 0;
  }

  /// Wipes all local rows of the signed-out user; see [clearLocalUserData].
  Future<void> clearUserData() => clearLocalUserData(db);

  // -------------------------------------------------------------------------
  // Push
  // -------------------------------------------------------------------------

  Future<void> _pushOutbox(List<SyncPermanentFailure> permanentFailures) async {
    while (true) {
      final batch = await db.syncDao.outboxBatch(limit: batchSize);
      if (batch.isEmpty) return;

      // Rows for the same (table, row_id) are normally already collapsed by
      // SyncWriter. Collapse again defensively (keeping the newest row at its
      // newest position) and remember every outbox id to delete/update.
      final collapsed = <String, _OutboxGroup>{};
      for (final item in batch) {
        final key = '${item.table_name}\u0000${item.rowId}';
        final previous = collapsed.remove(key);
        collapsed[key] = _OutboxGroup(item, [...?previous?.outboxIds, item.id]);
      }

      final groups = <String, List<_OutboxGroup>>{};
      for (final group in collapsed.values) {
        groups.putIfAbsent(group.item.table_name, () => []).add(group);
      }

      for (final entry in groups.entries) {
        final table = entry.key;
        final items = entry.value;
        try {
          await _withAuthRetry(
            () => _pushGroup(table, items),
            table: table,
          );
        } on SyncException catch (error) {
          // Auth recovery failed and the session was signed out. The outbox
          // rows are kept (only the retry bookkeeping is stamped) and the
          // controller receives a retryable error.
          await _recordRetryFailure(
            items,
            SyncRemoteException(
              error.message,
              retryable: true,
              statusCode: error.statusCode,
              authFailure: true,
            ),
          );
          rethrow;
        } catch (error) {
          final failure = toSyncRemoteException(error);
          if (failure.authFailure) {
            // Defensive: _withAuthRetry normally converts every auth failure
            // into a SyncException. Never drop outbox rows for auth errors.
            await _recordRetryFailure(items, failure);
            throw SyncException(
              failure.message,
              retryable: true,
              table: table,
              statusCode: failure.statusCode,
              cause: error,
            );
          }
          if (failure.retryable) {
            await _recordRetryFailure(items, failure);
            throw SyncException(
              failure.message,
              retryable: true,
              table: table,
              statusCode: failure.statusCode,
              cause: error,
            );
          }
          await _recordPermanentFailure(
            table,
            items,
            failure,
            permanentFailures,
          );
          continue;
        }
        await _deleteOutboxRows([for (final item in items) ...item.outboxIds]);
      }
    }
  }

  /// Runs [operation] with the shared auth recovery flow.
  ///
  /// On an auth failure (`SyncRemoteException.authFailure`), refreshes the
  /// session once and retries the operation once. If the refresh fails or the
  /// retry is still an auth failure, signs out and throws a retryable
  /// [SyncException]. Non-auth errors are rethrown untouched so the caller
  /// keeps its normal retryable/permanent classification.
  Future<T> _withAuthRetry<T>(
    Future<T> Function() operation, {
    String? table,
  }) async {
    try {
      return await operation();
    } catch (error) {
      final failure = toSyncRemoteException(error);
      if (!failure.authFailure) rethrow;

      if (!await _tryRefreshSession()) {
        await _runSignOut();
        throw SyncException(
          failure.message,
          retryable: true,
          table: table,
          statusCode: failure.statusCode ?? 401,
          cause: error,
        );
      }

      try {
        return await operation();
      } catch (retryError) {
        final retryFailure = toSyncRemoteException(retryError);
        if (!retryFailure.authFailure) rethrow;
        await _runSignOut();
        throw SyncException(
          retryFailure.message,
          retryable: true,
          table: table,
          statusCode: retryFailure.statusCode ?? 401,
          cause: retryError,
        );
      }
    }
  }

  Future<bool> _tryRefreshSession() async {
    final refresh = refreshSession;
    if (refresh == null) return false;
    try {
      return await refresh();
    } catch (_) {
      return false;
    }
  }

  Future<void> _runSignOut() async {
    final callback = signOut;
    if (callback == null) return;
    try {
      await callback();
    } catch (_) {
      // Sign-out is best effort; the auth failure is still surfaced.
    }
  }

  Future<void> _pushGroup(String table, List<_OutboxGroup> groups) async {
    if (table == SyncTables.favorites) {
      final upserts = <Map<String, dynamic>>[];
      for (final group in groups) {
        final payload = _decodePayload(group.item);
        if (group.item.op == OutboxOp.delete) {
          await remote.deleteFavorite(
            userId: _payloadString(payload, 'user_id'),
            foodType: _payloadString(payload, 'food_type'),
            foodId: _payloadString(payload, 'food_id'),
          );
        } else {
          upserts.add(payload);
        }
      }
      if (upserts.isNotEmpty) {
        await remote.upsert(
          table,
          upserts,
          onConflict: SyncTables.favoritesConflictTarget,
        );
      }
      return;
    }

    final payloads = [for (final group in groups) _decodePayload(group.item)];
    await remote.upsert(
      table,
      payloads,
      onConflict: SyncTables.idConflictTarget,
    );
  }

  Map<String, dynamic> _decodePayload(OutboxItem item) {
    final decoded = jsonDecode(item.payload);
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    throw FormatException(
      'Outbox payload for ${item.table_name}/${item.rowId} is not an object',
    );
  }

  String _payloadString(Map<String, dynamic> payload, String key) {
    final value = payload[key];
    if (value is String) return value;
    throw FormatException('Outbox payload is missing $key', payload);
  }

  Future<void> _recordRetryFailure(
    List<_OutboxGroup> groups,
    SyncRemoteException failure,
  ) async {
    final ids = [for (final group in groups) ...group.outboxIds];
    final message = _truncate(failure.message);
    await db.transaction(() async {
      final rows = await (db.select(
        db.outbox,
      )..where((row) => row.id.isIn(ids))).get();
      for (final row in rows) {
        await (db.update(db.outbox)..where((r) => r.id.equals(row.id))).write(
          OutboxCompanion(
            attempts: Value(row.attempts + 1),
            lastError: Value(message),
          ),
        );
      }
    });
  }

  Future<void> _recordPermanentFailure(
    String table,
    List<_OutboxGroup> groups,
    SyncRemoteException failure,
    List<SyncPermanentFailure> sink,
  ) async {
    await _deleteOutboxRows([for (final group in groups) ...group.outboxIds]);
    final message = _truncate(failure.message);
    for (final group in groups) {
      final failureInfo = SyncPermanentFailure(
        table: table,
        rowId: group.item.rowId,
        op: group.item.op,
        message: message,
        statusCode: failure.statusCode,
      );
      sink.add(failureInfo);
      final handler = onPermanentFailure;
      if (handler != null) {
        try {
          handler(failureInfo);
        } catch (_) {
          // Telemetry must never break a sync run.
        }
      }
    }
  }

  Future<void> _deleteOutboxRows(List<String> ids) async {
    if (ids.isEmpty) return;
    await (db.delete(db.outbox)..where((row) => row.id.isIn(ids))).go();
  }

  // -------------------------------------------------------------------------
  // Pull
  // -------------------------------------------------------------------------

  Future<void> _pullAll(String userId) async {
    for (final table in SyncTables.deltaPullTables) {
      await _pullDeltaTable(table, userId);
    }
    await _pullFavorites(userId);
  }

  Future<void> _pullDeltaTable(String table, String userId) async {
    var cursor = await db.syncDao.getCursor(table);
    while (true) {
      final page = await remote.pullDelta(
        table,
        cursor: cursor,
        limit: pageSize,
      );
      if (page.isEmpty) return;

      final nextCursor = _maxUpdatedAt(page);
      await db.transaction(() async {
        final pending = await _pendingRowIds(table);
        for (final row in page) {
          await _applyDeltaRow(table, row, userId, pending);
        }
        if (nextCursor != null) {
          await db.syncDao.setCursor(table, nextCursor);
        }
      });

      if (page.length < pageSize ||
          nextCursor == null ||
          nextCursor == cursor) {
        return;
      }
      cursor = nextCursor;
    }
  }

  Future<void> _applyDeltaRow(
    String table,
    Map<String, dynamic> json,
    String userId,
    Set<String> pendingRowIds,
  ) async {
    if (!_isOwnedBy(table, json, userId)) return;

    // `entitlements` is keyed by user_id, is read-only on the client, and
    // never has outbox rows.
    if (table == SyncTables.entitlements) {
      await db
          .into(db.entitlements)
          .insertOnConflictUpdate(entitlementCompanionFromRemote(json));
      return;
    }

    final rawId = json['id'];
    if (rawId is! String) return;

    // Local unsynced writes win: the push phase of the next sync (or the
    // retry after a failure) will send this row with a newer server
    // updated_at.
    if (pendingRowIds.contains(rawId)) return;

    if (table == SyncTables.profiles) {
      await db
          .into(db.profiles)
          .insertOnConflictUpdate(profileCompanionFromRemote(json));
      return;
    }
    if (table == SyncTables.foodsUser) {
      await db
          .into(db.foodsUser)
          .insertOnConflictUpdate(foodUserCompanionFromRemote(json));
      return;
    }
    if (table == SyncTables.entries) {
      await db
          .into(db.entries)
          .insertOnConflictUpdate(entryCompanionFromRemote(json));
      return;
    }
    if (table == SyncTables.weightLogs) {
      await _applyWeightLog(json, pendingRowIds);
    }
    if (table == SyncTables.activities) {
      await db
          .into(db.activities)
          .insertOnConflictUpdate(activityCompanionFromRemote(json));
    }
  }

  /// Applies a remote weight log, honouring the local `UNIQUE(user_id,
  /// logged_date)` constraint when another device created a row for the same
  /// day with a different id.
  Future<void> _applyWeightLog(
    Map<String, dynamic> json,
    Set<String> pendingRowIds,
  ) async {
    final companion = weightLogCompanionFromRemote(json);
    final remoteId = companion.id.value;
    final userId = companion.userId.value;
    final loggedDate = companion.loggedDate.value;

    final existing =
        await (db.select(db.weightLogs)..where(
              (row) =>
                  row.userId.equals(userId) & row.loggedDate.equals(loggedDate),
            ))
            .getSingleOrNull();

    if (existing != null && existing.id != remoteId) {
      // A pending local write for the same day wins until it is pushed.
      if (pendingRowIds.contains(existing.id)) return;
      await (db.delete(
        db.weightLogs,
      )..where((row) => row.id.equals(existing.id))).go();
    }

    await db.into(db.weightLogs).insertOnConflictUpdate(companion);
  }

  /// Full-set reconciliation for `favorites`.
  ///
  /// * remote rows are merged unless a local pending delete exists for the
  ///   same key;
  /// * local rows missing remotely are removed unless a local pending insert
  ///   exists for the same key.
  Future<void> _pullFavorites(String userId) async {
    final remoteRows = <Map<String, dynamic>>[];
    var offset = 0;
    while (true) {
      final page = await remote.pullAllFavorites(
        limit: pageSize,
        offset: offset,
      );
      remoteRows.addAll(page);
      if (page.length < pageSize) break;
      offset += page.length;
    }

    await db.transaction(() async {
      final pending = await _pendingOutboxOps(SyncTables.favorites);

      final remoteKeys = <String>{};
      for (final json in remoteRows) {
        if (json['user_id'] != userId) continue;
        final FavoritesCompanion companion;
        try {
          companion = favoriteCompanionFromRemote(json);
        } on FormatException {
          // Ignore a malformed favorite instead of aborting the whole sync.
          continue;
        }
        final rowUserId = companion.userId.value;
        final foodType = companion.foodType.value;
        final foodId = companion.foodId.value;
        final key = favoriteRowId(
          userId: rowUserId,
          foodType: foodType,
          foodId: foodId,
        );
        remoteKeys.add(key);

        final pendingOp = pending[key];
        if (pendingOp == OutboxOp.delete) {
          // Local removal wins until the pending delete is pushed.
          await _deleteFavoriteRow(rowUserId, foodType, foodId);
          continue;
        }
        await db.into(db.favorites).insertOnConflictUpdate(companion);
      }

      final localRows = await (db.select(
        db.favorites,
      )..where((row) => row.userId.equals(userId))).get();

      for (final local in localRows) {
        final key = favoriteRowId(
          userId: local.userId,
          foodType: local.foodType,
          foodId: local.foodId,
        );
        if (remoteKeys.contains(key)) continue;

        final pendingOp = pending[key];
        if (pendingOp == OutboxOp.insert || pendingOp == OutboxOp.update) {
          // Local addition wins until the pending insert is pushed.
          continue;
        }
        await _deleteFavoriteRow(local.userId, local.foodType, local.foodId);
      }
    });
  }

  Future<void> _deleteFavoriteRow(
    String userId,
    FoodType foodType,
    String foodId,
  ) {
    return (db.delete(db.favorites)..where(
          (row) =>
              row.userId.equals(userId) &
              row.foodType.equalsValue(foodType) &
              row.foodId.equals(foodId),
        ))
        .go();
  }

  Future<Set<String>> _pendingRowIds(String table) async {
    final rows = await (db.select(
      db.outbox,
    )..where((row) => row.table_name.equals(table))).get();
    return {for (final row in rows) row.rowId};
  }

  Future<Map<String, OutboxOp>> _pendingOutboxOps(String table) async {
    final rows = await (db.select(
      db.outbox,
    )..where((row) => row.table_name.equals(table))).get();
    return {for (final row in rows) row.rowId: row.op};
  }

  // -------------------------------------------------------------------------
  // Helpers
  // -------------------------------------------------------------------------

  /// Maximum `updated_at` of [rows], returned as the raw server string so it
  /// can be sent back verbatim as `updated_at=gt.<cursor>`.
  String? _maxUpdatedAt(List<Map<String, dynamic>> rows) {
    DateTime? bestTime;
    String? bestRaw;
    for (final row in rows) {
      final raw = row['updated_at'];
      if (raw is! String) continue;
      final parsed = DateTime.tryParse(raw);
      if (parsed == null) continue;
      if (bestTime == null || parsed.isAfter(bestTime)) {
        bestTime = parsed;
        bestRaw = raw;
      }
    }
    return bestRaw;
  }

  bool _isOwnedBy(String table, Map<String, dynamic> json, String userId) {
    if (table == SyncTables.profiles) return json['id'] == userId;
    return json['user_id'] == userId;
  }

  String _truncate(String message, {int maxLength = 500}) {
    if (message.length <= maxLength) return message;
    return '${message.substring(0, maxLength)}…';
  }
}

class _OutboxGroup {
  _OutboxGroup(this.item, this.outboxIds);

  final OutboxItem item;
  final List<String> outboxIds;
}
