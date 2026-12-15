import 'dart:async';

import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_providers.dart';
import '../../core/db/app_database.dart';
import '../../core/db/db_providers.dart';
import '../../core/sync/sync_providers.dart';

/// Id of the signed-in Supabase user, or `null` when signed out.
///
/// Reactive to [sessionNotifierProvider]: the notifier keeps the same identity
/// while its `value` changes, so this provider listens to it and invalidates
/// itself whenever the session changes. Tests override this with a fixed
/// string so they never need a real Supabase [Session].
final currentUserIdProvider = Provider<String?>((ref) {
  final sessions = ref.watch(sessionNotifierProvider);

  void onSessionChanged() {
    if (ref.mounted) {
      ref.invalidateSelf();
    }
  }

  sessions.addListener(onSessionChanged);
  ref.onDispose(() => sessions.removeListener(onSessionChanged));

  return sessions.value?.user.id;
});

/// Loads the signed-in user's profile from the local database, or `null` when
/// the user has not completed onboarding yet.
final profileProvider = AsyncNotifierProvider<ProfileController, Profile?>(
  ProfileController.new,
);

/// Owns [profileProvider]: loads on session/database changes and exposes
/// [reload] to refresh after a profile write (onboarding, profile edit).
class ProfileController extends AsyncNotifier<Profile?> {
  @override
  Future<Profile?> build() async {
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) {
      return null;
    }
    final db = ref.watch(appDatabaseProvider);

    // The initial sync (and later pulls) write the profile directly into
    // Drift. Re-read it so the route guard and dashboard see a remotely
    // restored profile without requiring a reload.
    final updates = db
        .tableUpdates(TableUpdateQuery.onAllTables([db.profiles]))
        .listen((_) => unawaited(reload()));
    ref.onDispose(updates.cancel);

    return db.profileDao.getProfile(userId);
  }

  /// Re-reads the current user's profile from the local database and publishes
  /// it as [AsyncData] without flashing a loading state.
  ///
  /// The router guard listens to this provider, so awaiting this after a
  /// profile save lets the guard redirect out of `/onboarding` immediately.
  Future<Profile?> reload() async {
    final userId = ref.read(currentUserIdProvider);
    Profile? profile;
    if (userId != null) {
      final db = ref.read(appDatabaseProvider);
      profile = await db.profileDao.getProfile(userId);
    }
    if (ref.mounted) {
      state = AsyncData(profile);
    }
    return profile;
  }
}

/// Widget-side helper: re-reads the profile after a write.
Future<Profile?> refreshProfile(WidgetRef ref) {
  return ref.read(profileProvider.notifier).reload();
}

/// Fires the post-onboarding sync without blocking navigation.
///
/// The default implementation asks [SyncController] for a fresh pending count
/// and starts a sync run; failures stay in the controller's [SyncState]. Tests
/// override this provider so widget tests never construct the Supabase-backed
/// sync engine.
final onboardingSyncTriggerProvider = Provider<void Function()>((ref) {
  return () {
    unawaited(_triggerSync(ref));
  };
});

Future<void> _triggerSync(Ref ref) async {
  try {
    final controller = ref.read(syncControllerProvider.notifier);
    unawaited(controller.refreshPendingCount());
    await controller.syncNow();
  } catch (error) {
    debugPrint('Onboarding: sync trigger failed: $error');
  }
}
