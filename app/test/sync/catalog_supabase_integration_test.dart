import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/config/app_config.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/catalog_sync.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/sync/catalog_remote.dart';
import 'package:kalori/core/sync/remote_mappers.dart';
import 'package:kalori/core/sync/sync_remote.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

class _MemoryAsyncStorage implements GotrueAsyncStorage {
  final Map<String, String> _values = {};

  @override
  Future<String?> getItem({required String key}) async => _values[key];

  @override
  Future<void> setItem({required String key, required String value}) async {
    _values[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    _values.remove(key);
  }
}

/// Wraps a [CatalogRemote] and fails one configured pull call with a
/// retryable error, to exercise resume against the real PostgREST stack.
class _FlakyCatalogRemote implements CatalogRemote {
  _FlakyCatalogRemote(this._inner, {this.failOnPullCall});

  final CatalogRemote _inner;
  int? failOnPullCall;
  int pullCalls = 0;

  @override
  Future<int> fetchVersion() => _inner.fetchVersion();

  @override
  Future<List<Map<String, dynamic>>> pullFoodsPage({
    String? cursorTs,
    String? cursorId,
    int limit = 500,
  }) async {
    pullCalls++;
    if (failOnPullCall != null && pullCalls == failOnPullCall) {
      throw const SyncRemoteException('simulated outage', retryable: true);
    }
    return _inner.pullFoodsPage(
      cursorTs: cursorTs,
      cursorId: cursorId,
      limit: limit,
    );
  }
}

const int _initialRowCount = 625;
const String _testPrefix = 'cat-test-';

Map<String, dynamic> _foodRow({
  required String id,
  required String name,
  required String updatedAt,
  double kcal = 150.5,
  bool verified = true,
}) {
  return {
    'id': id,
    'name': name,
    'brand': 'Test Brand',
    'barcode': null,
    'kcal_100g': kcal,
    'protein_100g': 5,
    'carb_100g': 20,
    'fat_100g': 3.5,
    'fiber_100g': 1.5,
    'servings': [
      {'label': 'porsi', 'grams': 100},
    ],
    'category': 'cat-test',
    'source': 'tkpi',
    'verified': verified,
    'created_at': updatedAt,
    'updated_at': updatedAt,
    'deleted_at': null,
  };
}

Future<CatalogStateRow> _localState(AppDatabase db) {
  return (db.select(
    db.catalogState,
  )..where((row) => row.id.equals(1))).getSingle();
}

/// Catalog sync against the local Supabase stack.
///
/// Skipped unless `CATALOG_LOCAL_TEST=1` is set, so the regular `flutter test`
/// run (and CI) never needs Docker or network access.
///
/// Requires `SUPABASE_SERVICE_KEY` (the local service_role key, never hardcoded
/// here) for seeding and cleanup. The sync itself runs with the signed-in
/// publishable-key client, like the app. All seeded rows use the `cat-test-`
/// name prefix; cleanup deletes those rows, restores `catalog_state` to
/// `id = 1, version = 1` and removes the temporary test user.
void main() {
  final runLocal = Platform.environment['CATALOG_LOCAL_TEST'] == '1';

  group(
    'catalog sync against local Supabase',
    () {
      final url =
          Platform.environment['CATALOG_TEST_SUPABASE_URL'] ??
          AppConfig.supabaseUrl;
      final publishableKey =
          Platform.environment['CATALOG_TEST_SUPABASE_KEY'] ??
          AppConfig.supabasePublishableKey;
      final serviceKey = Platform.environment['SUPABASE_SERVICE_KEY'] ?? '';

      const password = 'cat-test-password-123';
      const uuid = Uuid();
      final trackedIds = <String>{};

      late SupabaseClient service;
      late SupabaseClient client;
      late AppDatabase db;
      String? userId;
      var initialized = false;

      Future<void> cleanup() async {
        if (!initialized) return;
        final errors = <Object>[];

        try {
          await service
              .from('foods_global')
              .delete()
              .like('name', '$_testPrefix%');
          final ids = trackedIds.toList();
          trackedIds.clear();
          for (var i = 0; i < ids.length; i += 100) {
            final end = i + 100 < ids.length ? i + 100 : ids.length;
            await service
                .from('foods_global')
                .delete()
                .inFilter('id', ids.sublist(i, end));
          }
        } catch (error) {
          errors.add(error);
        }

        try {
          await service.from('catalog_state').upsert({
            'id': 1,
            'version': 1,
          }, onConflict: 'id');
        } catch (error) {
          errors.add(error);
        }

        try {
          final uid = userId;
          if (uid != null) {
            await service.auth.admin.deleteUser(uid);
            userId = null;
          }
        } catch (error) {
          errors.add(error);
        }

        await db.close();
        await client.dispose();
        await service.dispose();

        if (errors.isNotEmpty) {
          fail('Catalog integration cleanup failed: $errors');
        }
      }

      setUpAll(() async {
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
        if (serviceKey.isEmpty) {
          throw StateError(
            'SUPABASE_SERVICE_KEY must be set when CATALOG_LOCAL_TEST=1',
          );
        }

        AuthClientOptions authOptions() => AuthClientOptions(
          autoRefreshToken: false,
          pkceAsyncStorage: _MemoryAsyncStorage(),
        );

        service = SupabaseClient(url, serviceKey, authOptions: authOptions());
        client = SupabaseClient(
          url,
          publishableKey,
          authOptions: authOptions(),
        );
        db = AppDatabase.forTesting(NativeDatabase.memory());
        initialized = true;

        // Clean up leftovers of an interrupted earlier run before seeding.
        await service
            .from('foods_global')
            .delete()
            .like('name', '$_testPrefix%');
        await service.from('catalog_state').upsert({
          'id': 1,
          'version': 1,
        }, onConflict: 'id');

        final email =
            'cat-test-${DateTime.now().microsecondsSinceEpoch}@example.com';
        final signUp = await client.auth.signUp(
          email: email,
          password: password,
        );
        if (signUp.session == null) {
          await client.auth.signInWithPassword(
            email: email,
            password: password,
          );
        }
        userId = client.auth.currentUser!.id;
      });

      tearDownAll(cleanup);

      test('initial pull, delta and resume over PostgREST keyset pages', () async {
        // Drift stores DateTime columns with second precision, so keep the
        // test timestamps on whole seconds; the raw server strings (with
        // microseconds when PostgREST formats them) still drive the cursor.
        final now = DateTime.now().toUtc();
        final clock = DateTime.utc(
          now.year,
          now.month,
          now.day,
          now.hour,
          now.minute,
          now.second,
        );
        final initialTs = clock.add(const Duration(seconds: 2));
        final deltaTs = clock.add(const Duration(seconds: 3));
        final resumeTs = clock.add(const Duration(seconds: 4));
        final initialIso = formatTimestamp(initialTs);
        final deltaIso = formatTimestamp(deltaTs);
        final resumeIso = formatTimestamp(resumeTs);

        // ---- Seed remote: 625 rows sharing one updated_at -----------------
        final initialIds = <String>[];
        final initialRows = <Map<String, dynamic>>[];
        for (var i = 0; i < _initialRowCount; i++) {
          final id = uuid.v4();
          initialIds.add(id);
          trackedIds.add(id);
          initialRows.add(
            _foodRow(
              id: id,
              name: '$_testPrefix${i.toString().padLeft(4, '0')}',
              updatedAt: initialIso,
              kcal: 100.0 + i,
              verified: i.isEven,
            ),
          );
        }
        for (var i = 0; i < initialRows.length; i += 250) {
          final end = i + 250 < initialRows.length
              ? i + 250
              : initialRows.length;
          await service
              .from('foods_global')
              .insert(initialRows.sublist(i, end));
        }

        // Prove the server really returns one identical timestamp for all of
        // them, so page 2+ can only succeed via the (updated_at, id) keyset.
        final storedSample = await service
            .from('foods_global')
            .select('updated_at')
            .inFilter('id', initialIds.take(50).toList());
        expect(
          storedSample.map((row) => row['updated_at']).toSet(),
          hasLength(1),
          reason: 'all seeded rows must share one updated_at',
        );

        await service.from('catalog_state').update({'version': 2}).eq('id', 1);

        // ---- Phase 1: initial full pull with pageSize 500 -----------------
        final remote = SupabaseCatalogRemote(client);
        expect(await remote.fetchVersion(), 2);

        final sync = CatalogSync(db: db, remote: remote);
        final first = await sync.sync();

        expect(first.status, CatalogSyncStatus.updated);
        expect(first.version, 2);
        expect(first.pulledRows, greaterThanOrEqualTo(_initialRowCount));

        final localAfterFirst = await db.select(db.foodsGlobal).get();
        final localIdsAfterFirst = {for (final row in localAfterFirst) row.id};
        expect(
          initialIds.where((id) => !localIdsAfterFirst.contains(id)),
          isEmpty,
          reason: 'every seeded row must be pulled exactly once',
        );
        expect(
          localAfterFirst.where((row) => row.name.startsWith(_testPrefix)),
          hasLength(_initialRowCount),
        );

        final spotId = initialIds[42];
        final spot = localAfterFirst.firstWhere((row) => row.id == spotId);
        expect(spot.name, '${_testPrefix}0042');
        expect(spot.brand, 'Test Brand');
        expect(spot.barcode, isNull);
        expect(spot.kcal_100g, 142.0);
        expect(spot.protein_100g, 5.0);
        expect(spot.carb_100g, 20.0);
        expect(spot.fat_100g, 3.5);
        expect(spot.fiber_100g, 1.5);
        expect(jsonDecode(spot.servings), [
          {'label': 'porsi', 'grams': 100},
        ]);
        expect(spot.category, 'cat-test');
        expect(spot.source, FoodSource.tkpi);
        expect(spot.verified, isTrue);
        expect(spot.updatedAt.toUtc(), initialTs);
        expect(spot.deletedAt, isNull);

        expect(await db.syncDao.getMeta(CatalogMetaKeys.version), '2');
        expect((await _localState(db)).version, 2);

        final cursorTs = await db.syncDao.getMeta(CatalogMetaKeys.cursorTs);
        final cursorId = await db.syncDao.getMeta(CatalogMetaKeys.cursorId);
        expect(cursorTs, isNotNull);
        expect(cursorId, isNotNull);
        final remoteLast = await service
            .from('foods_global')
            .select('id, updated_at')
            .order('updated_at', ascending: false)
            .order('id', ascending: false)
            .limit(1)
            .single();
        expect(cursorId, remoteLast['id']);
        expect(
          DateTime.parse(cursorTs!).toUtc(),
          DateTime.parse(remoteLast['updated_at'] as String).toUtc(),
        );

        // Local search works right after the pull.
        expect(
          (await db.foodDao.searchGlobalFoods('${_testPrefix}0042')).single.id,
          spotId,
        );

        // Same version is a no-op.
        final noop = await sync.sync();
        expect(noop.status, CatalogSyncStatus.upToDate);
        expect(noop.pulledRows, 0);
        expect(noop.version, 2);

        // ---- Phase 2: delta with update, soft delete and insert -----------
        final updatedId = initialIds[10];
        final deletedId = initialIds[11];
        final deletedName = '${_testPrefix}0011';
        final addedId = uuid.v4();
        trackedIds.add(addedId);

        // All three changes share deltaTs, exercising the id tie-breaker in
        // the delta page too.
        await service
            .from('foods_global')
            .update({
              'name': 'cat-test-updated',
              'kcal_100g': 222.5,
              'verified': false,
              'updated_at': deltaIso,
            })
            .eq('id', updatedId);
        await service
            .from('foods_global')
            .update({'deleted_at': deltaIso, 'updated_at': deltaIso})
            .eq('id', deletedId);
        await service
            .from('foods_global')
            .insert(
              _foodRow(
                id: addedId,
                name: 'cat-test-delta-added',
                updatedAt: deltaIso,
                kcal: 99.0,
              ),
            );
        await service.from('catalog_state').update({'version': 3}).eq('id', 1);

        final delta = await sync.sync();
        expect(delta.status, CatalogSyncStatus.updated);
        expect(delta.version, 3);
        expect(
          delta.pulledRows,
          3,
          reason: 'only the three changed rows are in the delta',
        );

        final updatedLocal = await db.foodDao.globalFoodById(updatedId);
        expect(updatedLocal!.name, 'cat-test-updated');
        expect(updatedLocal.kcal_100g, 222.5);
        expect(updatedLocal.verified, isFalse);
        expect(updatedLocal.updatedAt.toUtc(), deltaTs);
        expect(
          (await db.foodDao.searchGlobalFoods('cat-test-updated')).single.id,
          updatedId,
        );

        final addedLocal = await db.foodDao.globalFoodById(addedId);
        expect(addedLocal, isNotNull);
        expect(addedLocal!.name, 'cat-test-delta-added');
        expect(addedLocal.kcal_100g, 99.0);

        final deletedLocal = await db.foodDao.globalFoodById(deletedId);
        expect(deletedLocal, isNotNull);
        expect(deletedLocal!.name, deletedName);
        expect(deletedLocal.deletedAt, isNotNull);
        expect(deletedLocal.deletedAt!.toUtc(), deltaTs);
        expect(await db.foodDao.searchGlobalFoods(deletedName), isEmpty);
        expect(await db.syncDao.getMeta(CatalogMetaKeys.version), '3');
        expect((await _localState(db)).version, 3);

        final afterDelta = await sync.sync();
        expect(afterDelta.status, CatalogSyncStatus.upToDate);
        expect(afterDelta.pulledRows, 0);

        // ---- Phase 3: resume after a mid-pull failure ----------------------
        final resumeIds = <String>[];
        final resumeRows = <Map<String, dynamic>>[];
        for (var i = 0; i < 7; i++) {
          final id = uuid.v4();
          resumeIds.add(id);
          trackedIds.add(id);
          resumeRows.add(
            _foodRow(
              id: id,
              name: 'cat-test-resume-$i',
              updatedAt: resumeIso,
              kcal: 50.0 + i,
            ),
          );
        }
        await service.from('foods_global').insert(resumeRows);
        await service.from('catalog_state').update({'version': 4}).eq('id', 1);

        final flaky = _FlakyCatalogRemote(remote, failOnPullCall: 2);
        final resumingSync = CatalogSync(db: db, remote: flaky, pageSize: 3);

        final interrupted = await resumingSync.sync();
        expect(interrupted.status, CatalogSyncStatus.offline);
        expect(interrupted.pulledRows, 3);
        expect(
          interrupted.version,
          3,
          reason: 'the version must not advance on a mid-pull failure',
        );
        expect(interrupted.error, contains('simulated outage'));
        expect(await db.syncDao.getMeta(CatalogMetaKeys.version), '3');
        expect((await _localState(db)).version, 3);

        // Page 1 (first 3 ids sorted at resumeTs) is committed with its cursor.
        final sortedResumeIds = [...resumeIds]..sort();
        expect(
          await db.syncDao.getMeta(CatalogMetaKeys.cursorId),
          sortedResumeIds[2],
        );
        expect(
          DateTime.parse((await db.syncDao.getMeta(CatalogMetaKeys.cursorTs))!)
              .toUtc(),
          resumeTs,
        );
        var presentResume = 0;
        for (final id in resumeIds) {
          if (await db.foodDao.globalFoodById(id) != null) presentResume++;
        }
        expect(presentResume, 3);

        // Rerun on the same instance resumes from the persisted cursor.
        flaky.failOnPullCall = null;
        final resumed = await resumingSync.sync();
        expect(resumed.status, CatalogSyncStatus.updated);
        expect(resumed.pulledRows, 4);
        expect(resumed.version, 4);
        expect(flaky.pullCalls, 4);
        for (final id in resumeIds) {
          expect(await db.foodDao.globalFoodById(id), isNotNull);
        }
        expect(await db.syncDao.getMeta(CatalogMetaKeys.version), '4');
        expect((await _localState(db)).version, 4);
        expect(
          (await db.foodDao.searchGlobalFoods('cat-test-resume-6')).single.id,
          resumeIds[6],
        );

        final finalNoop = await resumingSync.sync();
        expect(finalNoop.status, CatalogSyncStatus.upToDate);
        expect(finalNoop.pulledRows, 0);
        expect(finalNoop.version, 4);
      });
    },
    skip: runLocal
        ? false
        : 'Set CATALOG_LOCAL_TEST=1 to run against the local Supabase stack',
  );
}
