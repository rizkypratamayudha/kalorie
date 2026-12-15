import 'dart:convert';

import 'package:drift/native.dart';
import 'package:kalori/core/auth/auth_retry.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/sync/sync_engine.dart';
import 'package:kalori/core/sync/sync_remote.dart';
import 'package:kalori/core/sync/sync_tables.dart';
import 'package:kalori/core/sync/sync_writer.dart';

/// Formats a timestamp the way PostgREST renders a `timestamptz` column
/// (`+00:00` offset instead of `Z`), so tests can prove cursors are stored as
/// the raw server string.
String fakePgTimestamp(DateTime value) {
  final iso = value.toUtc().toIso8601String();
  return iso.replaceFirst('Z', '+00:00');
}

/// In-memory Postgres-like backend shared by several [FakeSyncRemote]
/// instances (one per simulated device, scoped to one user).
class FakeSyncBackend {
  final Map<String, Map<String, Map<String, dynamic>>> _tables = {};

  DateTime _lastServerTime = DateTime.utc(2000);

  DateTime _nextServerTime() {
    final wall = DateTime.now().toUtc();
    final next = wall.isAfter(_lastServerTime)
        ? wall
        : _lastServerTime.add(const Duration(milliseconds: 1));
    _lastServerTime = next;
    return next;
  }

  /// Keeps the server clock ahead of client-supplied insert timestamps so a
  /// later trigger-stamped update is always strictly newer than them.
  void _observeTimestamp(Object? value) {
    if (value is! String) return;
    final parsed = DateTime.tryParse(value);
    if (parsed != null && parsed.toUtc().isAfter(_lastServerTime)) {
      _lastServerTime = parsed.toUtc();
    }
  }

  Map<String, Map<String, dynamic>> _store(String table) =>
      _tables.putIfAbsent(table, () => <String, Map<String, dynamic>>{});

  static Map<String, dynamic> copyRow(Map<String, dynamic> row) =>
      jsonDecode(jsonEncode(row)) as Map<String, dynamic>;

  static String keyFor(String table, Map<String, dynamic> row) {
    if (table == SyncTables.favorites) {
      return '${row['user_id']}|${row['food_type']}|${row['food_id']}';
    }
    if (table == SyncTables.entitlements) {
      final userId = row['user_id'];
      if (userId is! String || userId.isEmpty) {
        throw StateError('Row for $table needs a user_id');
      }
      return userId;
    }
    final id = row['id'];
    if (id is! String || id.isEmpty) {
      throw StateError('Row for $table needs a string id');
    }
    return id;
  }

  static bool _ownedBy(String table, Map<String, dynamic> row, String userId) {
    if (table == SyncTables.profiles) return row['id'] == userId;
    return row['user_id'] == userId;
  }

  /// Mimics `POST /rest/v1/<table>?on_conflict=...` with
  /// `Prefer: resolution=merge-duplicates` and the `set_updated_at` trigger:
  /// updates get the server clock, inserts get it from the column default when
  /// the payload omits `updated_at` (which the sync writer now always does).
  void upsert(String table, List<Map<String, dynamic>> rows) {
    final store = _store(table);
    for (final raw in rows) {
      final row = copyRow(raw);
      final key = keyFor(table, row);
      final existing = store[key];
      if (existing != null) {
        final merged = <String, dynamic>{...existing, ...row};
        if (table != SyncTables.favorites) {
          merged['updated_at'] = fakePgTimestamp(_nextServerTime());
        }
        store[key] = merged;
      } else {
        if (table != SyncTables.favorites) {
          final created = row['created_at'];
          if (created is! String) {
            row['created_at'] = fakePgTimestamp(_nextServerTime());
          }
          final updated = row['updated_at'];
          if (updated is! String) {
            row['updated_at'] = fakePgTimestamp(_nextServerTime());
          }
          _observeTimestamp(row['updated_at']);
        }
        store[key] = row;
      }
    }
  }

  void deleteFavorite({
    required String userId,
    required String foodType,
    required String foodId,
  }) {
    _store(SyncTables.favorites).remove('$userId|$foodType|$foodId');
  }

  /// Seeds a row directly, bypassing the client (server-side job / another
  /// device's writes).
  void seed(String table, Map<String, dynamic> row) {
    final copy = copyRow(row);
    if (table != SyncTables.favorites) {
      final created = copy['created_at'];
      if (created is! String) {
        copy['created_at'] = fakePgTimestamp(_nextServerTime());
      }
      final updated = copy['updated_at'];
      if (updated is! String) {
        copy['updated_at'] = fakePgTimestamp(_nextServerTime());
      }
      _observeTimestamp(copy['updated_at']);
    }
    _store(table)[keyFor(table, copy)] = copy;
  }

  /// Patches an existing row and bumps `updated_at` like the trigger would.
  void patch(String table, String key, Map<String, dynamic> changes) {
    final store = _store(table);
    final existing = store[key];
    if (existing == null) throw StateError('No $table row $key');
    final merged = <String, dynamic>{...existing, ...changes};
    if (table != SyncTables.favorites && !changes.containsKey('updated_at')) {
      merged['updated_at'] = fakePgTimestamp(_nextServerTime());
    }
    store[key] = merged;
  }

  /// Copies of all rows of [table], optionally scoped to [userId] like RLS.
  List<Map<String, dynamic>> rows(String table, {String? userId}) {
    final store = _tables[table];
    if (store == null) return [];
    return [
      for (final row in store.values)
        if (userId == null || _ownedBy(table, row, userId)) copyRow(row),
    ];
  }

  Map<String, dynamic>? rowById(String table, String key) {
    final row = _tables[table]?[key];
    return row == null ? null : copyRow(row);
  }

  int count(String table) => _tables[table]?.length ?? 0;

  void clear() => _tables.clear();
}

class FakeUpsertCall {
  FakeUpsertCall({
    required this.table,
    required this.rows,
    required this.onConflict,
  });

  final String table;
  final List<Map<String, dynamic>> rows;
  final String onConflict;
}

class FakeDeleteFavoriteCall {
  FakeDeleteFavoriteCall({
    required this.userId,
    required this.foodType,
    required this.foodId,
  });

  final String userId;
  final String foodType;
  final String foodId;
}

class FakePullDeltaCall {
  FakePullDeltaCall({
    required this.table,
    required this.cursor,
    required this.limit,
  });

  final String table;
  final String? cursor;
  final int limit;
}

/// Configurable [SyncRemote] fake for engine and controller tests.
class FakeSyncRemote implements SyncRemote {
  FakeSyncRemote(this.backend, {this.userId});

  final FakeSyncBackend backend;

  /// Simulates RLS: when set, only rows owned by this user id are visible.
  /// `null` returns every row in the backend.
  final String? userId;

  final List<FakeUpsertCall> upsertCalls = [];
  final List<FakeDeleteFavoriteCall> deleteFavoriteCalls = [];
  final List<FakePullDeltaCall> pullDeltaCalls = [];
  int pullAllFavoritesCallCount = 0;

  /// One-shot errors: each call pops the first error and throws it.
  final List<Object> upsertErrors = [];
  final List<Object> deleteFavoriteErrors = [];
  final List<Object> pullErrors = [];

  /// Persistent errors: every call throws while set.
  Object? persistentUpsertError;
  Object? persistentDeleteFavoriteError;
  Object? persistentPullError;

  /// Hooks awaited inside the read calls before rows are returned.
  Future<void> Function(String table)? beforePullDelta;
  Future<void> Function()? beforePullAllFavorites;

  void _maybeThrow(List<Object> queued, Object? persistent) {
    if (queued.isNotEmpty) throw queued.removeAt(0);
    if (persistent != null) throw persistent;
  }

  @override
  Future<void> upsert(
    String table,
    List<Map<String, dynamic>> rows, {
    required String onConflict,
  }) async {
    upsertCalls.add(
      FakeUpsertCall(
        table: table,
        rows: [for (final row in rows) FakeSyncBackend.copyRow(row)],
        onConflict: onConflict,
      ),
    );
    _maybeThrow(upsertErrors, persistentUpsertError);
    backend.upsert(table, rows);
  }

  @override
  Future<void> deleteFavorite({
    required String userId,
    required String foodType,
    required String foodId,
  }) async {
    deleteFavoriteCalls.add(
      FakeDeleteFavoriteCall(
        userId: userId,
        foodType: foodType,
        foodId: foodId,
      ),
    );
    _maybeThrow(deleteFavoriteErrors, persistentDeleteFavoriteError);
    backend.deleteFavorite(userId: userId, foodType: foodType, foodId: foodId);
  }

  @override
  Future<List<Map<String, dynamic>>> pullDelta(
    String table, {
    String? cursor,
    required int limit,
  }) async {
    pullDeltaCalls.add(
      FakePullDeltaCall(table: table, cursor: cursor, limit: limit),
    );
    final hook = beforePullDelta;
    if (hook != null) await hook(table);
    _maybeThrow(pullErrors, persistentPullError);

    final cursorTime = cursor == null ? null : DateTime.parse(cursor);
    final rows =
        backend.rows(table, userId: userId).where((row) {
          if (cursorTime == null) return true;
          final raw = row['updated_at'];
          return raw is String && DateTime.parse(raw).isAfter(cursorTime);
        }).toList()..sort((a, b) {
          final aTime = DateTime.parse(a['updated_at'] as String);
          final bTime = DateTime.parse(b['updated_at'] as String);
          final byTime = aTime.compareTo(bTime);
          if (byTime != 0) return byTime;
          return FakeSyncBackend.keyFor(
            table,
            a,
          ).compareTo(FakeSyncBackend.keyFor(table, b));
        });

    return [for (final row in rows.take(limit)) FakeSyncBackend.copyRow(row)];
  }

  @override
  Future<List<Map<String, dynamic>>> pullAllFavorites({
    required int limit,
    int offset = 0,
  }) async {
    pullAllFavoritesCallCount++;
    final hook = beforePullAllFavorites;
    if (hook != null) await hook();
    _maybeThrow(pullErrors, persistentPullError);

    final rows = backend.rows(SyncTables.favorites, userId: userId).toList()
      ..sort(
        (a, b) => FakeSyncBackend.keyFor(
          SyncTables.favorites,
          a,
        ).compareTo(FakeSyncBackend.keyFor(SyncTables.favorites, b)),
      );

    return [
      for (final row in rows.skip(offset).take(limit))
        FakeSyncBackend.copyRow(row),
    ];
  }
}

/// One simulated device: an in-memory [AppDatabase], a [SyncWriter] and a
/// [SyncEngine] wired to [remote].
class TestSyncDevice {
  TestSyncDevice({
    required String userId,
    required FakeSyncRemote remote,
    SyncFailureHandler? onPermanentFailure,
    RefreshSession? refreshSession,
    SignOut? signOut,
    int batchSize = 50,
    int pageSize = 500,
  }) : currentUserId = userId,
       db = AppDatabase.forTesting(NativeDatabase.memory()) {
    writer = SyncWriter(db);
    engine = SyncEngine(
      db: db,
      remote: remote,
      currentUserId: () => currentUserId,
      onPermanentFailure: onPermanentFailure,
      refreshSession: refreshSession,
      signOut: signOut,
      batchSize: batchSize,
      pageSize: pageSize,
    );
  }

  final AppDatabase db;

  /// Read through the engine on every sync, so tests can simulate sign-out by
  /// setting it to `null`.
  String? currentUserId;

  late final SyncWriter writer;
  late final SyncEngine engine;

  Future<void> close() => db.close();
}
