import 'dart:async';
import 'dart:math';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/catalog_sync.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/sync/catalog_remote.dart';
import 'package:kalori/core/sync/sync_remote.dart';

/// Formats a timestamp the way PostgREST renders `timestamptz` (`+00:00`),
/// so cursors are exercised as raw server strings.
String pgTimestamp(DateTime value) {
  final iso = value.toUtc().toIso8601String();
  return iso.replaceFirst('Z', '+00:00');
}

Map<String, dynamic> catalogRow(
  String id, {
  String? name,
  DateTime? updatedAt,
  DateTime? deletedAt,
  String source = 'tkpi',
  double kcal = 100,
  List<Map<String, dynamic>> servings = const [],
}) {
  final ts = pgTimestamp(updatedAt ?? DateTime.utc(2026, 1, 1));
  return {
    'id': id,
    'name': name ?? 'Food $id',
    'brand': null,
    'barcode': null,
    'kcal_100g': kcal,
    'protein_100g': 1,
    'carb_100g': 2,
    'fat_100g': 3,
    'fiber_100g': null,
    'servings': servings,
    'category': null,
    'source': source,
    'verified': false,
    'created_at': ts,
    'updated_at': ts,
    'deleted_at': deletedAt == null ? null : pgTimestamp(deletedAt),
  };
}

class CatalogPullCall {
  CatalogPullCall({
    required this.cursorTs,
    required this.cursorId,
    required this.limit,
  });

  final String? cursorTs;
  final String? cursorId;
  final int limit;
}

/// In-memory [CatalogRemote] that implements the same composite
/// `(updated_at, id)` keyset filter and ordering as [SupabaseCatalogRemote].
class FakeCatalogRemote implements CatalogRemote {
  FakeCatalogRemote({
    this.version = 1,
    Iterable<Map<String, dynamic>> rows = const [],
  }) {
    this.rows.addAll(rows);
  }

  int version;
  final List<Map<String, dynamic>> rows = [];
  final List<CatalogPullCall> pullCalls = [];
  final List<String> returnedRowIds = [];
  int fetchVersionCalls = 0;

  /// One-shot errors: each call pops the first error and throws it.
  final List<Object> fetchVersionErrors = [];
  final List<Object> pullErrors = [];

  /// Persistent errors: every call throws while set.
  Object? persistentFetchVersionError;
  Object? persistentPullError;

  /// Hooks awaited inside the remote calls, e.g. to inspect local state while
  /// a sync is in progress.
  Future<void> Function()? beforeFetchVersion;
  Future<void> Function()? beforePull;

  @override
  Future<int> fetchVersion() async {
    fetchVersionCalls++;
    final hook = beforeFetchVersion;
    if (hook != null) await hook();
    if (fetchVersionErrors.isNotEmpty) throw fetchVersionErrors.removeAt(0);
    final persistent = persistentFetchVersionError;
    if (persistent != null) throw persistent;
    return version;
  }

  @override
  Future<List<Map<String, dynamic>>> pullFoodsPage({
    String? cursorTs,
    String? cursorId,
    int limit = 500,
  }) async {
    pullCalls.add(
      CatalogPullCall(cursorTs: cursorTs, cursorId: cursorId, limit: limit),
    );
    final hook = beforePull;
    if (hook != null) await hook();
    if (pullErrors.isNotEmpty) throw pullErrors.removeAt(0);
    final persistent = persistentPullError;
    if (persistent != null) throw persistent;

    if ((cursorTs == null) != (cursorId == null)) {
      throw ArgumentError('cursorTs and cursorId must be provided together');
    }

    final cursorTime = cursorTs == null
        ? null
        : DateTime.parse(cursorTs).toUtc();
    final filtered =
        rows.where((row) {
          if (cursorTime == null) return true;
          final rowTime = DateTime.parse(row['updated_at'] as String).toUtc();
          final byTime = rowTime.compareTo(cursorTime);
          if (byTime != 0) return byTime > 0;
          return (row['id'] as String).compareTo(cursorId!) > 0;
        }).toList()..sort((a, b) {
          final byTime = DateTime.parse(a['updated_at'] as String)
              .compareTo(DateTime.parse(b['updated_at'] as String));
          if (byTime != 0) return byTime;
          return (a['id'] as String).compareTo(b['id'] as String);
        });

    final page = [
      for (final row in filtered.take(limit)) Map<String, dynamic>.from(row),
    ];
    returnedRowIds.addAll([for (final row in page) row['id'] as String]);
    return page;
  }
}

FoodsGlobalCompanion localFood(String id, String name) {
  return FoodsGlobalCompanion.insert(
    id: id,
    name: name,
    kcal_100g: 100,
    source: FoodSource.tkpi,
  );
}

Future<void> seedLocalVersion(
  AppDatabase db, {
  required int version,
  List<FoodsGlobalCompanion> foods = const [],
}) async {
  if (foods.isNotEmpty) {
    await db.foodDao.upsertGlobalFoods(foods);
  }
  await db.syncDao.setMeta(CatalogMetaKeys.version, version.toString());
  await db
      .into(db.catalogState)
      .insertOnConflictUpdate(
        CatalogStateCompanion.insert(
          id: const Value(1),
          version: Value(version),
          updatedAt: Value(DateTime.utc(2026, 1, 1)),
        ),
      );
}

Future<CatalogStateRow> localState(AppDatabase db) {
  return (db.select(
    db.catalogState,
  )..where((row) => row.id.equals(1))).getSingle();
}

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('unchanged version does nothing (no pull)', () async {
    final remote = FakeCatalogRemote(
      version: 3,
      rows: [catalogRow('remote-1', name: 'Remote Food')],
    );
    await seedLocalVersion(
      db,
      version: 3,
      foods: [localFood('local-1', 'Nasi Putih')],
    );

    final sync = CatalogSync(db: db, remote: remote);
    final result = await sync.sync();

    expect(result.status, CatalogSyncStatus.upToDate);
    expect(result.pulledRows, 0);
    expect(result.version, 3);
    expect(result.error, isNull);
    expect(remote.fetchVersionCalls, 1);
    expect(remote.pullCalls, isEmpty);

    final rows = await db.select(db.foodsGlobal).get();
    expect(rows.map((row) => row.id), ['local-1']);
    expect(await db.syncDao.getMeta(CatalogMetaKeys.version), '3');
    expect((await localState(db)).version, 3);
  });

  test(
    'version bump pulls pages, applies rows, persists cursor and version',
    () async {
      final base = DateTime.utc(2026, 1, 1);
      final remote = FakeCatalogRemote(
        version: 2,
        rows: [
          catalogRow('id-01', name: 'Nasi Putih', updatedAt: base),
          catalogRow('id-02', name: 'Nasi Goreng', updatedAt: base),
          catalogRow(
            'id-03',
            name: 'Tempe Orek',
            updatedAt: base.add(const Duration(seconds: 1)),
          ),
          catalogRow(
            'id-04',
            name: 'Tahu',
            updatedAt: base.add(const Duration(seconds: 1)),
          ),
          catalogRow(
            'id-05',
            name: 'Sambal',
            updatedAt: base.add(const Duration(seconds: 2)),
          ),
        ],
      );
      final sync = CatalogSync(db: db, remote: remote, pageSize: 2);

      final result = await sync.sync();

      expect(result.status, CatalogSyncStatus.updated);
      expect(result.pulledRows, 5);
      expect(result.version, 2);
      expect(result.error, isNull);

      expect(remote.pullCalls, hasLength(3));
      expect(remote.pullCalls[0].cursorTs, isNull);
      expect(remote.pullCalls[0].cursorId, isNull);
      expect(remote.pullCalls[0].limit, 2);
      expect(remote.pullCalls[1].cursorTs, pgTimestamp(base));
      expect(remote.pullCalls[1].cursorId, 'id-02');
      expect(
        remote.pullCalls[2].cursorTs,
        pgTimestamp(base.add(const Duration(seconds: 1))),
      );
      expect(remote.pullCalls[2].cursorId, 'id-04');

      final local = await db.select(db.foodsGlobal).get();
      expect(local.map((row) => row.id).toSet(), {
        'id-01',
        'id-02',
        'id-03',
        'id-04',
        'id-05',
      });
      expect((await db.foodDao.globalFoodById('id-01'))!.name, 'Nasi Putih');
      expect(
        (await db.foodDao.globalFoodById('id-05'))!.source,
        FoodSource.tkpi,
      );

      expect(await db.syncDao.getMeta(CatalogMetaKeys.version), '2');
      expect(
        await db.syncDao.getMeta(CatalogMetaKeys.cursorTs),
        pgTimestamp(base.add(const Duration(seconds: 2))),
      );
      expect(await db.syncDao.getMeta(CatalogMetaKeys.cursorId), 'id-05');
      expect((await localState(db)).version, 2);

      // A second run with the same version is a no-op and does not pull.
      final again = await sync.sync();
      expect(again.status, CatalogSyncStatus.upToDate);
      expect(again.pulledRows, 0);
      expect(again.version, 2);
      expect(remote.fetchVersionCalls, 2);
      expect(remote.pullCalls, hasLength(3));
    },
  );

  test('version bump with no changed rows still advances version', () async {
    final remote = FakeCatalogRemote(version: 2);
    await seedLocalVersion(
      db,
      version: 1,
      foods: [localFood('local-1', 'Nasi Putih')],
    );

    final sync = CatalogSync(db: db, remote: remote);
    final result = await sync.sync();

    expect(result.status, CatalogSyncStatus.updated);
    expect(result.pulledRows, 0);
    expect(result.version, 2);
    expect(await db.syncDao.getMeta(CatalogMetaKeys.version), '2');
    expect((await localState(db)).version, 2);
    expect(await db.select(db.foodsGlobal).get(), hasLength(1));
  });

  test(
    'mid-pull failure keeps the applied cursor and resumes without gaps',
    () async {
      final base = DateTime.utc(2026, 1, 1);
      final remote = FakeCatalogRemote(
        version: 2,
        rows: [
          for (var i = 1; i <= 7; i++)
            catalogRow(
              'row-$i',
              name: 'Remote $i',
              updatedAt: base.add(Duration(seconds: i)),
            ),
        ],
      );
      await seedLocalVersion(
        db,
        version: 1,
        foods: [localFood('legacy', 'Legacy Food')],
      );

      // Fail the second pull call of the first run.
      var pullNumber = 0;
      remote.beforePull = () async {
        pullNumber++;
        if (pullNumber == 2) {
          throw const SyncRemoteException('network down', retryable: true);
        }
      };

      final sync = CatalogSync(db: db, remote: remote, pageSize: 3);
      final first = await sync.sync();

      expect(first.status, CatalogSyncStatus.offline);
      expect(first.pulledRows, 3);
      expect(first.version, 1, reason: 'version must not advance on failure');
      expect(first.error, contains('network down'));

      // Page 1 is committed together with its cursor.
      expect(
        (await db.select(db.foodsGlobal).get()).map((row) => row.id).toSet(),
        {'legacy', 'row-1', 'row-2', 'row-3'},
      );
      expect(
        await db.syncDao.getMeta(CatalogMetaKeys.cursorTs),
        pgTimestamp(base.add(const Duration(seconds: 3))),
      );
      expect(await db.syncDao.getMeta(CatalogMetaKeys.cursorId), 'row-3');
      expect(await db.syncDao.getMeta(CatalogMetaKeys.version), '1');
      expect((await localState(db)).version, 1);
      // The existing catalog stays searchable after the failure.
      expect(
        (await db.foodDao.searchGlobalFoods('legacy')).single.id,
        'legacy',
      );

      // Rerun resumes from the persisted cursor.
      remote.beforePull = null;
      final second = await sync.sync();

      expect(second.status, CatalogSyncStatus.updated);
      expect(second.pulledRows, 4);
      expect(second.version, 2);
      expect(remote.pullCalls, hasLength(4));
      expect(
        remote.pullCalls[2].cursorTs,
        pgTimestamp(base.add(const Duration(seconds: 3))),
      );
      expect(remote.pullCalls[2].cursorId, 'row-3');

      final localIds =
          (await db.select(db.foodsGlobal).get()).map((row) => row.id).toList()
            ..sort();
      expect(localIds, ['legacy', for (var i = 1; i <= 7; i++) 'row-$i']);
      // Every remote row was fetched exactly once across both runs.
      expect(remote.returnedRowIds, hasLength(7));
      expect(remote.returnedRowIds.toSet(), hasLength(7));
      expect(await db.syncDao.getMeta(CatalogMetaKeys.version), '2');
      expect((await localState(db)).version, 2);
    },
  );

  test('pulls all rows when more than a page shares one updated_at', () async {
    final same = DateTime.utc(2026, 2, 2, 12);
    final rows = [
      catalogRow(
        'before',
        name: 'Before',
        updatedAt: same.subtract(const Duration(seconds: 1)),
      ),
      for (var i = 0; i < 12; i++)
        catalogRow(
          'same-${i.toString().padLeft(2, '0')}',
          name: 'Tied $i',
          updatedAt: same,
        ),
      catalogRow(
        'after',
        name: 'After',
        updatedAt: same.add(const Duration(seconds: 1)),
      ),
    ]..shuffle(Random(7));
    final remote = FakeCatalogRemote(version: 2, rows: rows);
    final sync = CatalogSync(db: db, remote: remote, pageSize: 5);

    final result = await sync.sync();

    expect(result.status, CatalogSyncStatus.updated);
    expect(result.pulledRows, 14);
    expect(result.version, 2);
    expect(remote.pullCalls, hasLength(3));
    // Page 1: before + same-00..same-03.
    expect(remote.pullCalls[1].cursorTs, pgTimestamp(same));
    expect(remote.pullCalls[1].cursorId, 'same-03');
    // Page 2: same-04..same-08 (same timestamp, later ids).
    expect(remote.pullCalls[2].cursorTs, pgTimestamp(same));
    expect(remote.pullCalls[2].cursorId, 'same-08');

    final localIds = (await db.select(db.foodsGlobal).get())
        .map((row) => row.id)
        .toSet();
    expect(localIds, {for (final row in rows) row['id'] as String});
    expect(localIds, hasLength(14));
  });

  test(
    'soft-deleted remote rows are mirrored and hidden from search',
    () async {
      final t1 = DateTime.utc(2026, 3, 1);
      final t2 = DateTime.utc(2026, 3, 2);
      final remote = FakeCatalogRemote(
        version: 1,
        rows: [
          catalogRow('nasi', name: 'Nasi Putih', updatedAt: t1, kcal: 130),
          catalogRow('tempe', name: 'Tempe Orek', updatedAt: t1, kcal: 190),
        ],
      );
      final sync = CatalogSync(db: db, remote: remote);

      final first = await sync.sync();
      expect(first.status, CatalogSyncStatus.updated);
      expect(first.version, 1);
      expect((await db.foodDao.searchGlobalFoods('nasi')).single.id, 'nasi');
      expect(await db.syncDao.getMeta(CatalogMetaKeys.cursorId), 'tempe');

      // Server soft-deletes `nasi` and bumps the catalog version.
      final index = remote.rows.indexWhere((row) => row['id'] == 'nasi');
      remote.rows[index] = catalogRow(
        'nasi',
        name: 'Nasi Putih',
        updatedAt: t2,
        deletedAt: t2,
        kcal: 130,
      );
      remote.version = 2;

      final second = await sync.sync();

      expect(second.status, CatalogSyncStatus.updated);
      expect(second.pulledRows, 1);
      expect(second.version, 2);
      // The second pull was a delta after the persisted cursor.
      expect(remote.pullCalls.last.cursorTs, pgTimestamp(t1));
      expect(remote.pullCalls.last.cursorId, 'tempe');

      final tombstone = await db.foodDao.globalFoodById('nasi');
      expect(tombstone, isNotNull);
      // Drift reads DateTime columns back in the local time zone.
      expect(tombstone!.deletedAt!.toUtc(), t2);
      expect(await db.foodDao.searchGlobalFoods('nasi'), isEmpty);
      expect((await db.foodDao.searchGlobalFoods('tempe')).single.id, 'tempe');
    },
  );

  test(
    'offline remote leaves the local catalog and version untouched',
    () async {
      final remote =
          FakeCatalogRemote(
              version: 9,
              rows: [catalogRow('new-row', name: 'New Food')],
            )
            ..persistentFetchVersionError = const SyncRemoteException(
              'network down',
              retryable: true,
            );
      await seedLocalVersion(
        db,
        version: 2,
        foods: [localFood('local-1', 'Nasi Putih')],
      );
      await db.syncDao.setMeta(
        CatalogMetaKeys.cursorTs,
        '2026-01-01T00:00:00+00:00',
      );
      await db.syncDao.setMeta(CatalogMetaKeys.cursorId, 'local-1');

      final sync = CatalogSync(db: db, remote: remote);
      final result = await sync.sync();

      expect(result.status, CatalogSyncStatus.offline);
      expect(result.pulledRows, 0);
      expect(result.version, 2);
      expect(result.error, contains('network down'));
      expect(result.isSuccess, isFalse);
      expect(remote.pullCalls, isEmpty);

      expect((await db.select(db.foodsGlobal).get()).map((row) => row.id), [
        'local-1',
      ]);
      expect(
        (await db.foodDao.searchGlobalFoods('nasi')).single.name,
        'Nasi Putih',
      );
      expect(await db.syncDao.getMeta(CatalogMetaKeys.version), '2');
      expect(
        await db.syncDao.getMeta(CatalogMetaKeys.cursorTs),
        '2026-01-01T00:00:00+00:00',
      );
      expect(await db.syncDao.getMeta(CatalogMetaKeys.cursorId), 'local-1');
      expect((await localState(db)).version, 2);
    },
  );

  test('non-retryable remote failures are reported as failed', () async {
    final remote = FakeCatalogRemote(version: 4)
      ..persistentFetchVersionError = const SyncRemoteException(
        'JWT expired',
        retryable: false,
        statusCode: 401,
      );
    await seedLocalVersion(
      db,
      version: 2,
      foods: [localFood('local-1', 'Nasi Putih')],
    );

    final result = await CatalogSync(db: db, remote: remote).sync();

    expect(result.status, CatalogSyncStatus.failed);
    expect(result.pulledRows, 0);
    expect(result.version, 2);
    expect(result.error, contains('JWT expired'));
    expect(await db.select(db.foodsGlobal).get(), hasLength(1));
    expect(await db.syncDao.getMeta(CatalogMetaKeys.version), '2');
    expect((await localState(db)).version, 2);
  });

  test('local search works during the pull and after it completes', () async {
    final base = DateTime.utc(2026, 4, 1);
    final remote = FakeCatalogRemote(
      version: 2,
      rows: [
        catalogRow('new-1', name: 'Nasi Uduk', updatedAt: base),
        catalogRow(
          'new-2',
          name: 'Soto Ayam',
          updatedAt: base.add(const Duration(seconds: 1)),
        ),
      ],
    );
    await seedLocalVersion(
      db,
      version: 1,
      foods: [localFood('local-1', 'Nasi Putih')],
    );

    List<String>? duringPull;
    remote.beforePull = () async {
      duringPull ??= (await db.foodDao.searchGlobalFoods('nasi'))
          .map((food) => food.name)
          .toList();
    };

    final result = await CatalogSync(db: db, remote: remote).sync();

    expect(result.status, CatalogSyncStatus.updated);
    expect(duringPull, ['Nasi Putih']);
    final after = await db.foodDao.searchGlobalFoods('nasi');
    expect(after.map((food) => food.name), ['Nasi Putih', 'Nasi Uduk']);
  });

  test('concurrent sync calls share one in-flight run', () async {
    final gate = Completer<void>();
    final remote = FakeCatalogRemote(
      version: 2,
      rows: [catalogRow('row-1', name: 'Nasi Putih')],
    )..beforeFetchVersion = () => gate.future;
    final sync = CatalogSync(db: db, remote: remote);

    final first = sync.sync();
    final second = sync.sync();
    gate.complete();
    final results = await Future.wait([first, second]);

    expect(remote.fetchVersionCalls, 1);
    expect(remote.pullCalls, hasLength(1));
    expect(results[0].status, CatalogSyncStatus.updated);
    expect(results[1].status, CatalogSyncStatus.updated);
    expect(results[0].pulledRows, 1);
    expect(results[1].pulledRows, 1);
    expect(results[0].version, 2);
    expect(results[1].version, 2);

    // After completion a new run is allowed again.
    final third = await sync.sync();
    expect(third.status, CatalogSyncStatus.upToDate);
    expect(remote.fetchVersionCalls, 2);
  });
}
