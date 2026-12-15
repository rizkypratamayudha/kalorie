import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'dao/activity_dao.dart';
import 'dao/entry_dao.dart';
import 'dao/favorite_dao.dart';
import 'dao/food_dao.dart';
import 'dao/profile_dao.dart';
import 'dao/sync_dao.dart';
import 'dao/weight_dao.dart';
import 'db_dates.dart';
import 'enums.dart';
import 'tables.dart';

part 'app_database.g.dart';

/// Local-first mirror of the Supabase schema (`tech-stack.md` §6) plus the
/// sync bookkeeping tables from §7.1.
///
/// The UI only ever reads from this database; the network is never on the
/// critical path of an interaction (see §2 of the tech stack).
///
/// Use [AppDatabase] in the app: it opens `kalori.sqlite` natively and a
/// `sqlite3.wasm` + IndexedDB database on the web. Tests use
/// [AppDatabase.forTesting] with an in-memory executor.
@DriftDatabase(
  tables: [
    Profiles,
    FoodsGlobal,
    FoodsUser,
    Entries,
    WeightLogs,
    Activities,
    Favorites,
    UsageDaily,
    Entitlements,
    CatalogState,
    Outbox,
    SyncCursors,
    Meta,
  ],
  daos: [
    ProfileDao,
    FoodDao,
    EntryDao,
    WeightDao,
    ActivityDao,
    FavoriteDao,
    SyncDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Opens the app database. The connection is lazy: nothing is read from disk
  /// until the first query.
  AppDatabase() : super(_openConnection());

  /// Creates a database on top of any [QueryExecutor], typically
  /// `NativeDatabase.memory()` in tests.
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) async {
      await migrator.createAll();
    },
    onUpgrade: (migrator, from, to) async {
      if (from < 2) {
        await migrator.addColumn(foodsGlobal, foodsGlobal.imageUrl);
      }
      if (from < 3) {
        await migrator.createTable(activities);
      }
    },
  );

  static QueryExecutor _openConnection() {
    return driftDatabase(
      name: 'kalori',
      web: DriftWebOptions(
        // Both files live in `app/web/` and are served from the app root. They
        // are the ones shipped with drift 2.36.0; upgrade them together with
        // the `drift` dependency (see drift's web docs).
        //
        // The worker hosts sqlite3 in a background thread, so the UI isolate
        // never blocks on a query. Without COOP/COEP headers on the host, drift
        // falls back from OPFS to IndexedDB automatically.
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.js'),
      ),
    );
  }
}
