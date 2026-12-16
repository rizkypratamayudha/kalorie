import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/sync/remote_mappers.dart';
import 'package:kalori/core/sync/sync_tables.dart';
import 'package:kalori/core/sync/sync_writer.dart';

import '../sync/fake_sync_remote.dart';

const String _user = 'user-1';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  test('addActivity computes burn and queues an insert payload', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final writer = SyncWriter(db);

    final row = await writer.addActivity(
      userId: _user,
      activityName: 'Lari',
      met: 8.0,
      durationMin: 30,
      weightKg: 70,
      loggedDate: DateTime(2026, 12, 16),
    );

    expect(row.kcalBurned, 280);
    expect(row.loggedDate, '2026-12-16');
    expect(row.deletedAt, isNull);

    final outbox = await db.select(db.outbox).get();
    expect(outbox, hasLength(1));
    expect(outbox.single.table_name, SyncTables.activities);
    expect(outbox.single.rowId, row.id);
    expect(outbox.single.op, OutboxOp.insert);
    final payload = jsonDecode(outbox.single.payload) as Map<String, dynamic>;
    expect(payload['id'], row.id);
    expect(payload['user_id'], _user);
    expect(payload['activity_name'], 'Lari');
    expect(payload['met'], 8.0);
    expect(payload['duration_min'], 30);
    expect(payload['weight_kg'], 70.0);
    expect(payload['kcal_burned'], 280);
    expect(payload['logged_date'], '2026-12-16');
    expect(payload.containsKey('updated_at'), isFalse);
  });

  test('softDeleteActivity marks the row deleted and queues a tombstone', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final writer = SyncWriter(db);

    final row = await writer.addActivity(
      userId: _user,
      activityName: 'Yoga',
      met: 2.5,
      durationMin: 60,
      weightKg: 60,
      loggedDate: DateTime(2026, 12, 16),
    );
    await db.delete(db.outbox).go();

    expect(await writer.softDeleteActivity(row.id), isTrue);
    expect(await writer.softDeleteActivity(row.id), isFalse);

    final deleted = await db.activityDao.activityById(row.id);
    expect(deleted.deletedAt, isNotNull);

    final outbox = await db.select(db.outbox).get();
    expect(outbox, hasLength(1));
    expect(outbox.single.op, OutboxOp.delete);
    final payload = jsonDecode(outbox.single.payload) as Map<String, dynamic>;
    expect(payload['deleted_at'], isNotNull);
  });

  test('restoreActivity clears deleted_at and queues an update payload', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final writer = SyncWriter(db);

    final row = await writer.addActivity(
      userId: _user,
      activityName: 'Yoga',
      met: 2.5,
      durationMin: 60,
      weightKg: 60,
      loggedDate: DateTime(2026, 12, 16),
    );
    await writer.softDeleteActivity(row.id);
    await db.delete(db.outbox).go();

    final restored = await writer.restoreActivity(row.id);
    expect(restored, isNotNull);
    expect(restored!.deletedAt, isNull);
    expect(await writer.restoreActivity('missing-id'), isNull);

    final outbox = await db.select(db.outbox).get();
    expect(outbox, hasLength(1));
    expect(outbox.single.op, OutboxOp.update);
    final payload = jsonDecode(outbox.single.payload) as Map<String, dynamic>;
    expect(payload['deleted_at'], isNull);
  });

  test('activitiesForDate returns live rows for one user and day only', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final writer = SyncWriter(db);
    final day = DateTime(2026, 12, 16);

    final first = await writer.addActivity(
      userId: _user,
      activityName: 'Jalan cepat',
      met: 4.3,
      durationMin: 30,
      weightKg: 70,
      loggedDate: day,
    );
    final second = await writer.addActivity(
      userId: _user,
      activityName: 'Bersepeda',
      met: 6.8,
      durationMin: 45,
      weightKg: 70,
      loggedDate: day,
    );
    await writer.addActivity(
      userId: _user,
      activityName: 'Lari',
      met: 8,
      durationMin: 20,
      weightKg: 70,
      loggedDate: DateTime(2026, 12, 15),
    );
    await writer.addActivity(
      userId: 'other-user',
      activityName: 'Renang',
      met: 5.8,
      durationMin: 30,
      weightKg: 65,
      loggedDate: day,
    );
    await writer.softDeleteActivity(first.id);

    final rows = await db.activityDao.activitiesForDate(_user, day);
    expect(rows.map((row) => row.id), [second.id]);
  });

  test('remote mappers preserve activity fields', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final row = await db.activityDao.addActivity(
      userId: _user,
      activityName: 'Lompat tali',
      met: 10,
      durationMin: 15,
      weightKg: 65.5,
      loggedDate: DateTime(2026, 12, 16),
      id: 'activity-1',
    );

    final json = activityToRemoteJson(row);
    expect(json['activity_name'], 'Lompat tali');
    expect(json['met'], 10.0);
    expect(json['duration_min'], 15);
    expect(json['weight_kg'], 65.5);
    expect(json['kcal_burned'], row.kcalBurned);
    expect(json['logged_date'], '2026-12-16');

    final remote = <String, dynamic>{
      ...json,
      'updated_at': '2026-12-16T10:00:00+00:00',
    };
    final companion = activityCompanionFromRemote(remote);
    expect(companion.id.value, 'activity-1');
    expect(companion.activityName.value, 'Lompat tali');
    expect(companion.durationMin.value, 15);
    expect(companion.kcalBurned.value, row.kcalBurned);
    expect(companion.updatedAt.value, DateTime.utc(2026, 12, 16, 10));
  });

  test('two devices converge for activity inserts and deletes', () async {
    final backend = FakeSyncBackend();
    final remoteA = FakeSyncRemote(backend, userId: _user);
    final remoteB = FakeSyncRemote(backend, userId: _user);
    final a = TestSyncDevice(userId: _user, remote: remoteA);
    final b = TestSyncDevice(userId: _user, remote: remoteB);
    addTearDown(() async {
      await a.close();
      await b.close();
    });

    final row = await a.writer.addActivity(
      userId: _user,
      activityName: 'Berenang',
      met: 5.8,
      durationMin: 40,
      weightKg: 68,
      loggedDate: DateTime(2026, 12, 16),
    );
    await a.engine.sync();
    await b.engine.sync();

    final pulled = await b.db.activityDao.activitiesForDate(
      _user,
      DateTime(2026, 12, 16),
    );
    expect(pulled, hasLength(1));
    expect(pulled.single.id, row.id);
    expect(pulled.single.kcalBurned, row.kcalBurned);

    await a.writer.softDeleteActivity(row.id);
    await a.engine.sync();
    await b.engine.sync();

    expect(
      await b.db.activityDao.activitiesForDate(_user, DateTime(2026, 12, 16)),
      isEmpty,
    );
  });
}
