import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/sync/sync_controller.dart';
import 'package:kalori/core/sync/sync_providers.dart';
import 'package:kalori/core/sync/sync_state.dart';
import 'package:kalori/core/sync/sync_ui_providers.dart';
import 'package:kalori/features/diary/presentation/home_page.dart';
import 'package:kalori/features/foods/food_providers.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';

import 'diary_test_support.dart';

class _FakeSyncController extends SyncController {
  _FakeSyncController(this.events);

  final List<String> events;

  @override
  SyncState build() => const SyncState();

  @override
  Future<void> refreshPendingCount() async {
    events.add('refreshPendingCount');
  }

  @override
  Future<void> syncNow() async {
    events.add('syncNow');
  }
}

Widget _buildHome(
  DiaryHarness harness, {
  SyncState? status,
  bool overrideStatus = true,
  Future<void> Function()? trigger,
}) {
  return ProviderScope(
    overrides: [
      appDatabaseProvider.overrideWithValue(harness.db),
      currentUserIdProvider.overrideWithValue(testUserId),
      postWriteSyncTriggerProvider.overrideWithValue(() {}),
      if (overrideStatus) syncStatusViewProvider.overrideWithValue(status),
      if (trigger != null) manualSyncTriggerProvider.overrideWithValue(trigger),
    ],
    child: wrapTestApp(const HomePage()),
  );
}

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('id_ID');
  });

  test('syncStatusViewProvider defaults to null in widget tests', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(syncStatusViewProvider), isNull);
  });

  test(
    'manualSyncTriggerProvider default refreshes pending then syncs',
    () async {
      final events = <String>[];
      final container = ProviderContainer(
        overrides: [
          syncControllerProvider.overrideWith(
            () => _FakeSyncController(events),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(manualSyncTriggerProvider)();
      expect(events, ['refreshPendingCount', 'syncNow']);
    },
  );

  test(
    'syncStatusViewProvider can be overridden with live controller state',
    () {
      final events = <String>[];
      final container = ProviderContainer(
        overrides: [
          syncControllerProvider.overrideWith(
            () => _FakeSyncController(events),
          ),
          syncStatusViewProvider.overrideWith(
            (ref) => ref.watch(syncControllerProvider),
          ),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(syncStatusViewProvider), const SyncState());
    },
  );

  testWidgets('null status hides every sync UI element', (tester) async {
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);

    await tester.pumpWidget(_buildHome(harness, overrideStatus: false));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('sync-pending-badge')), findsNothing);
    expect(find.byKey(const Key('sync-syncing-indicator')), findsNothing);
    expect(find.byKey(const Key('sync-error-banner')), findsNothing);
    expect(find.byKey(const Key('sync-retry-button')), findsNothing);
    expect(find.text('Menyinkronkan…'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('idle state with pending rows shows the ink outline pill', (
    tester,
  ) async {
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);

    await tester.pumpWidget(
      _buildHome(
        harness,
        status: const SyncState(status: SyncStatus.idle, pendingCount: 3),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('sync-pending-badge')), findsOneWidget);
    expect(find.text('3 belum tersinkron'), findsOneWidget);
    expect(find.byKey(const Key('sync-syncing-indicator')), findsNothing);
    expect(find.byKey(const Key('sync-error-banner')), findsNothing);
  });

  testWidgets('syncing state shows the subtle syncing indicator', (
    tester,
  ) async {
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);

    await tester.pumpWidget(
      _buildHome(
        harness,
        status: const SyncState(status: SyncStatus.syncing, pendingCount: 2),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('sync-syncing-indicator')), findsOneWidget);
    expect(find.text('Menyinkronkan…'), findsOneWidget);
    expect(find.byKey(const Key('sync-pending-badge')), findsNothing);
    expect(find.byKey(const Key('sync-error-banner')), findsNothing);
  });

  testWidgets('idle with zero pending renders nothing', (tester) async {
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);

    await tester.pumpWidget(_buildHome(harness, status: const SyncState()));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('sync-pending-badge')), findsNothing);
    expect(find.byKey(const Key('sync-syncing-indicator')), findsNothing);
    expect(find.byKey(const Key('sync-error-banner')), findsNothing);
  });

  testWidgets('error state shows neutral copy and retry calls the trigger', (
    tester,
  ) async {
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);

    var triggerCalls = 0;
    await tester.pumpWidget(
      _buildHome(
        harness,
        status: const SyncState(
          status: SyncStatus.error,
          pendingCount: 1,
          lastError: 'offline',
        ),
        trigger: () async {
          triggerCalls++;
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('sync-error-banner')), findsOneWidget);
    expect(
      find.text('Sebagian data belum tersinkron. Coba lagi.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('sync-retry-button')), findsOneWidget);
    expect(find.byKey(const Key('sync-pending-badge')), findsNothing);

    await tester.tap(find.byKey(const Key('sync-retry-button')));
    await tester.pumpAndSettle();

    expect(triggerCalls, 1);
  });

  testWidgets('retry failures are swallowed without crashing the dashboard', (
    tester,
  ) async {
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);

    await tester.pumpWidget(
      _buildHome(
        harness,
        status: const SyncState(status: SyncStatus.error),
        trigger: () async => throw StateError('boom'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('sync-retry-button')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('home-page')), findsOneWidget);
  });

  testWidgets('pull-to-refresh calls the manual sync trigger', (tester) async {
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);

    var triggerCalls = 0;
    await tester.pumpWidget(
      _buildHome(
        harness,
        status: const SyncState(),
        trigger: () async {
          triggerCalls++;
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('diary-home-refresh')), findsOneWidget);
    final scroll = tester.widget<SingleChildScrollView>(
      find.byKey(const Key('diary-home-scroll')),
    );
    expect(scroll.physics, isA<AlwaysScrollableScrollPhysics>());

    await tester.fling(
      find.byKey(const Key('diary-home-scroll')),
      const Offset(0, 320),
      1000,
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(triggerCalls, 1);
    expect(find.byKey(const Key('home-page')), findsOneWidget);
  });

  testWidgets('pull-to-refresh completes even if the trigger throws', (
    tester,
  ) async {
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);

    await tester.pumpWidget(
      _buildHome(
        harness,
        status: const SyncState(),
        trigger: () async => throw StateError('offline'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.fling(
      find.byKey(const Key('diary-home-scroll')),
      const Offset(0, 320),
      1000,
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('home-page')), findsOneWidget);
  });
}
