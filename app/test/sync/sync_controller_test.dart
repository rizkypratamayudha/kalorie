import 'dart:async';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/auth/auth_providers.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/sync/sync_controller.dart';
import 'package:kalori/core/sync/sync_engine.dart';
import 'package:kalori/core/sync/sync_providers.dart';
import 'package:kalori/core/sync/sync_remote.dart';
import 'package:kalori/core/sync/sync_state.dart';
import 'package:kalori/core/sync/sync_writer.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../db/test_database.dart';
import 'fake_sync_remote.dart';

const String _user = 'user-1';

class ManualTimer implements Timer {
  ManualTimer(this.delay, this.callback);

  final Duration delay;
  final void Function() callback;
  bool _active = true;

  @override
  bool get isActive => _active;

  @override
  int get tick => 0;

  @override
  void cancel() {
    _active = false;
  }

  void fire() {
    if (!_active) return;
    _active = false;
    callback();
  }
}

class ManualTimerFactory {
  final List<ManualTimer> timers = [];

  Timer create(Duration delay, void Function() callback) {
    final timer = ManualTimer(delay, callback);
    timers.add(timer);
    return timer;
  }

  List<Duration> get delays => [for (final timer in timers) timer.delay];

  List<ManualTimer> get active => [
    for (final timer in timers)
      if (timer.isActive) timer,
  ];
}

class _Harness {
  _Harness({
    String? userId = _user,
    Future<bool> Function()? refreshSession,
    Future<void> Function()? signOut,
  }) : currentUserId = userId {
    db = openTestDatabase();
    remote = FakeSyncRemote(backend, userId: userId ?? _user);
    engine = SyncEngine(
      db: db,
      remote: remote,
      currentUserId: () => currentUserId,
      onPermanentFailure: failures.add,
      refreshSession: refreshSession,
      signOut: signOut,
    );
    container = ProviderContainer(
      overrides: [
        syncEngineProvider.overrideWithValue(engine),
        syncRetryDelayProvider.overrideWithValue(defaultSyncRetryDelay),
        syncTimerFactoryProvider.overrideWithValue(timers.create),
      ],
    );
  }

  final FakeSyncBackend backend = FakeSyncBackend();
  final ManualTimerFactory timers = ManualTimerFactory();
  final List<SyncPermanentFailure> failures = [];
  String? currentUserId;
  late final AppDatabase db;
  late final FakeSyncRemote remote;
  late final SyncEngine engine;
  late final ProviderContainer container;

  SyncWriter get writer => SyncWriter(db);

  SyncController get controller =>
      container.read(syncControllerProvider.notifier);

  SyncState get state => container.read(syncControllerProvider);

  Future<Entry> addEntry({String? id, String name = 'Nasi Putih'}) {
    return writer.addEntry(
      userId: _user,
      id: id,
      name: name,
      kcal100g: 130,
      qtyG: 150,
      meal: Meal.lunch,
      loggedDate: DateTime(2026, 12, 14),
    );
  }

  Future<void> dispose() async {
    container.dispose();
    await db.close();
  }
}

Session _fakeSession(String userId) {
  return Session(
    accessToken: 'token-$userId',
    tokenType: 'bearer',
    user: User(
      id: userId,
      appMetadata: const <String, dynamic>{},
      userMetadata: const <String, dynamic>{},
      aud: 'authenticated',
      createdAt: '2026-01-01T00:00:00Z',
    ),
  );
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  test(
    'default retry schedule starts at 2s, 8s, 30s and caps at 5 minutes',
    () {
      expect(
        [for (var i = 0; i < 9; i++) defaultSyncRetryDelay(i)],
        const [
          Duration(seconds: 2),
          Duration(seconds: 8),
          Duration(seconds: 30),
          Duration(seconds: 60),
          Duration(seconds: 120),
          Duration(seconds: 240),
          Duration(minutes: 5),
          Duration(minutes: 5),
          Duration(minutes: 5),
        ],
      );
    },
  );

  test('pending count is exposed, syncNow pushes and updates state', () async {
    final harness = _Harness();
    addTearDown(harness.dispose);

    expect(harness.state, const SyncState());

    await harness.addEntry();
    await harness.addEntry(name: 'Tempe');
    await harness.controller.refreshPendingCount();
    expect(harness.state.pendingCount, 2);
    expect(harness.state.status, SyncStatus.idle);

    await harness.controller.syncNow();

    expect(harness.state.status, SyncStatus.idle);
    expect(harness.state.pendingCount, 0);
    expect(harness.state.lastError, isNull);
    expect(harness.state.lastSyncedAt, isNotNull);
    expect(harness.backend.count('entries'), 2);
    expect(harness.timers.timers, isEmpty);
  });

  test('no session keeps the controller idle and does nothing', () async {
    final harness = _Harness(userId: null);
    addTearDown(harness.dispose);

    await harness.controller.syncNow();

    expect(harness.state.status, SyncStatus.idle);
    expect(harness.state.pendingCount, 0);
    expect(harness.state.lastSyncedAt, isNull);
    expect(harness.remote.pullDeltaCalls, isEmpty);
    expect(harness.timers.timers, isEmpty);
  });

  test(
    'retryable failure schedules retries with 2s, 8s, 30s... capped at 5 min',
    () async {
      final harness = _Harness();
      addTearDown(harness.dispose);

      await harness.addEntry();
      harness.remote.persistentUpsertError = const SyncRemoteException(
        'offline',
        retryable: true,
      );

      await harness.controller.syncNow();

      expect(harness.state.status, SyncStatus.error);
      expect(harness.state.lastError, contains('offline'));
      expect(harness.state.pendingCount, 1);
      expect(harness.state.lastSyncedAt, isNull);
      expect(harness.timers.active, hasLength(1));
      expect(harness.timers.delays, [const Duration(seconds: 2)]);

      // Fire eight scheduled retries; each one fails again and schedules the
      // next attempt until the delay is capped at 5 minutes.
      for (var i = 1; i <= 8; i++) {
        harness.timers.active.single.fire();
        await pumpEventQueue();
        expect(harness.state.status, SyncStatus.error);
        expect(harness.timers.active, hasLength(1));
      }

      expect(harness.timers.delays, const [
        Duration(seconds: 2),
        Duration(seconds: 8),
        Duration(seconds: 30),
        Duration(seconds: 60),
        Duration(seconds: 120),
        Duration(seconds: 240),
        Duration(minutes: 5),
        Duration(minutes: 5),
        Duration(minutes: 5),
      ]);

      final outbox = await harness.db.select(harness.db.outbox).get();
      expect(outbox, hasLength(1));
      expect(outbox.single.attempts, 9);
      expect(outbox.single.lastError, 'offline');

      // Network comes back: the next scheduled retry succeeds and leaves the
      // controller idle with no timer.
      harness.remote.persistentUpsertError = null;
      harness.timers.active.single.fire();
      await pumpEventQueue();

      expect(harness.state.status, SyncStatus.idle);
      expect(harness.state.pendingCount, 0);
      expect(harness.state.lastSyncedAt, isNotNull);
      expect(harness.state.lastError, isNull);
      expect(harness.timers.active, isEmpty);
      expect(harness.backend.count('entries'), 1);
    },
  );

  test('manual syncNow cancels the pending retry and resets the backoff', () async {
    final harness = _Harness();
    addTearDown(harness.dispose);

    await harness.addEntry();
    harness.remote.persistentUpsertError = const SyncRemoteException(
      'offline',
      retryable: true,
    );
    await harness.controller.syncNow();
    expect(harness.timers.active.single.delay, const Duration(seconds: 2));

    // Manual retry while still offline: a fresh 2s timer replaces the old one.
    await harness.controller.syncNow();
    expect(harness.timers.timers, hasLength(2));
    expect(harness.timers.timers.first.isActive, isFalse);
    expect(harness.timers.active.single.delay, const Duration(seconds: 2));

    harness.remote.persistentUpsertError = null;
    await harness.controller.syncNow();

    expect(harness.state.status, SyncStatus.idle);
    expect(harness.state.pendingCount, 0);
    expect(harness.timers.active, isEmpty);
    expect(harness.timers.delays, [
      const Duration(seconds: 2),
      const Duration(seconds: 2),
    ]);
  });

  test(
    'permanent failure ends in error state without scheduling a retry',
    () async {
      final harness = _Harness();
      addTearDown(harness.dispose);

      await harness.addEntry();
      harness.remote.persistentUpsertError = const SyncRemoteException(
        'bad row',
        retryable: false,
        statusCode: 400,
      );

      await harness.controller.syncNow();

      expect(harness.state.status, SyncStatus.error);
      expect(harness.state.lastError, 'Sebagian data gagal disinkronkan.');
      expect(harness.state.pendingCount, 0);
      expect(harness.state.lastSyncedAt, isNotNull);
      expect(harness.failures, hasLength(1));
      expect(harness.timers.timers, isEmpty);
      expect(await harness.db.select(harness.db.outbox).get(), isEmpty);
    },
  );

  test(
    'auth failure signs out, keeps the outbox row and schedules a retry',
    () async {
      var signOuts = 0;
      final harness = _Harness(
        refreshSession: () async => false,
        signOut: () async {
          signOuts++;
        },
      );
      addTearDown(harness.dispose);

      await harness.addEntry();
      harness.remote.persistentUpsertError = const PostgrestException(
        message: 'JWT expired',
        code: 'PGRST301',
      );

      await harness.controller.syncNow();

      expect(signOuts, 1);
      expect(harness.state.status, SyncStatus.error);
      expect(harness.state.lastError, contains('JWT expired'));
      expect(harness.state.pendingCount, 1);
      expect(harness.failures, isEmpty);
      expect(harness.timers.active, hasLength(1));
      expect(await harness.db.select(harness.db.outbox).get(), hasLength(1));
    },
  );

  test(
    'clearUserData cancels retries, wipes local user data and resets state',
    () async {
      final harness = _Harness();
      addTearDown(harness.dispose);

      await harness.addEntry();
      await harness.controller.syncNow();
      expect(harness.state.lastSyncedAt, isNotNull);

      // Create another pending write and a pending retry, then sign out.
      await harness.addEntry(name: 'Belum tersinkron');
      harness.remote.persistentUpsertError = const SyncRemoteException(
        'offline',
        retryable: true,
      );
      await harness.controller.syncNow();
      expect(harness.timers.active, hasLength(1));
      expect(harness.state.status, SyncStatus.error);

      await harness.controller.clearUserData();

      expect(harness.state, const SyncState());
      expect(harness.timers.active, isEmpty);
      expect(await harness.db.select(harness.db.entries).get(), isEmpty);
      expect(await harness.db.select(harness.db.outbox).get(), isEmpty);
      expect(await harness.db.select(harness.db.syncCursors).get(), isEmpty);
    },
  );

  test('session bridge syncs on sign-in, clears on sign-out and switches users cleanly', () async {
    final backend = FakeSyncBackend();
    final db = openTestDatabase();
    final timers = ManualTimerFactory();
    final sessions = ValueNotifier<Session?>(_fakeSession('user-1'));
    addTearDown(() async {
      sessions.dispose();
      await db.close();
    });

    // No RLS filter on the fake: the engine must reject rows of another user.
    final remote = FakeSyncRemote(backend);
    final engine = SyncEngine(
      db: db,
      remote: remote,
      currentUserId: () => sessions.value?.user.id,
    );
    final container = ProviderContainer(
      overrides: [
        sessionNotifierProvider.overrideWithValue(sessions),
        syncEngineProvider.overrideWithValue(engine),
        syncTimerFactoryProvider.overrideWithValue(timers.create),
      ],
    );
    addTearDown(container.dispose);

    final writer = SyncWriter(db);
    await writer.addEntry(
      userId: 'user-1',
      name: 'Nasi Putih',
      kcal100g: 130,
      qtyG: 150,
      meal: Meal.lunch,
      loggedDate: DateTime(2026, 12, 14),
    );

    // Watching the bridge triggers the initial sync for the existing session.
    container.read(syncSessionBridgeProvider);
    await pumpEventQueue();

    expect(container.read(syncControllerProvider).status, SyncStatus.idle);
    expect(container.read(syncControllerProvider).pendingCount, 0);
    expect(backend.count('entries'), 1);

    // Sign out: local user data is wiped and the state resets.
    sessions.value = null;
    await pumpEventQueue();

    expect(await db.select(db.entries).get(), isEmpty);
    expect(await db.select(db.outbox).get(), isEmpty);
    expect(container.read(syncControllerProvider), const SyncState());

    // Sign in as another user: local data stays clean and a sync runs for the
    // new user (user-1's remote rows are not pulled into user-2's device).
    final pullsBefore = remote.pullDeltaCalls.length;
    sessions.value = _fakeSession('user-2');
    await pumpEventQueue();

    final state = container.read(syncControllerProvider);
    expect(state.status, SyncStatus.idle);
    expect(state.lastSyncedAt, isNotNull);
    expect(remote.pullDeltaCalls.length, greaterThan(pullsBefore));
    expect(await db.select(db.entries).get(), isEmpty);
    expect(await db.select(db.outbox).get(), isEmpty);
  });
}
