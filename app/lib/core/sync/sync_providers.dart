import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_providers.dart';
import '../auth/auth_retry.dart';
import '../db/db_providers.dart';
import '../supabase/supabase_providers.dart';
import 'initial_sync_gate.dart';
import 'sync_controller.dart';
import 'sync_engine.dart';
import 'sync_remote.dart';
import 'sync_state.dart';
import 'sync_writer.dart';

/// Remote used by the sync engine. Override in tests with a fake.
final syncRemoteProvider = Provider<SyncRemote>((ref) {
  return SupabaseSyncRemote(ref.watch(supabaseClientProvider));
});

/// Telemetry seam for permanently failed outbox rows (`sync_error`, T4.3 will
/// override this provider). `null` until analytics is wired.
final syncFailureHandlerProvider = Provider<SyncFailureHandler?>((ref) => null);

/// The sync engine bound to the local database and the current Supabase
/// session. Lazy: nothing here touches `Supabase.instance` until read.
final syncEngineProvider = Provider<SyncEngine>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final recovery = AuthRecovery.forClient(client);
  return SyncEngine(
    db: ref.watch(appDatabaseProvider),
    remote: ref.watch(syncRemoteProvider),
    currentUserId: () => client.auth.currentSession?.user.id,
    onPermanentFailure: ref.watch(syncFailureHandlerProvider),
    refreshSession: recovery.refresh,
    signOut: recovery.signOutSafely,
  );
});

/// Transactional write path (local write + outbox in one transaction).
final syncWriterProvider = Provider<SyncWriter>((ref) {
  return SyncWriter(ref.watch(appDatabaseProvider));
});

/// Backoff schedule used by [SyncController]; overridable in tests.
final syncRetryDelayProvider = Provider<SyncDelay>(
  (ref) => defaultSyncRetryDelay,
);

/// Timer factory used by [SyncController]; overridable in tests.
final syncTimerFactoryProvider = Provider<SyncTimerFactory>(
  (ref) =>
      (delay, callback) => Timer(delay, callback),
);

/// Exposes [SyncState] (idle/syncing/error, pending count, last synced at,
/// last error) and `syncNow()` / `clearUserData()`.
final syncControllerProvider = NotifierProvider<SyncController, SyncState>(
  SyncController.new,
);

/// Keeps the sync controller in step with the auth session.
///
/// [KaloriApp] does not watch this yet (T1.3 must not make the app depend on
/// Supabase). T2 should read/watch [syncSessionBridgeProvider] once from the
/// app shell so that:
///  * signing out (or switching accounts) calls `clearUserData()`;
///  * signing in triggers an initial `syncNow()`.
final syncSessionBridgeProvider = Provider<SyncSessionBridge>((ref) {
  final sessions = ref.watch(sessionNotifierProvider);
  final controller = ref.read(syncControllerProvider.notifier);
  final gate = ref.read(initialSyncGateProvider.notifier);
  var lastUserId = sessions.value?.user.id;

  // A successful run means the profile (if it exists remotely) is now local.
  // This also covers retries that finish after the initial failed attempt.
  ref.listen<SyncState>(syncControllerProvider, (previous, next) {
    if (sessions.value != null && next.status == SyncStatus.idle) {
      gate.finish();
    }
  });

  void onSessionChanged() {
    final nextUserId = sessions.value?.user.id;
    if (nextUserId == lastUserId) return;
    lastUserId = nextUserId;
    if (nextUserId == null) {
      unawaited(
        Future<void>.microtask(() async {
          gate.finish();
          await controller.clearUserData();
        }),
      );
    } else {
      unawaited(
        Future<void>.microtask(() async {
          // The returning user may have a profile on the server but not
          // locally yet: hold the onboarding redirect until the first sync
          // completes.
          gate.start();
          await controller.clearUserData();
          await controller.syncNow();
        }),
      );
    }
  }

  sessions.addListener(onSessionChanged);
  ref.onDispose(() => sessions.removeListener(onSessionChanged));

  if (lastUserId != null) {
    // Deferred: a provider must not mutate another provider's state while the
    // widget tree is building.
    unawaited(
      Future<void>.microtask(() async {
        gate.start();
        await controller.syncNow();
      }),
    );
  }

  return const SyncSessionBridge._();
});

/// Handle returned by [syncSessionBridgeProvider].
class SyncSessionBridge {
  const SyncSessionBridge._();
}
