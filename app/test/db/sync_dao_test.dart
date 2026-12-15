import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/dao/sync_dao.dart';
import 'package:kalori/core/db/enums.dart';

import 'test_database.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = openTestDatabase();
  });

  tearDown(() async {
    await db.close();
  });

  test('meta values can be read, overwritten and removed', () async {
    expect(await db.syncDao.getMeta(SyncDao.catalogVersionKey), isNull);

    await db.syncDao.setMeta(SyncDao.catalogVersionKey, '1');
    expect(await db.syncDao.getMeta(SyncDao.catalogVersionKey), '1');

    await db.syncDao.setMeta(SyncDao.catalogVersionKey, '2');
    expect(await db.syncDao.getMeta(SyncDao.catalogVersionKey), '2');

    await db.syncDao.removeMeta(SyncDao.catalogVersionKey);
    expect(await db.syncDao.getMeta(SyncDao.catalogVersionKey), isNull);
  });

  test('sync cursors are stored per table', () async {
    expect(await db.syncDao.getCursor('entries'), isNull);

    await db.syncDao.setCursor('entries', '2026-01-01T00:00:00+00:00');
    await db.syncDao.setCursor('weight_logs', '2026-01-02T00:00:00+00:00');
    await db.syncDao.setCursor('entries', '2026-01-03T00:00:00+00:00');

    expect(await db.syncDao.getCursor('entries'), '2026-01-03T00:00:00+00:00');
    expect(
      await db.syncDao.getCursor('weight_logs'),
      '2026-01-02T00:00:00+00:00',
    );
    expect(await db.select(db.syncCursors).get(), hasLength(2));
  });

  test('enqueueOutbox stores the row and its payload', () async {
    final item = await db.syncDao.enqueueOutbox(
      tableName: 'entries',
      rowId: 'entry-1',
      op: OutboxOp.insert,
      payload: '{"id":"entry-1"}',
    );

    expect(item.table_name, 'entries');
    expect(item.rowId, 'entry-1');
    expect(item.op, OutboxOp.insert);
    expect(item.payload, '{"id":"entry-1"}');
    expect(item.attempts, 0);
    expect(item.lastError, isNull);
    expect(item.createdAt, isNotNull);
  });

  test('enqueueOutbox defaults to an empty JSON payload', () async {
    final item = await db.syncDao.enqueueOutbox(
      tableName: 'weight_logs',
      rowId: 'weight-1',
      op: OutboxOp.delete,
    );

    expect(item.payload, '{}');
  });

  test('outboxBatch returns the oldest rows first, up to the limit', () async {
    for (final id in ['a', 'b', 'c']) {
      await db.syncDao.enqueueOutbox(
        tableName: 'entries',
        rowId: 'entry-$id',
        op: OutboxOp.insert,
        id: id,
      );
    }

    final batch = await db.syncDao.outboxBatch();
    expect(batch.map((item) => item.id), ['a', 'b', 'c']);

    final limited = await db.syncDao.outboxBatch(limit: 2);
    expect(limited.map((item) => item.id), ['a', 'b']);
  });

  test('outbox ids are UUIDv7 by default', () async {
    final item = await db.syncDao.enqueueOutbox(
      tableName: 'entries',
      rowId: 'entry-1',
      op: OutboxOp.insert,
    );

    expect(item.id[14], '7');
  });

  test('the outbox stores the op as Postgres text', () async {
    await db.syncDao.enqueueOutbox(
      tableName: 'entries',
      rowId: 'entry-1',
      op: OutboxOp.delete,
    );

    final row = await db
        .customSelect('select op, table_name from outbox')
        .getSingle();
    expect(row.read<String>('op'), 'delete');
    expect(row.read<String>('table_name'), 'entries');
  });
}
