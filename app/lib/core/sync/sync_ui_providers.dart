import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'sync_providers.dart';
import 'sync_state.dart';

/// UI-facing sync snapshot for the dashboard header.
///
/// The default is `null`, so widget tests that mount `HomePage` or `KaloriApp`
/// without overriding it never construct the Supabase-backed sync controller.
/// `main.dart` overrides this provider with `ref.watch(syncControllerProvider)`
/// so production renders live state.
final syncStatusViewProvider = Provider<SyncState?>((ref) => null);

/// Manual sync action used by retry and pull-to-refresh.
///
/// The default refreshes the outbox count and starts `SyncController.syncNow`.
/// Widget tests override this provider with a fake so no Supabase client is
/// created when a refresh is triggered.
final manualSyncTriggerProvider = Provider<Future<void> Function()>((ref) {
  return () => _runManualSync(ref);
});

Future<void> _runManualSync(Ref ref) async {
  try {
    final controller = ref.read(syncControllerProvider.notifier);
    await controller.refreshPendingCount();
    await controller.syncNow();
  } catch (error) {
    debugPrint('Sync: manual sync failed: $error');
  }
}
