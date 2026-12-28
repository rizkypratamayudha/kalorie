import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Session;

import '../core/auth/auth_providers.dart';
import '../core/db/catalog_seeder.dart';
import '../core/db/db_providers.dart';
import '../core/platform/online_listener.dart';
import '../core/pwa/app_update_service.dart';
import '../core/pwa/install_prompt_banner.dart';
import '../core/pwa/install_service.dart';
import '../core/sync/catalog_providers.dart';
import '../core/sync/sync_providers.dart';
import '../core/theme/theme_mode_provider.dart';

/// Bundled catalog seeder bound to the local database.
final catalogSeederProvider = Provider<CatalogSeeder>((ref) {
  return CatalogSeeder(ref.watch(appDatabaseProvider));
});

/// Startup side effects for the real app. Wrapped around `KaloriApp` only in
/// `main.dart` so the widget tests that mount `KaloriApp` directly never touch
/// the network, the database or Supabase.
///
/// What it wires:
///  * **Startup with a session**: seeds the bundled catalog
///    ([CatalogSeeder.seedIfNeeded]), then runs the versioned catalog sync
///    ([CatalogSync.sync]), then activates [syncSessionBridgeProvider] which
///    triggers the initial user sync. Every step is best-effort: failures are
///    logged with [debugPrint] and never block the UI.
///  * **App lifetime**: keeps [syncSessionBridgeProvider] alive so signing out
///    clears local user data and signing in (or switching users) clears and
///    triggers a sync.
///  * **Session changes**: whenever a session appears (or changes user) it
///    runs the catalog pipeline again (seed is idempotent) so a cold start
///    that began signed out still gets the local catalog, and the signed-in
///    user gets catalog updates.
class AppBootstrap extends ConsumerStatefulWidget {
  const AppBootstrap({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppBootstrap> createState() => _AppBootstrapState();
}

class _AppBootstrapState extends ConsumerState<AppBootstrap> {
  bool _bridgeActive = false;
  bool _disposed = false;
  String? _lastUserId;
  ValueNotifier<Session?>? _sessions;
  OnlineSubscription? _onlineSubscription;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    _disposed = true;
    _onlineSubscription?.dispose();
    _onlineSubscription = null;
    _sessions?.removeListener(_onSessionChanged);
    super.dispose();
  }

  Future<void> _start() async {
    try {
      // Warm the install service so `beforeinstallprompt` is captured during
      // startup, before the account screen is ever opened.
      ref.read(installServiceProvider);
      ref.read(appUpdateServiceProvider);
      _onlineSubscription = watchOnline(_onOnline);

      // Restore the saved theme preference and install-banner dismissal state
      // (local `meta` survives sign-out).
      await ref.read(themeModeProvider.notifier).loadFromDb();
      await ref.read(installBannerDismissedProvider.notifier).loadFromDb();

      final sessions = ref.read(sessionNotifierProvider);
      _sessions = sessions;
      _lastUserId = sessions.value?.user.id;
      sessions.addListener(_onSessionChanged);

      if (_lastUserId != null) {
        await _runSeedAndCatalogSync();
      }
    } catch (error) {
      debugPrint('Kaloriku bootstrap: startup failed: $error');
    }

    if (_disposed || !mounted) return;
    // Activate the session bridge only after the initial seed + catalog sync
    // have finished so the initial user sync runs last.
    setState(() => _bridgeActive = true);
  }

  void _onOnline() {
    if (_disposed || _sessions?.value == null) return;
    unawaited(_syncOnReconnect());
  }

  /// Best-effort catch-up after the browser regains connectivity: push the
  /// user's queued outbox rows, then refresh the food catalog.
  Future<void> _syncOnReconnect() async {
    try {
      final controller = ref.read(syncControllerProvider.notifier);
      await controller.refreshPendingCount();
      await controller.syncNow();
    } catch (error) {
      debugPrint('Kaloriku bootstrap: online sync failed: $error');
    }

    if (_disposed || _sessions?.value == null) return;

    try {
      final result = await ref.read(catalogSyncProvider).sync();
      if (!result.isSuccess) {
        debugPrint('Kaloriku bootstrap: online catalog sync incomplete: $result');
      }
    } catch (error) {
      debugPrint('Kaloriku bootstrap: online catalog sync threw: $error');
    }
  }

  void _onSessionChanged() {
    if (_disposed) return;
    final nextUserId = _sessions?.value?.user.id;
    if (nextUserId == _lastUserId) return;
    _lastUserId = nextUserId;
    if (nextUserId != null) {
      unawaited(_runSeedAndCatalogSync());
    }
  }

  /// Seed first (idempotent, best effort), then catalog sync when a session is
  /// available. Never throws.
  Future<void> _runSeedAndCatalogSync() async {
    try {
      final result = await ref.read(catalogSeederProvider).seedIfNeeded();
      if (!result.isSuccess) {
        debugPrint('Kaloriku bootstrap: catalog seed failed: $result');
      }
    } catch (error) {
      debugPrint('Kaloriku bootstrap: catalog seed threw: $error');
    }

    if (_disposed || _sessions?.value == null) return;

    try {
      final result = await ref.read(catalogSyncProvider).sync();
      if (!result.isSuccess) {
        debugPrint('Kaloriku bootstrap: catalog sync incomplete: $result');
      }
    } catch (error) {
      debugPrint('Kaloriku bootstrap: catalog sync threw: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_bridgeActive) {
      // Watched once for the app lifetime: clears local user data on sign-out
      // and triggers a sync when a user signs in.
      ref.watch(syncSessionBridgeProvider);
    }
    return widget.child;
  }
}
