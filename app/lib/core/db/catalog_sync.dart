import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../sync/catalog_remote.dart';
import '../sync/remote_mappers.dart';
import '../sync/sync_remote.dart';
import 'app_database.dart';
import 'dao/sync_dao.dart';
import 'db_dates.dart';

/// Keys of the catalog sync bookkeeping rows in the local `meta` table.
///
/// The cursor is a composite `(updated_at, id)` keyset. Both parts are kept as
/// the raw server strings so they can be sent back verbatim; the `id`
/// tie-breaker is what makes pagination safe when many rows share the same
/// `updated_at`.
abstract final class CatalogMetaKeys {
  /// Version of the catalog whose pull last completed (shared with the
  /// existing [SyncDao.catalogVersionKey]).
  static const String version = SyncDao.catalogVersionKey;

  /// Raw server `updated_at` of the last applied `foods_global` row.
  static const String cursorTs = 'catalog_cursor_ts';

  /// `id` of the last applied `foods_global` row.
  static const String cursorId = 'catalog_cursor_id';
}

/// Outcome category of one [CatalogSync.sync] call.
enum CatalogSyncStatus {
  /// Remote and local catalog versions already match; nothing was pulled.
  upToDate,

  /// Rows and/or the local version marker were updated from the remote.
  updated,

  /// The remote failed with a retryable error (network down, timeout, 5xx).
  /// Locally applied pages and their cursor stay committed; the app keeps
  /// using the existing catalog.
  offline,

  /// The remote rejected the request or returned malformed data (auth/RLS,
  /// missing `catalog_state`, bad payload). Retrying immediately won't help.
  failed,
}

/// Outcome of one [CatalogSync.sync] call.
@immutable
class CatalogSyncResult {
  const CatalogSyncResult({
    required this.status,
    required this.pulledRows,
    required this.version,
    this.error,
  });

  final CatalogSyncStatus status;

  /// Number of `foods_global` rows applied to the local database during this
  /// call, including pages committed before a mid-pull failure.
  final int pulledRows;

  /// Catalog version after the run. On [CatalogSyncStatus.upToDate] and
  /// [CatalogSyncStatus.updated] this equals the remote
  /// `catalog_state.version`; on failure it is the last locally committed
  /// version (may be `null` before the first completed sync).
  final int? version;

  /// Diagnostic message when [status] is `offline` or `failed`.
  final String? error;

  bool get isSuccess =>
      status == CatalogSyncStatus.upToDate ||
      status == CatalogSyncStatus.updated;

  @override
  String toString() =>
      'CatalogSyncResult(status: ${status.name}, pulledRows: $pulledRows, '
      'version: $version${error == null ? '' : ', error: $error'})';
}

/// Versioned delta pull of the shared food catalog (`tech-stack.md` §7.5,
/// T1.4).
///
/// One [sync] call:
///  1. fetches `catalog_state.version`; any failure returns an `offline` or
///     `failed` result without touching the local catalog;
///  2. does nothing when the local `catalog_version` and the local
///     `catalog_state` row already match the remote version;
///  3. otherwise pulls `foods_global` page by page with a composite
///     `(updated_at, id)` keyset cursor. Each page is applied in one Drift
///     transaction together with the new cursor, so a failure mid-pull keeps
///     every fully applied page and resumes from its last row;
///  4. only after the final short/empty page writes the local
///     `catalog_version` and upserts the local `catalog_state` row (id = 1).
///
/// The class is free of Riverpod and network construction so it can be driven
/// by a fake [CatalogRemote] and an in-memory [AppDatabase] in tests.
class CatalogSync {
  CatalogSync({
    required this.db,
    required this.remote,
    this.pageSize = defaultPageSize,
  }) : assert(pageSize > 0);

  /// Page size for catalog pulls (T1.4).
  static const int defaultPageSize = 500;

  final AppDatabase db;
  final CatalogRemote remote;
  final int pageSize;

  Future<CatalogSyncResult>? _activeRun;

  /// Runs one catalog sync.
  ///
  /// Concurrent calls on the same instance share the in-flight run instead of
  /// issuing duplicate requests. Never throws for remote or payload failures;
  /// those are reported through [CatalogSyncResult.status].
  Future<CatalogSyncResult> sync() {
    final active = _activeRun;
    if (active != null) return active;

    final run = _run();
    _activeRun = run;
    return run.whenComplete(() {
      if (identical(_activeRun, run)) _activeRun = null;
    });
  }

  Future<CatalogSyncResult> _run() async {
    int? localVersion;
    try {
      localVersion = await _readLocalVersion();
    } catch (error) {
      return _failure(error, pulledRows: 0, localVersion: null);
    }

    final int remoteVersion;
    try {
      remoteVersion = await remote.fetchVersion();
    } catch (error) {
      return _failure(error, pulledRows: 0, localVersion: localVersion);
    }

    var pulledRows = 0;
    try {
      final state = await _readLocalState();
      final metaVersion = await _readMetaVersion();
      if (metaVersion == remoteVersion &&
          state != null &&
          state.version == remoteVersion) {
        return CatalogSyncResult(
          status: CatalogSyncStatus.upToDate,
          pulledRows: 0,
          version: remoteVersion,
        );
      }

      var cursorTs = await db.syncDao.getMeta(CatalogMetaKeys.cursorTs);
      var cursorId = await db.syncDao.getMeta(CatalogMetaKeys.cursorId);
      if (cursorTs == null ||
          cursorId == null ||
          DateTime.tryParse(cursorTs) == null) {
        // A missing half or a corrupt timestamp cannot be sent as a keyset;
        // restart from the beginning (upserts are idempotent) instead of
        // risking skipped rows.
        cursorTs = null;
        cursorId = null;
      }

      while (true) {
        final page = await remote.pullFoodsPage(
          cursorTs: cursorTs,
          cursorId: cursorId,
          limit: pageSize,
        );
        if (page.isEmpty) break;

        final parsed = _CatalogPage.fromRemote(page);
        if (!parsed.lastKey.isAfter(cursorTs, cursorId)) {
          // The page did not move past the cursor (misbehaving server or
          // filter). Stop instead of looping forever.
          throw FormatException(
            'Catalog page did not advance past cursor '
            '(${parsed.lastTs}, ${parsed.lastId})',
          );
        }

        await db.transaction(() async {
          await db.foodDao.upsertGlobalFoods(parsed.companions);
          await db.syncDao.setMeta(CatalogMetaKeys.cursorTs, parsed.lastTs);
          await db.syncDao.setMeta(CatalogMetaKeys.cursorId, parsed.lastId);
        });

        pulledRows += parsed.companions.length;
        cursorTs = parsed.lastTs;
        cursorId = parsed.lastId;

        if (page.length < pageSize) break;
      }

      await db.transaction(() async {
        await db.syncDao.setMeta(
          CatalogMetaKeys.version,
          remoteVersion.toString(),
        );
        await db
            .into(db.catalogState)
            .insertOnConflictUpdate(
              CatalogStateCompanion.insert(
                id: const Value(1),
                version: Value(remoteVersion),
                updatedAt: Value(nowUtc()),
              ),
            );
      });

      return CatalogSyncResult(
        status: CatalogSyncStatus.updated,
        pulledRows: pulledRows,
        version: remoteVersion,
      );
    } catch (error) {
      return _failure(
        error,
        pulledRows: pulledRows,
        localVersion: localVersion,
      );
    }
  }

  Future<int?> _readMetaVersion() async {
    final raw = await db.syncDao.getMeta(CatalogMetaKeys.version);
    if (raw == null) return null;
    return int.tryParse(raw);
  }

  Future<CatalogStateRow?> _readLocalState() {
    return (db.select(
      db.catalogState,
    )..where((row) => row.id.equals(1))).getSingleOrNull();
  }

  Future<int?> _readLocalVersion() async {
    final metaVersion = await _readMetaVersion();
    if (metaVersion != null) return metaVersion;
    final state = await _readLocalState();
    return state?.version;
  }

  CatalogSyncResult _failure(
    Object error, {
    required int pulledRows,
    required int? localVersion,
  }) {
    final failure = toSyncRemoteException(error);
    return CatalogSyncResult(
      status: failure.retryable
          ? CatalogSyncStatus.offline
          : CatalogSyncStatus.failed,
      pulledRows: pulledRows,
      version: localVersion,
      error: failure.message,
    );
  }
}

/// A page of remote `foods_global` rows converted to local companions plus the
/// greatest `(updated_at, id)` key on the page (the next cursor).
class _CatalogPage {
  const _CatalogPage({required this.companions, required this.lastKey});

  factory _CatalogPage.fromRemote(List<Map<String, dynamic>> rows) {
    final companions = <FoodsGlobalCompanion>[];
    _CatalogKey? lastKey;
    for (final json in rows) {
      final companion = foodGlobalCompanionFromRemote(json);
      final rawTs = json['updated_at'];
      if (rawTs is! String) {
        throw FormatException(
          'Expected a timestamp string for foods_global.updated_at',
          rawTs,
        );
      }
      final key = _CatalogKey(
        time: companion.updatedAt.value,
        ts: rawTs,
        id: companion.id.value,
      );
      companions.add(companion);
      if (lastKey == null || key.compareTo(lastKey) > 0) {
        lastKey = key;
      }
    }
    if (lastKey == null) {
      throw const FormatException('Empty catalog page');
    }
    return _CatalogPage(companions: companions, lastKey: lastKey);
  }

  final List<FoodsGlobalCompanion> companions;
  final _CatalogKey lastKey;

  String get lastTs => lastKey.ts;
  String get lastId => lastKey.id;
}

/// Composite `(updated_at, id)` keyset key.
class _CatalogKey implements Comparable<_CatalogKey> {
  const _CatalogKey({required this.time, required this.ts, required this.id});

  final DateTime time;
  final String ts;
  final String id;

  /// Whether this key is strictly after `(cursorTs, cursorId)`.
  bool isAfter(String? cursorTs, String? cursorId) {
    if (cursorTs == null || cursorId == null) return true;
    final cursorTime = DateTime.tryParse(cursorTs);
    if (cursorTime == null) return true;
    final byTime = time.compareTo(cursorTime.toUtc());
    if (byTime != 0) return byTime > 0;
    return id.compareTo(cursorId) > 0;
  }

  @override
  int compareTo(_CatalogKey other) {
    final byTime = time.compareTo(other.time);
    if (byTime != 0) return byTime;
    return id.compareTo(other.id);
  }
}
