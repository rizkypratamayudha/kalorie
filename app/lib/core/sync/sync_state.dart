import 'package:flutter/foundation.dart';

/// Lifecycle of the sync controller.
enum SyncStatus { idle, syncing, error }

/// UI-facing snapshot of the sync engine (`tech-stack.md` §7).
///
/// `lastError` carries diagnostic text for logs and tests. The account/sync
/// banner in T2 should key off `status == SyncStatus.error` and show the fixed
/// copy from the plan ("Sebagian data gagal disinkronkan.") when
/// `pendingCount == 0`, or a retry hint while rows are still queued.
@immutable
class SyncState {
  const SyncState({
    this.status = SyncStatus.idle,
    this.pendingCount = 0,
    this.lastSyncedAt,
    this.lastError,
  });

  final SyncStatus status;

  /// Number of outbox rows still waiting to be pushed.
  final int pendingCount;

  /// When the last completed sync run finished, in UTC.
  final DateTime? lastSyncedAt;

  /// Last error message, `null` when the last run succeeded.
  final String? lastError;

  static const Object _unset = Object();

  SyncState copyWith({
    SyncStatus? status,
    int? pendingCount,
    Object? lastSyncedAt = _unset,
    Object? lastError = _unset,
  }) {
    return SyncState(
      status: status ?? this.status,
      pendingCount: pendingCount ?? this.pendingCount,
      lastSyncedAt: identical(lastSyncedAt, _unset)
          ? this.lastSyncedAt
          : lastSyncedAt as DateTime?,
      lastError: identical(lastError, _unset)
          ? this.lastError
          : lastError as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is SyncState &&
        other.status == status &&
        other.pendingCount == pendingCount &&
        other.lastSyncedAt == lastSyncedAt &&
        other.lastError == lastError;
  }

  @override
  int get hashCode =>
      Object.hash(status, pendingCount, lastSyncedAt, lastError);

  @override
  String toString() =>
      'SyncState(status: ${status.name}, pendingCount: $pendingCount, '
      'lastSyncedAt: $lastSyncedAt, lastError: $lastError)';
}
