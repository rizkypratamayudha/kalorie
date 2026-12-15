import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/catalog_sync.dart';
import '../db/db_providers.dart';
import '../supabase/supabase_providers.dart';
import 'catalog_remote.dart';

/// Remote used by [CatalogSync]. Override in tests with a fake.
final catalogRemoteProvider = Provider<CatalogRemote>((ref) {
  return SupabaseCatalogRemote(ref.watch(supabaseClientProvider));
});

/// Versioned catalog sync bound to the local database and the signed-in
/// Supabase client.
///
/// Lazy and test-overridable, mirroring [syncEngineProvider]. Nothing here
/// touches `Supabase.instance` until a feature reads the provider; T2/T4 wires
/// it into the app shell (see `syncSessionBridgeProvider` for the pattern).
final catalogSyncProvider = Provider<CatalogSync>((ref) {
  return CatalogSync(
    db: ref.watch(appDatabaseProvider),
    remote: ref.watch(catalogRemoteProvider),
  );
});
