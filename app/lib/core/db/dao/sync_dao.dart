import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../app_database.dart';
import '../enums.dart';
import '../tables.dart';

part 'sync_dao.g.dart';

/// Local bookkeeping for sync: the `meta` key/value store, the pull cursors and
/// the outbox.
///
/// This DAO only stores and reads rows. Pushing, pulling and retry decisions
/// belong to `core/sync` (T1.3).
@DriftAccessor(tables: [Meta, SyncCursors, Outbox])
class SyncDao extends DatabaseAccessor<AppDatabase> with _$SyncDaoMixin {
  SyncDao(super.db);

  static const Uuid _uuid = Uuid();

  /// Keys used by the rest of the app, kept in one place to avoid typos.
  static const String catalogVersionKey = 'catalog_version';

  Future<String?> getMeta(String key) async {
    final query = select(meta)..where((row) => row.key.equals(key));
    final row = await query.getSingleOrNull();
    return row?.value;
  }

  Future<void> setMeta(String key, String value) {
    return into(meta)
        .insertOnConflictUpdate(MetaCompanion.insert(key: key, value: value));
  }

  Future<void> removeMeta(String key) {
    return (delete(meta)..where((row) => row.key.equals(key))).go();
  }

  /// Last `updated_at` pulled for [tableName], as the server formatted it.
  Future<String?> getCursor(String tableName) async {
    final query = select(syncCursors)
      ..where((row) => row.table_name.equals(tableName));
    final row = await query.getSingleOrNull();
    return row?.cursorTs;
  }

  Future<void> setCursor(String tableName, String cursorTs) {
    return into(syncCursors).insertOnConflictUpdate(
      SyncCursorsCompanion.insert(table_name: tableName, cursorTs: cursorTs),
    );
  }

  /// Queues a write for the push worker.
  ///
  /// [payload] is the JSON body PostgREST should receive; the id is a UUIDv7 so
  /// rows created in the same second still have a stable order.
  Future<OutboxItem> enqueueOutbox({
    required String tableName,
    required String rowId,
    required OutboxOp op,
    String payload = '{}',
    String? id,
  }) async {
    final outboxId = id ?? _uuid.v7();

    await into(outbox).insert(
      OutboxCompanion.insert(
        id: outboxId,
        table_name: tableName,
        rowId: rowId,
        op: op,
        payload: Value(payload),
      ),
    );

    final query = select(outbox)..where((row) => row.id.equals(outboxId));
    return query.getSingle();
  }

  /// Oldest pending writes first, at most [limit] of them.
  Future<List<OutboxItem>> outboxBatch({int limit = 50}) {
    return (select(outbox)
          ..orderBy([
            (row) => OrderingTerm.asc(row.createdAt),
            (row) => OrderingTerm.asc(row.id),
          ])
          ..limit(limit))
        .get();
  }
}
