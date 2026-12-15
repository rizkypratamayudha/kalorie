import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/app/app_bootstrap.dart';
import 'package:kalori/core/auth/auth_providers.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/catalog_seeder.dart';
import 'package:kalori/core/db/catalog_sync.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/sync/catalog_providers.dart';
import 'package:kalori/core/sync/catalog_remote.dart';
import 'package:kalori/core/sync/sync_engine.dart';
import 'package:kalori/core/sync/sync_providers.dart';
import 'package:kalori/core/sync/sync_writer.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../db/test_database.dart';
import '../sync/fake_sync_remote.dart';

const String _userId = 'user-1';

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

class _NoopCatalogRemote implements CatalogRemote {
  @override
  Future<int> fetchVersion() async => 1;

  @override
  Future<List<Map<String, dynamic>>> pullFoodsPage({
    String? cursorTs,
    String? cursorId,
    int limit = 500,
  }) async => const [];
}

class _RecordingSeeder extends CatalogSeeder {
  _RecordingSeeder(
    super.db, {
    required this.log,
    this.result,
    this.error,
  });

  final List<String> log;
  final CatalogSeedResult? result;
  final Object? error;

  @override
  Future<CatalogSeedResult> seedIfNeeded() async {
    log.add('seed');
    final failure = error;
    if (failure != null) throw failure;
    return result ??
        const CatalogSeedResult(
          status: CatalogSeedStatus.upToDate,
          inserted: 0,
          skipped: 0,
          version: 1,
          alreadySeeded: true,
        );
  }
}

class _RecordingCatalogSync extends CatalogSync {
  _RecordingCatalogSync({
    required super.db,
    required super.remote,
    required this.log,
    this.result,
    this.error,
  });

  final List<String> log;
  final CatalogSyncResult? result;
  final Object? error;

  @override
  Future<CatalogSyncResult> sync() async {
    log.add('catalog');
    final failure = error;
    if (failure != null) throw failure;
    return result ??
        const CatalogSyncResult(
          status: CatalogSyncStatus.upToDate,
          pulledRows: 0,
          version: 1,
        );
  }
}

class _Harness {
  _Harness({
    Session? session,
    this.seedResult,
    this.seedError,
    this.catalogResult,
    this.catalogError,
  }) {
    db = openTestDatabase();
    sessions = ValueNotifier<Session?>(session);
    remote = FakeSyncRemote(backend, userId: _userId)
      ..beforePullDelta = (table) async {
        log.add('userSync');
      };
    engine = SyncEngine(
      db: db,
      remote: remote,
      currentUserId: () => sessions.value?.user.id,
    );
    container = ProviderContainer(
      overrides: [
        sessionNotifierProvider.overrideWithValue(sessions),
        appDatabaseProvider.overrideWithValue(db),
        catalogSeederProvider.overrideWith(
          (ref) => _RecordingSeeder(
            db,
            log: log,
            result: seedResult,
            error: seedError,
          ),
        ),
        catalogSyncProvider.overrideWith(
          (ref) => _RecordingCatalogSync(
            db: db,
            remote: _NoopCatalogRemote(),
            log: log,
            result: catalogResult,
            error: catalogError,
          ),
        ),
        syncEngineProvider.overrideWithValue(engine),
      ],
    );
  }

  final CatalogSeedResult? seedResult;
  final Object? seedError;
  final CatalogSyncResult? catalogResult;
  final Object? catalogError;

  final FakeSyncBackend backend = FakeSyncBackend();
  final List<String> log = [];
  late final AppDatabase db;
  late final ValueNotifier<Session?> sessions;
  late final FakeSyncRemote remote;
  late final SyncEngine engine;
  late final ProviderContainer container;

  Widget build() {
    return UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: AppBootstrap(child: Text('isi aplikasi', key: Key('child'))),
      ),
    );
  }

  Future<void> dispose() async {
    container.dispose();
    sessions.dispose();
    await db.close();
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('startup runs seed, then catalog sync, then user sync', (
    tester,
  ) async {
    final harness = _Harness(session: _fakeSession(_userId));
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await _settle(tester);

    expect(find.byKey(const Key('child')), findsOneWidget);
    expect(harness.log, containsAllInOrder(['seed', 'catalog', 'userSync']));
    expect(harness.log.where((entry) => entry == 'seed'), hasLength(1));
    expect(harness.log.where((entry) => entry == 'catalog'), hasLength(1));
    expect(harness.remote.pullDeltaCalls, isNotEmpty);
  });

  testWidgets('signed-out startup waits; signing in runs the pipeline and sync', (
    tester,
  ) async {
    final harness = _Harness();
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await _settle(tester);

    expect(find.byKey(const Key('child')), findsOneWidget);
    expect(harness.log, isEmpty);
    expect(harness.remote.pullDeltaCalls, isEmpty);

    harness.sessions.value = _fakeSession(_userId);
    await _settle(tester);

    final seedIndex = harness.log.indexOf('seed');
    final catalogIndex = harness.log.indexOf('catalog');
    expect(seedIndex, isNonNegative);
    expect(catalogIndex, greaterThan(seedIndex));
    expect(harness.log, contains('userSync'));
    expect(harness.remote.pullDeltaCalls, isNotEmpty);
  });

  testWidgets('startup failures are logged, non-blocking and do not stop sync', (
    tester,
  ) async {
    final harness = _Harness(
      session: _fakeSession(_userId),
      seedError: StateError('seed boom'),
      catalogError: StateError('catalog boom'),
    );
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await _settle(tester);

    expect(find.byKey(const Key('child')), findsOneWidget);
    expect(harness.log, containsAllInOrder(['seed', 'catalog', 'userSync']));
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed seed result and offline catalog result still let sync run', (
    tester,
  ) async {
    final harness = _Harness(
      session: _fakeSession(_userId),
      seedResult: const CatalogSeedResult.failed('asset missing'),
      catalogResult: const CatalogSyncResult(
        status: CatalogSyncStatus.offline,
        pulledRows: 0,
        version: null,
        error: 'offline',
      ),
    );
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await _settle(tester);

    expect(find.byKey(const Key('child')), findsOneWidget);
    expect(harness.log, containsAllInOrder(['seed', 'catalog', 'userSync']));
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps the session bridge alive: syncs, clears on sign-out and re-syncs', (
    tester,
  ) async {
    final harness = _Harness(session: _fakeSession(_userId));
    addTearDown(harness.dispose);

    // A local entry queued before startup is pushed by the initial user sync.
    await SyncWriter(harness.db).addEntry(
      userId: _userId,
      name: 'Nasi putih',
      kcal100g: 130,
      qtyG: 150,
      meal: Meal.lunch,
      loggedDate: DateTime(2026, 12, 15),
    );

    await tester.pumpWidget(harness.build());
    await _settle(tester);

    expect(harness.backend.count('entries'), 1);
    expect(await harness.db.select(harness.db.entries).get(), hasLength(1));
    expect(await harness.db.select(harness.db.outbox).get(), isEmpty);

    // Sign out: the bridge clears local user data.
    harness.sessions.value = null;
    await _settle(tester);
    expect(await harness.db.select(harness.db.entries).get(), isEmpty);
    expect(await harness.db.select(harness.db.outbox).get(), isEmpty);

    // Sign in again: the bridge pulls the server rows back into the local DB.
    harness.sessions.value = _fakeSession(_userId);
    await _settle(tester);
    expect(await harness.db.select(harness.db.entries).get(), hasLength(1));
  });
}
