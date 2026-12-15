import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'sync_engine.dart';
import 'sync_providers.dart';
import 'sync_state.dart';

/// Returns the delay before retry number [attempt] (0-based).
typedef SyncDelay = Duration Function(int attempt);

/// Creates the timer used for scheduled retries. Injectable so tests can drive
/// the backoff deterministically without waiting.
typedef SyncTimerFactory = Timer Function(
  Duration delay,
  void Function() callback,
);

/// Retry schedule: 2s, 8s, 30s, then doubling up to the 5 minute cap.
const List<Duration> kSyncRetrySchedule = [
  Duration(seconds: 2),
  Duration(seconds: 8),
  Duration(seconds: 30),
  Duration(seconds: 60),
  Duration(seconds: 120),
  Duration(seconds: 240),
  Duration(minutes: 5),
];

/// Upper bound for any retry delay.
const Duration kSyncMaxRetryDelay = Duration(minutes: 5);

/// Default backoff for a failed sync run, in memory only (not persisted).
Duration defaultSyncRetryDelay(int attempt) {
  if (attempt < 0) return kSyncRetrySchedule.first;
  if (attempt < kSyncRetrySchedule.length) return kSyncRetrySchedule[attempt];
  return kSyncMaxRetryDelay;
}

/// Owns the exposed [SyncState], runs [SyncEngine.sync] on demand and schedules
/// retries with backoff while the app is running.
class SyncController extends Notifier<SyncState> {
  Timer? _retryTimer;
  int _retryAttempt = 0;
  Future<void>? _activeRun;
  int _generation = 0;
  bool _disposed = false;

  SyncEngine get _engine => ref.read(syncEngineProvider);
  SyncDelay get _retryDelay => ref.read(syncRetryDelayProvider);
  SyncTimerFactory get _timerFactory => ref.read(syncTimerFactoryProvider);

  @override
  SyncState build() {
    _disposed = false;
    ref.onDispose(() {
      _disposed = true;
      _retryTimer?.cancel();
      _retryTimer = null;
    });
    unawaited(refreshPendingCount());
    return const SyncState();
  }

  /// Re-reads the outbox size. Cheap local query; call after local writes when
  /// a pending badge should update before the next sync.
  Future<void> refreshPendingCount() async {
    try {
      final pending = await _engine.pendingCount();
      if (_disposed || state.pendingCount == pending) return;
      state = state.copyWith(pendingCount: pending);
    } catch (_) {
      // A failed bookkeeping read must never break the UI; the next sync
      // refreshes the count anyway.
    }
  }

  /// Runs a sync immediately, cancelling any scheduled retry and resetting the
  /// backoff counter. Never throws: failures are surfaced through [state].
  Future<void> syncNow() {
    _cancelRetry();
    _retryAttempt = 0;
    return _startRun();
  }

  /// Wipes the local data of the signed-out user and resets the sync state.
  ///
  /// Call this when the session becomes `null` (or changes user). T2 wires it
  /// through `syncSessionBridgeProvider` or directly from the account flow.
  Future<void> clearUserData() async {
    _cancelRetry();
    _retryAttempt = 0;
    _generation++;
    try {
      await _engine.clearUserData();
    } finally {
      if (!_disposed) {
        state = const SyncState();
      }
    }
  }

  Future<void> _startRun() {
    final active = _activeRun;
    if (active != null) return active;

    final generation = _generation;
    final run = _runSync(generation);
    _activeRun = run;
    unawaited(
      run.whenComplete(() {
        if (identical(_activeRun, run)) _activeRun = null;
      }),
    );
    return run;
  }

  Future<void> _runSync(int generation) async {
    if (_disposed || _generation != generation) return;
    state = state.copyWith(status: SyncStatus.syncing, lastError: null);

    try {
      final result = await _engine.sync();
      if (_disposed || _generation != generation) return;

      if (!result.didSync) {
        _cancelRetry();
        state = state.copyWith(
          status: SyncStatus.idle,
          pendingCount: result.pendingCount,
          lastError: null,
        );
        return;
      }

      if (result.permanentFailures.isNotEmpty) {
        _cancelRetry();
        _retryAttempt = 0;
        state = SyncState(
          status: SyncStatus.error,
          pendingCount: result.pendingCount,
          lastSyncedAt: result.lastSyncedAt ?? state.lastSyncedAt,
          lastError: 'Sebagian data gagal disinkronkan.',
        );
        return;
      }

      _cancelRetry();
      _retryAttempt = 0;
      state = SyncState(
        status: SyncStatus.idle,
        pendingCount: result.pendingCount,
        lastSyncedAt: result.lastSyncedAt ?? state.lastSyncedAt,
      );
    } on SyncException catch (error) {
      if (_disposed || _generation != generation) return;
      await _handleFailure(
        error.message,
        retryable: error.retryable,
        generation: generation,
      );
    } catch (error) {
      if (_disposed || _generation != generation) return;
      await _handleFailure(
        'Sinkronisasi gagal: $error',
        retryable: true,
        generation: generation,
      );
    }
  }

  Future<void> _handleFailure(
    String message, {
    required bool retryable,
    required int generation,
  }) async {
    var pending = state.pendingCount;
    try {
      pending = await _engine.pendingCount();
    } catch (_) {
      // Keep the previous count when the local read fails.
    }
    if (_disposed || _generation != generation) return;

    state = state.copyWith(
      status: SyncStatus.error,
      pendingCount: pending,
      lastError: message,
    );
    if (retryable) {
      _scheduleRetry(generation);
    } else {
      _cancelRetry();
    }
  }

  void _scheduleRetry(int generation) {
    _retryTimer?.cancel();
    final delay = _retryDelay(_retryAttempt);
    _retryAttempt++;
    _retryTimer = _timerFactory(delay, () {
      _retryTimer = null;
      if (_disposed || _generation != generation) return;
      unawaited(_startRun());
    });
  }

  void _cancelRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
  }
}
