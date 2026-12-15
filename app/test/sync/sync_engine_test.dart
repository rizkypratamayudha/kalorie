import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/sync/sync_engine.dart';
import 'package:kalori/core/sync/sync_remote.dart';
import 'package:kalori/core/sync/sync_tables.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_sync_remote.dart';

const String _user = 'user-1';
const String _otherUser = 'user-2';

const String _globalFoodId = '00000000-0000-7000-8000-0000000000a1';
const String _foodId = '00000000-0000-7000-8000-0000000000f1';
const String _entry1Id = '00000000-0000-7000-8000-0000000000e1';
const String _entry2Id = '00000000-0000-7000-8000-0000000000e2';

ProfilesCompanion _profile({String userId = _user, int targetKcal = 2000}) {
  return ProfilesCompanion.insert(
    id: userId,
    sex: Sex.male,
    birthDate: '1990-01-02',
    heightCm: 175,
    activityLevel: ActivityLevel.moderate,
    goalType: GoalType.lose,
    goalRateKgWeek: const Value(0.5),
    targetKcal: targetKcal,
    proteinG: 120,
    carbG: 220,
    fatG: 60,
  );
}

Future<Entry> _addRice(
  TestSyncDevice device, {
  String id = _entry1Id,
  String name = 'Nasi Putih',
  double qtyG = 150,
  DateTime? date,
}) {
  return device.writer.addEntry(
    userId: _user,
    id: id,
    name: name,
    kcal100g: 130,
    protein100g: 2.5,
    carb100g: 28,
    fat100g: 0.3,
    qtyG: qtyG,
    meal: Meal.lunch,
    loggedDate: date ?? DateTime(2026, 12, 14),
    foodType: FoodType.global,
    foodId: _globalFoodId,
  );
}

Map<String, dynamic> _remoteEntry({
  required String id,
  String userId = _user,
  String name = 'Remote food',
  String updatedAt = '2026-12-14T10:00:00+00:00',
}) {
  return {
    'id': id,
    'user_id': userId,
    'food_type': 'global',
    'food_id': null,
    'name_snapshot': name,
    'kcal': 100,
    'protein': 0,
    'carb': 0,
    'fat': 0,
    'qty_g': 100,
    'portion_label': null,
    'meal': 'lunch',
    'logged_date': '2026-12-14',
    'source': 'manual',
    'ai_confidence': null,
    'client_created_at': updatedAt,
    'created_at': updatedAt,
    'updated_at': updatedAt,
    'deleted_at': null,
  };
}

Map<String, dynamic> _remoteWeight({
  required String id,
  String userId = _user,
  double weightKg = 80,
  String loggedDate = '2026-12-14',
}) {
  return {
    'id': id,
    'user_id': userId,
    'weight_kg': weightKg,
    'logged_date': loggedDate,
    'created_at': '2026-12-14T10:00:00+00:00',
    'updated_at': '2026-12-14T10:00:00+00:00',
    'deleted_at': null,
  };
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  test('no session makes sync a no-op', () async {
    final backend = FakeSyncBackend();
    final remote = FakeSyncRemote(backend, userId: _user);
    final device = TestSyncDevice(userId: _user, remote: remote);
    addTearDown(device.close);

    await _addRice(device);
    device.currentUserId = null;

    final result = await device.engine.sync();
    expect(result.didSync, isFalse);
    expect(result.pendingCount, 1);
    expect(result.lastSyncedAt, isNull);
    expect(remote.upsertCalls, isEmpty);
    expect(remote.pullDeltaCalls, isEmpty);
    expect(remote.pullAllFavoritesCallCount, 0);
    expect(await device.db.select(device.db.outbox).get(), hasLength(1));
    expect(backend.count('entries'), 0);
  });

  test('two devices converge for profile, user food, entries, weight and favorites', () async {
    final backend = FakeSyncBackend();
    final remoteA = FakeSyncRemote(backend, userId: _user);
    final remoteB = FakeSyncRemote(backend, userId: _user);
    final a = TestSyncDevice(userId: _user, remote: remoteA);
    final b = TestSyncDevice(userId: _user, remote: remoteB);
    addTearDown(() async {
      await a.close();
      await b.close();
    });

    // Device A writes everything offline.
    await a.writer.saveProfile(_profile(targetKcal: 2000));
    await a.writer.saveUserFood(
      FoodsUserCompanion.insert(
        id: _foodId,
        userId: _user,
        name: 'Sambal buatan sendiri',
        kcal_100g: 90.5,
        servings: const Value('[{"label":"sdm","grams":15}]'),
      ),
    );
    await _addRice(a, id: _entry1Id, name: 'Nasi Putih', qtyG: 150);
    await _addRice(
      a,
      id: _entry2Id,
      name: 'Tempe orek',
      qtyG: 100,
      date: DateTime(2026, 12, 15),
    );
    await a.writer.upsertWeight(
      userId: _user,
      loggedDate: DateTime(2026, 12, 14),
      weightKg: 70.5,
    );
    await a.writer.addFavorite(
      userId: _user,
      foodType: FoodType.global,
      foodId: _globalFoodId,
    );
    await a.writer.addFavorite(
      userId: _user,
      foodType: FoodType.user,
      foodId: _foodId,
    );

    final resultA = await a.engine.sync();
    expect(resultA.didSync, isTrue);
    expect(resultA.permanentFailures, isEmpty);
    expect(resultA.pendingCount, 0);
    expect(await a.db.select(a.db.outbox).get(), isEmpty);

    // Device B pulls and sees the same data.
    final resultB = await b.engine.sync();
    expect(resultB.didSync, isTrue);
    expect(resultB.permanentFailures, isEmpty);
    expect(resultB.pendingCount, 0);

    final bProfile = await b.db.profileDao.getProfile(_user);
    expect(bProfile, isNotNull);
    expect(bProfile!.targetKcal, 2000);
    expect(bProfile.sex, Sex.male);
    expect(bProfile.birthDate, '1990-01-02');

    final bFood = await b.db.foodDao.userFoodById(_foodId);
    expect(bFood, isNotNull);
    expect(bFood!.name, 'Sambal buatan sendiri');
    expect(bFood.kcal_100g, 90.5);
    expect(bFood.servings, '[{"label":"sdm","grams":15}]');

    final bEntries = await b.db.entryDao.entriesForDate(
      _user,
      DateTime(2026, 12, 14),
    );
    expect(bEntries, hasLength(1));
    expect(bEntries.single.id, _entry1Id);
    expect(bEntries.single.nameSnapshot, 'Nasi Putih');
    expect(bEntries.single.kcal, closeTo(195, 1e-9));
    expect(bEntries.single.protein, closeTo(3.75, 1e-9));
    expect(bEntries.single.qtyG, 150);
    expect(
      (await b.db.entryDao.entriesForDate(
        _user,
        DateTime(2026, 12, 15),
      )).single.id,
      _entry2Id,
    );

    final bWeight = await b.db.weightDao.weightForDate(
      _user,
      DateTime(2026, 12, 14),
    );
    expect(bWeight, isNotNull);
    expect(bWeight!.weightKg, 70.5);

    expect(await b.db.favoriteDao.listFavorites(_user), hasLength(2));

    // Device B edits offline: weight, entry delete, food delete, profile edit,
    // favorite remove + add.
    await b.writer.upsertWeight(
      userId: _user,
      loggedDate: DateTime(2026, 12, 14),
      weightKg: 72.25,
    );
    expect(await b.writer.softDeleteEntry(_entry1Id), isTrue);
    expect(await b.writer.softDeleteUserFood(_foodId), isTrue);
    final profileRow = await b.db.profileDao.getProfile(_user);
    await b.writer.saveProfile(
      profileRow!.toCompanion(false).copyWith(targetKcal: const Value(1800)),
    );
    expect(
      await b.writer.removeFavorite(
        userId: _user,
        foodType: FoodType.global,
        foodId: _globalFoodId,
      ),
      isTrue,
    );
    expect(
      await b.writer.addFavorite(
        userId: _user,
        foodType: FoodType.global,
        foodId: 'global-f3',
      ),
      isTrue,
    );

    final resultB2 = await b.engine.sync();
    expect(resultB2.permanentFailures, isEmpty);
    expect(resultB2.pendingCount, 0);

    // Device A syncs and converges to B's edits.
    final resultA2 = await a.engine.sync();
    expect(resultA2.permanentFailures, isEmpty);
    expect(resultA2.pendingCount, 0);

    expect((await a.db.profileDao.getProfile(_user))!.targetKcal, 1800);
    expect(
      (await a.db.weightDao.weightForDate(
        _user,
        DateTime(2026, 12, 14),
      ))!.weightKg,
      72.25,
    );
    expect(
      await a.db.entryDao.entriesForDate(_user, DateTime(2026, 12, 14)),
      isEmpty,
    );
    final tombstone = await (a.db.select(
      a.db.entries,
    )..where((row) => row.id.equals(_entry1Id))).getSingle();
    expect(tombstone.deletedAt, isNotNull);
    expect(tombstone.nameSnapshot, 'Nasi Putih');
    expect(tombstone.kcal, closeTo(195, 1e-9));

    expect(await a.db.foodDao.searchUserFoods(_user, 'sambal'), isEmpty);
    final deletedFood = await a.db.foodDao.userFoodById(_foodId);
    expect(deletedFood!.deletedAt, isNotNull);

    expect(
      await a.db.favoriteDao.isFavorite(
        userId: _user,
        foodType: FoodType.global,
        foodId: _globalFoodId,
      ),
      isFalse,
    );
    expect(
      await a.db.favoriteDao.isFavorite(
        userId: _user,
        foodType: FoodType.global,
        foodId: 'global-f3',
      ),
      isTrue,
    );
    expect(
      await a.db.favoriteDao.isFavorite(
        userId: _user,
        foodType: FoodType.user,
        foodId: _foodId,
      ),
      isTrue,
    );
    expect(
      await a.db.entryDao.entriesForDate(_user, DateTime(2026, 12, 15)),
      hasLength(1),
    );

    // A second sync on both sides is idempotent.
    final resultB3 = await b.engine.sync();
    expect(resultB3.pendingCount, 0);
    expect(resultB3.permanentFailures, isEmpty);
    final resultA3 = await a.engine.sync();
    expect(resultA3.pendingCount, 0);
    expect(resultA3.permanentFailures, isEmpty);
    expect(await a.db.select(a.db.outbox).get(), isEmpty);
    expect(await b.db.select(b.db.outbox).get(), isEmpty);
    expect(await b.db.favoriteDao.listFavorites(_user), hasLength(2));
  });

  test('pull does not overwrite a row that has a pending outbox write', () async {
    final backend = FakeSyncBackend();
    final remoteA = FakeSyncRemote(backend, userId: _user);
    final remoteB = FakeSyncRemote(backend, userId: _user);
    final a = TestSyncDevice(userId: _user, remote: remoteA);
    final b = TestSyncDevice(userId: _user, remote: remoteB);
    addTearDown(() async {
      await a.close();
      await b.close();
    });

    await _addRice(a, name: 'Original');
    await a.engine.sync();
    await b.engine.sync();

    // Device B edits the entry and pushes the newer version.
    final onB = await b.db.entryDao.entriesForDate(
      _user,
      DateTime(2026, 12, 14),
    );
    await b.writer.upsertEntry(
      onB.single
          .toCompanion(false)
          .copyWith(
            nameSnapshot: const Value('From B'),
            kcal: const Value(500),
          ),
    );
    await b.engine.sync();

    // While device A is pulling, the user saves another edit locally.
    var injected = false;
    remoteA.beforePullDelta = (table) async {
      if (table == SyncTables.entries && !injected) {
        injected = true;
        final local = await a.db.entryDao.entriesForDate(
          _user,
          DateTime(2026, 12, 14),
        );
        await a.writer.upsertEntry(
          local.single
              .toCompanion(false)
              .copyWith(nameSnapshot: const Value('From A offline')),
        );
      }
    };

    final result = await a.engine.sync();
    expect(result.didSync, isTrue);
    expect(result.pendingCount, 1);

    // The pulled row ("From B") did not overwrite the pending local write.
    final localAfter = await a.db.entryDao.entriesForDate(
      _user,
      DateTime(2026, 12, 14),
    );
    expect(localAfter.single.nameSnapshot, 'From A offline');
    final pending = await a.db.select(a.db.outbox).get();
    expect(pending.single.table_name, 'entries');
    expect(pending.single.rowId, _entry1Id);

    // The cursor still advanced past the skipped row; the next sync pushes the
    // local edit and B converges to it.
    expect(await a.db.syncDao.getCursor('entries'), isNotNull);
    remoteA.beforePullDelta = null;
    await a.engine.sync();
    await b.engine.sync();
    final onBAfter = await b.db.entryDao.entriesForDate(
      _user,
      DateTime(2026, 12, 14),
    );
    expect(onBAfter.single.nameSnapshot, 'From A offline');
  });

  test('push sends at most 50 rows per batch and upserts on id', () async {
    final backend = FakeSyncBackend();
    final remote = FakeSyncRemote(backend, userId: _user);
    final device = TestSyncDevice(userId: _user, remote: remote);
    addTearDown(device.close);

    for (var i = 0; i < 55; i++) {
      await device.writer.addEntry(
        userId: _user,
        id: 'entry-${i.toString().padLeft(3, '0')}',
        name: 'Food $i',
        kcal100g: 100,
        qtyG: 100,
        meal: Meal.lunch,
        loggedDate: DateTime(2026, 12, 14),
      );
    }

    final result = await device.engine.sync();
    expect(result.pendingCount, 0);

    final entryCalls = remote.upsertCalls
        .where((call) => call.table == 'entries')
        .toList();
    expect(entryCalls, hasLength(2));
    expect(entryCalls[0].rows, hasLength(50));
    expect(entryCalls[1].rows, hasLength(5));
    expect(entryCalls.every((call) => call.rows.length <= 50), isTrue);
    expect(entryCalls.every((call) => call.onConflict == 'id'), isTrue);

    final pushedIds = {
      for (final call in entryCalls)
        for (final row in call.rows) row['id'] as String,
    };
    expect(pushedIds, hasLength(55));
    expect(backend.count('entries'), 55);
    expect(await device.db.select(device.db.outbox).get(), isEmpty);
  });

  test(
    'push sends favorites as composite-key upserts and hard deletes',
    () async {
      final backend = FakeSyncBackend();
      final remote = FakeSyncRemote(backend, userId: _user);
      final device = TestSyncDevice(userId: _user, remote: remote);
      addTearDown(device.close);

      for (final foodId in ['fav-1', 'fav-2', 'fav-3']) {
        await device.writer.addFavorite(
          userId: _user,
          foodType: FoodType.global,
          foodId: foodId,
        );
      }
      await device.writer.removeFavorite(
        userId: _user,
        foodType: FoodType.global,
        foodId: 'fav-2',
      );
      await device.writer.addFavorite(
        userId: _user,
        foodType: FoodType.user,
        foodId: 'fav-4',
      );

      final result = await device.engine.sync();
      expect(result.pendingCount, 0);

      final favoriteUpserts = remote.upsertCalls
          .where((call) => call.table == 'favorites')
          .toList();
      expect(favoriteUpserts, hasLength(1));
      expect(favoriteUpserts.single.onConflict, 'user_id,food_type,food_id');
      expect(favoriteUpserts.single.rows.map((row) => row['food_id']).toSet(), {
        'fav-1',
        'fav-3',
        'fav-4',
      });
      expect(remote.deleteFavoriteCalls, hasLength(1));
      expect(remote.deleteFavoriteCalls.single.userId, _user);
      expect(remote.deleteFavoriteCalls.single.foodType, 'global');
      expect(remote.deleteFavoriteCalls.single.foodId, 'fav-2');
      expect(backend.count('favorites'), 3);
    },
  );

  test(
    'retryable push failure keeps outbox, bumps attempts and stops before pull',
    () async {
      final backend = FakeSyncBackend();
      final remote = FakeSyncRemote(backend, userId: _user);
      final device = TestSyncDevice(userId: _user, remote: remote);
      addTearDown(device.close);

      for (var i = 0; i < 55; i++) {
        await device.writer.addEntry(
          userId: _user,
          id: 'entry-${i.toString().padLeft(3, '0')}',
          name: 'Food $i',
          kcal100g: 100,
          qtyG: 100,
          meal: Meal.lunch,
          loggedDate: DateTime(2026, 12, 14),
        );
      }

      remote.persistentUpsertError = const SyncRemoteException(
        'offline',
        retryable: true,
        statusCode: 503,
      );

      await expectLater(
        device.engine.sync(),
        throwsA(
          isA<SyncException>()
              .having((e) => e.retryable, 'retryable', isTrue)
              .having((e) => e.message, 'message', contains('offline'))
              .having((e) => e.table, 'table', 'entries')
              .having((e) => e.statusCode, 'statusCode', 503),
        ),
      );

      expect(remote.upsertCalls, hasLength(1));
      expect(remote.pullDeltaCalls, isEmpty);
      expect(remote.pullAllFavoritesCallCount, 0);

      final outboxAfterFirst = await device.db.select(device.db.outbox).get();
      expect(outboxAfterFirst, hasLength(55));
      final failed = outboxAfterFirst
          .where((row) => row.attempts == 1)
          .toList();
      final untouched = outboxAfterFirst
          .where((row) => row.attempts == 0)
          .toList();
      expect(failed, hasLength(50));
      expect(untouched, hasLength(5));
      expect(failed.every((row) => row.lastError == 'offline'), isTrue);
      expect(untouched.every((row) => row.lastError == null), isTrue);
      expect(backend.count('entries'), 0);

      // A second failed run bumps the attempts again, then success drains it.
      await expectLater(device.engine.sync(), throwsA(isA<SyncException>()));
      final secondAttempts = await device.db.select(device.db.outbox).get();
      expect(
        secondAttempts.any(
          (row) => row.attempts == 2 && row.lastError == 'offline',
        ),
        isTrue,
      );

      remote.persistentUpsertError = null;
      final result = await device.engine.sync();
      expect(result.pendingCount, 0);
      expect(await device.db.select(device.db.outbox).get(), isEmpty);
      expect(backend.count('entries'), 55);
    },
  );

  test('network-style exceptions are classified as retryable', () async {
    final backend = FakeSyncBackend();
    final remote = FakeSyncRemote(backend, userId: _user);
    final device = TestSyncDevice(userId: _user, remote: remote);
    addTearDown(device.close);

    await _addRice(device);
    // A raw exception (e.g. SocketException / ClientException) has no status.
    remote.persistentUpsertError = Exception('network is unreachable');

    await expectLater(
      device.engine.sync(),
      throwsA(
        isA<SyncException>().having((e) => e.retryable, 'retryable', isTrue),
      ),
    );
    final rows = await device.db.select(device.db.outbox).get();
    expect(rows, hasLength(1));
    expect(rows.single.attempts, 1);
    expect(rows.single.lastError, contains('network is unreachable'));
  });

  test(
    'permanent push failure drops the row, reports telemetry and continues',
    () async {
      final backend = FakeSyncBackend();
      final remote = FakeSyncRemote(backend, userId: _user);
      final reported = <SyncPermanentFailure>[];
      final device = TestSyncDevice(
        userId: _user,
        remote: remote,
        onPermanentFailure: reported.add,
      );
      addTearDown(device.close);

      await device.writer.saveProfile(_profile());
      await _addRice(device);

      remote.upsertErrors.add(
        const SyncRemoteException(
          'new row violates check constraint',
          retryable: false,
          statusCode: 400,
        ),
      );

      final result = await device.engine.sync();
      expect(result.didSync, isTrue);
      expect(result.pendingCount, 0);
      expect(result.permanentFailures, hasLength(1));
      expect(reported, hasLength(1));

      final failure = result.permanentFailures.single;
      expect(failure.table, anyOf('profiles', 'entries'));
      expect(failure.statusCode, 400);
      expect(failure.message, contains('check constraint'));
      expect(reported.single.table, failure.table);
      expect(reported.single.rowId, failure.rowId);

      // The failed row is gone from the outbox; the other table was still
      // pushed and the pull phase ran.
      expect(await device.db.select(device.db.outbox).get(), isEmpty);
      expect(backend.count(failure.table), 0);
      final otherTable = failure.table == 'profiles' ? 'entries' : 'profiles';
      expect(backend.count(otherTable), 1);
      expect(remote.pullDeltaCalls, isNotEmpty);
    },
  );

  test('favorites reconcile full-set: pending delete and insert win, strays go', () async {
    final backend = FakeSyncBackend();
    final remote = FakeSyncRemote(backend, userId: _user);
    final device = TestSyncDevice(userId: _user, remote: remote);
    addTearDown(device.close);

    // Server already has f1 and f2.
    for (final foodId in ['f1', 'f2']) {
      backend.seed('favorites', {
        'user_id': _user,
        'food_type': 'global',
        'food_id': foodId,
        'created_at': '2026-12-14T10:00:00+00:00',
      });
    }
    await device.engine.sync();
    expect(await device.db.favoriteDao.listFavorites(_user), hasLength(2));

    // During the pull, the user removes f1 and adds f3 locally (both pending).
    var injected = false;
    remote.beforePullAllFavorites = () async {
      if (injected) return;
      injected = true;
      await device.writer.removeFavorite(
        userId: _user,
        foodType: FoodType.global,
        foodId: 'f1',
      );
      await device.writer.addFavorite(
        userId: _user,
        foodType: FoodType.global,
        foodId: 'f3',
      );
    };

    final result = await device.engine.sync();
    expect(result.pendingCount, 2);

    Future<bool> isFav(String foodId) => device.db.favoriteDao.isFavorite(
      userId: _user,
      foodType: FoodType.global,
      foodId: foodId,
    );

    // Remote f1 was not merged back (pending delete wins); f2 was merged; f3
    // survived even though it is absent remotely (pending insert wins).
    expect(await isFav('f1'), isFalse);
    expect(await isFav('f2'), isTrue);
    expect(await isFav('f3'), isTrue);

    // A stray local favorite with no pending insert is removed by the next
    // reconcile, while the pending ops are pushed.
    remote.beforePullAllFavorites = null;
    await device.db.favoriteDao.addFavorite(
      userId: _user,
      foodType: FoodType.global,
      foodId: 'stray',
    );

    final second = await device.engine.sync();
    expect(second.pendingCount, 0);
    expect(await isFav('f1'), isFalse);
    expect(await isFav('f2'), isTrue);
    expect(await isFav('f3'), isTrue);
    expect(await isFav('stray'), isFalse);

    final remoteIds = backend
        .rows('favorites', userId: _user)
        .map((row) => row['food_id'])
        .toSet();
    expect(remoteIds, {'f2', 'f3'});
    expect(remote.deleteFavoriteCalls, hasLength(1));
    expect(remote.deleteFavoriteCalls.single.foodId, 'f1');
  });

  test(
    'cursor stores the raw server timestamp and paginates delta pulls',
    () async {
      final backend = FakeSyncBackend();
      final remote = FakeSyncRemote(backend, userId: _user);
      final device = TestSyncDevice(userId: _user, remote: remote, pageSize: 2);
      addTearDown(device.close);

      for (var i = 1; i <= 5; i++) {
        final ts = '2026-12-14T10:00:0$i+00:00';
        backend.seed(
          'entries',
          _remoteEntry(id: 'remote-$i', name: 'Remote $i', updatedAt: ts),
        );
      }

      await device.engine.sync();

      final entryCalls = remote.pullDeltaCalls
          .where((call) => call.table == 'entries')
          .toList();
      expect(entryCalls.map((call) => call.cursor), [
        null,
        '2026-12-14T10:00:02+00:00',
        '2026-12-14T10:00:04+00:00',
      ]);
      expect(entryCalls.every((call) => call.limit == 2), isTrue);
      expect(await device.db.select(device.db.entries).get(), hasLength(5));
      expect(
        await device.db.syncDao.getCursor('entries'),
        '2026-12-14T10:00:05+00:00',
      );

      // Only the row newer than the cursor is fetched next.
      remote.pullDeltaCalls.clear();
      backend.seed(
        'entries',
        _remoteEntry(
          id: 'remote-6',
          name: 'Remote 6',
          updatedAt: '2026-12-14T10:00:06+00:00',
        ),
      );
      await device.engine.sync();
      final secondEntryCalls = remote.pullDeltaCalls
          .where((call) => call.table == 'entries')
          .toList();
      expect(secondEntryCalls, hasLength(1));
      expect(secondEntryCalls.single.cursor, '2026-12-14T10:00:05+00:00');
      expect(
        await device.db.syncDao.getCursor('entries'),
        '2026-12-14T10:00:06+00:00',
      );
      expect(await device.db.select(device.db.entries).get(), hasLength(6));
    },
  );

  test('pulls entitlements read-only by delta cursor', () async {
    final backend = FakeSyncBackend();
    final remote = FakeSyncRemote(backend, userId: _user);
    final device = TestSyncDevice(userId: _user, remote: remote);
    addTearDown(device.close);

    backend.seed('entitlements', {
      'user_id': _user,
      'tier': 'free',
      'expires_at': null,
      'provider': null,
      'created_at': '2026-12-14T10:00:00+00:00',
      'updated_at': '2026-12-14T10:00:00+00:00',
    });

    await device.engine.sync();
    expect(
      (await device.db.select(device.db.entitlements).getSingle()).tier,
      EntitlementTier.free,
    );
    expect(
      await device.db.syncDao.getCursor('entitlements'),
      '2026-12-14T10:00:00+00:00',
    );

    backend.patch('entitlements', _user, {'tier': 'pro'});
    await device.engine.sync();
    final updated = await device.db.select(device.db.entitlements).getSingle();
    expect(updated.tier, EntitlementTier.pro);

    expect(
      remote.upsertCalls.where((call) => call.table == 'entitlements'),
      isEmpty,
    );
  });

  test('pull ignores rows owned by another user', () async {
    final backend = FakeSyncBackend();
    // No RLS filter on purpose: the engine itself must reject foreign rows.
    final remote = FakeSyncRemote(backend);
    final device = TestSyncDevice(userId: _user, remote: remote);
    addTearDown(device.close);

    backend.seed('entries', _remoteEntry(id: 'mine'));
    backend.seed('entries', _remoteEntry(id: 'theirs', userId: _otherUser));

    await device.engine.sync();
    final entries = await device.db.select(device.db.entries).get();
    expect(entries.map((row) => row.id), ['mine']);
  });

  test('weight pull replaces a different local row for the same day unless it is pending', () async {
    final backend = FakeSyncBackend();
    final remote = FakeSyncRemote(backend, userId: _user);
    final device = TestSyncDevice(userId: _user, remote: remote);
    addTearDown(device.close);

    backend.seed('weight_logs', _remoteWeight(id: 'remote-w', weightKg: 80));

    // A local row for the same day with another id (written without the sync
    // writer, so it has no pending outbox row) is replaced by the remote row.
    await device.db.weightDao.upsertWeight(
      userId: _user,
      loggedDate: DateTime(2026, 12, 14),
      weightKg: 70,
    );

    await device.engine.sync();
    final localAfterFirst = await device.db.select(device.db.weightLogs).get();
    expect(localAfterFirst, hasLength(1));
    expect(localAfterFirst.single.id, 'remote-w');
    expect(localAfterFirst.single.weightKg, 80);

    // Now a pending local write for the same day appears while the pull runs:
    // it wins and the remote row is skipped.
    backend.patch('weight_logs', 'remote-w', {'weight_kg': 81});
    var injected = false;
    remote.beforePullDelta = (table) async {
      if (table == 'weight_logs' && !injected) {
        injected = true;
        // Drop the local row and create a different-id pending row for the
        // same day while the remote row is in flight.
        await (device.db.delete(
          device.db.weightLogs,
        )..where((row) => row.userId.equals(_user))).go();
        await device.writer.upsertWeight(
          userId: _user,
          loggedDate: DateTime(2026, 12, 14),
          weightKg: 65,
        );
      }
    };

    final result = await device.engine.sync();
    expect(result.pendingCount, 1);
    final localAfterSecond = await device.db.select(device.db.weightLogs).get();
    expect(localAfterSecond, hasLength(1));
    expect(localAfterSecond.single.weightKg, 65);
    expect(localAfterSecond.single.id, isNot('remote-w'));
  });

  test('auth failure on push refreshes once, retries and clears the outbox', () async {
    final backend = FakeSyncBackend();
    final remote = FakeSyncRemote(backend, userId: _user);
    var refreshes = 0;
    var signOuts = 0;
    final device = TestSyncDevice(
      userId: _user,
      remote: remote,
      refreshSession: () async {
        refreshes++;
        return true;
      },
      signOut: () async {
        signOuts++;
      },
    );
    addTearDown(device.close);

    await _addRice(device);
    remote.upsertErrors.add(
      const PostgrestException(message: 'JWT expired', code: 'PGRST301'),
    );

    final result = await device.engine.sync();
    expect(result.didSync, isTrue);
    expect(result.pendingCount, 0);
    expect(result.permanentFailures, isEmpty);
    expect(refreshes, 1);
    expect(signOuts, 0);
    expect(
      remote.upsertCalls.where((call) => call.table == 'entries'),
      hasLength(2),
    );
    expect(backend.count('entries'), 1);
    expect(await device.db.select(device.db.outbox).get(), isEmpty);
  });

  test(
    'auth failure with failed refresh signs out, keeps outbox and is retryable',
    () async {
      final backend = FakeSyncBackend();
      final remote = FakeSyncRemote(backend, userId: _user);
      var refreshes = 0;
      var signOuts = 0;
      final reported = <SyncPermanentFailure>[];
      final device = TestSyncDevice(
        userId: _user,
        remote: remote,
        onPermanentFailure: reported.add,
        refreshSession: () async {
          refreshes++;
          return false;
        },
        signOut: () async {
          signOuts++;
        },
      );
      addTearDown(device.close);

      await _addRice(device);
      remote.persistentUpsertError = const PostgrestException(
        message: 'JWT expired',
        code: 'PGRST301',
      );

      await expectLater(
        device.engine.sync(),
        throwsA(
          isA<SyncException>()
              .having((e) => e.retryable, 'retryable', isTrue)
              .having((e) => e.statusCode, 'statusCode', 401)
              .having((e) => e.table, 'table', 'entries')
              .having((e) => e.message, 'message', contains('JWT expired')),
        ),
      );

      expect(refreshes, 1);
      expect(signOuts, 1);
      expect(reported, isEmpty);
      expect(remote.upsertCalls, hasLength(1));
      expect(backend.count('entries'), 0);

      final outbox = await device.db.select(device.db.outbox).get();
      expect(outbox, hasLength(1));
      expect(outbox.single.table_name, 'entries');
      expect(outbox.single.lastError, contains('JWT expired'));
    },
  );

  test(
    'auth failure where refresh succeeds but retry is still 401 signs out and keeps outbox',
    () async {
      final backend = FakeSyncBackend();
      final remote = FakeSyncRemote(backend, userId: _user);
      var refreshes = 0;
      var signOuts = 0;
      final reported = <SyncPermanentFailure>[];
      final device = TestSyncDevice(
        userId: _user,
        remote: remote,
        onPermanentFailure: reported.add,
        refreshSession: () async {
          refreshes++;
          return true;
        },
        signOut: () async {
          signOuts++;
        },
      );
      addTearDown(device.close);

      await _addRice(device);
      remote.persistentUpsertError = const PostgrestException(
        message: 'JWT invalid',
        code: '401',
      );

      await expectLater(
        device.engine.sync(),
        throwsA(
          isA<SyncException>()
              .having((e) => e.retryable, 'retryable', isTrue)
              .having((e) => e.statusCode, 'statusCode', 401),
        ),
      );

      expect(refreshes, 1);
      expect(signOuts, 1);
      expect(reported, isEmpty);
      expect(remote.upsertCalls, hasLength(2));
      final outbox = await device.db.select(device.db.outbox).get();
      expect(outbox, hasLength(1));
      expect(outbox.single.table_name, 'entries');
    },
  );

  test('refresh callback that throws counts as failed refresh and signs out', () async {
    final backend = FakeSyncBackend();
    final remote = FakeSyncRemote(backend, userId: _user);
    var signOuts = 0;
    final device = TestSyncDevice(
      userId: _user,
      remote: remote,
      refreshSession: () async => throw StateError('refresh failed'),
      signOut: () async {
        signOuts++;
      },
    );
    addTearDown(device.close);

    await _addRice(device);
    remote.persistentUpsertError = const PostgrestException(
      message: 'JWT expired',
      code: 'PGRST301',
    );

    await expectLater(
      device.engine.sync(),
      throwsA(
        isA<SyncException>().having((e) => e.retryable, 'retryable', isTrue),
      ),
    );
    expect(signOuts, 1);
    expect(await device.db.select(device.db.outbox).get(), hasLength(1));
  });

  test(
    '403/RLS push failure stays permanent, drops the row and never refreshes',
    () async {
      final backend = FakeSyncBackend();
      final remote = FakeSyncRemote(backend, userId: _user);
      var refreshes = 0;
      var signOuts = 0;
      final reported = <SyncPermanentFailure>[];
      final device = TestSyncDevice(
        userId: _user,
        remote: remote,
        onPermanentFailure: reported.add,
        refreshSession: () async {
          refreshes++;
          return true;
        },
        signOut: () async {
          signOuts++;
        },
      );
      addTearDown(device.close);

      await _addRice(device);
      remote.upsertErrors.add(
        const PostgrestException(
          message: 'permission denied',
          code: '42501',
        ),
      );

      final result = await device.engine.sync();
      expect(result.didSync, isTrue);
      expect(result.permanentFailures, hasLength(1));
      expect(result.permanentFailures.single.statusCode, 403);
      expect(reported, hasLength(1));
      expect(refreshes, 0);
      expect(signOuts, 0);
      expect(remote.upsertCalls, hasLength(1));
      expect(await device.db.select(device.db.outbox).get(), isEmpty);
      expect(backend.count('entries'), 0);
    },
  );

  test('auth failure on pull refreshes and retries once', () async {
    final backend = FakeSyncBackend();
    final remote = FakeSyncRemote(backend, userId: _user);
    var refreshes = 0;
    var signOuts = 0;
    final device = TestSyncDevice(
      userId: _user,
      remote: remote,
      refreshSession: () async {
        refreshes++;
        return true;
      },
      signOut: () async {
        signOuts++;
      },
    );
    addTearDown(device.close);

    remote.pullErrors.add(
      const PostgrestException(message: 'JWT expired', code: 'PGRST301'),
    );

    final result = await device.engine.sync();
    expect(result.didSync, isTrue);
    expect(refreshes, 1);
    expect(signOuts, 0);
    expect(remote.pullDeltaCalls, isNotEmpty);
  });

  test('auth failure on pull with failed refresh signs out and is retryable', () async {
    final backend = FakeSyncBackend();
    final remote = FakeSyncRemote(backend, userId: _user);
    var signOuts = 0;
    final reported = <SyncPermanentFailure>[];
    final device = TestSyncDevice(
      userId: _user,
      remote: remote,
      onPermanentFailure: reported.add,
      refreshSession: () async => false,
      signOut: () async {
        signOuts++;
      },
    );
    addTearDown(device.close);

    await _addRice(device);
    remote.persistentPullError = const PostgrestException(
      message: 'JWT expired',
      code: 'PGRST301',
    );

    await expectLater(
      device.engine.sync(),
      throwsA(
        isA<SyncException>()
            .having((e) => e.retryable, 'retryable', isTrue)
            .having((e) => e.statusCode, 'statusCode', 401),
      ),
    );
    expect(signOuts, 1);
    expect(reported, isEmpty);
    // The push phase completed before the pull failed; nothing was dropped
    // as a permanent failure.
    expect(backend.count('entries'), 1);
  });

  test(
    'clearUserData wipes user tables and keeps the shared catalog',
    () async {
      final backend = FakeSyncBackend();
      final remote = FakeSyncRemote(backend, userId: _user);
      final device = TestSyncDevice(userId: _user, remote: remote);
      addTearDown(device.close);

      // Shared catalog data plus all user-scoped tables.
      await device.db.foodDao.upsertGlobalFoods([
        FoodsGlobalCompanion.insert(
          id: 'catalog-1',
          name: 'Nasi putih',
          kcal_100g: 130,
          source: FoodSource.tkpi,
        ),
      ]);
      await device.db
          .into(device.db.catalogState)
          .insertOnConflictUpdate(
            CatalogStateCompanion.insert(
              id: const Value(1),
              version: const Value(3),
            ),
          );
      await device.db.syncDao.setMeta('catalog_version', '3');

      await device.writer.saveProfile(_profile());
      await device.writer.saveUserFood(
        FoodsUserCompanion.insert(
          id: _foodId,
          userId: _user,
          name: 'Sambal',
          kcal_100g: 90,
        ),
      );
      await _addRice(device);
      await device.writer.upsertWeight(
        userId: _user,
        loggedDate: DateTime(2026, 12, 14),
        weightKg: 70,
      );
      await device.writer.addFavorite(
        userId: _user,
        foodType: FoodType.global,
        foodId: _globalFoodId,
      );
      await device.db
          .into(device.db.entitlements)
          .insertOnConflictUpdate(
            EntitlementsCompanion.insert(
              userId: _user,
              tier: EntitlementTier.pro,
            ),
          );
      await device.db
          .into(device.db.usageDaily)
          .insert(
            UsageDailyCompanion.insert(
              userId: _user,
              feature: 'ai_photo',
              day: '2026-12-14',
              count: const Value(2),
            ),
          );
      await device.db.syncDao.setCursor('entries', '2026-12-14T10:00:00+00:00');

      await device.engine.clearUserData();

      expect(await device.db.select(device.db.profiles).get(), isEmpty);
      expect(await device.db.select(device.db.foodsUser).get(), isEmpty);
      expect(await device.db.select(device.db.entries).get(), isEmpty);
      expect(await device.db.select(device.db.weightLogs).get(), isEmpty);
      expect(await device.db.select(device.db.favorites).get(), isEmpty);
      expect(await device.db.select(device.db.entitlements).get(), isEmpty);
      expect(await device.db.select(device.db.usageDaily).get(), isEmpty);
      expect(await device.db.select(device.db.outbox).get(), isEmpty);
      expect(await device.db.select(device.db.syncCursors).get(), isEmpty);

      expect(await device.db.foodDao.globalFoodById('catalog-1'), isNotNull);
      expect(
        await device.db.select(device.db.catalogState).get(),
        hasLength(1),
      );
      expect(await device.db.syncDao.getMeta('catalog_version'), '3');
    },
  );
}
