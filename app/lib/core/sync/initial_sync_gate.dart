import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the first user sync of the current session has completed.
///
/// The onboarding route guard must not send a returning user to onboarding just
/// because their profile has not been pulled into the local Drift database yet
/// (fresh device / fresh browser storage). While the gate is [checking] the
/// router keeps the current location; once the first sync completes, the guard
/// can decide between onboarding and the dashboard.
///
/// The default is [ready] so widget tests and signed-out starts behave exactly
/// as before; only the real session bridge (active through `AppBootstrap`)
/// flips it to [checking].
enum InitialSyncGateStatus { checking, ready }

class InitialSyncGate extends Notifier<InitialSyncGateStatus> {
  @override
  InitialSyncGateStatus build() => InitialSyncGateStatus.ready;

  /// A session appeared and its first sync is in flight.
  void start() {
    state = InitialSyncGateStatus.checking;
  }

  /// The first sync finished (successfully) or the user signed out.
  void finish() {
    state = InitialSyncGateStatus.ready;
  }
}

final initialSyncGateProvider =
    NotifierProvider<InitialSyncGate, InitialSyncGateStatus>(
      InitialSyncGate.new,
    );
