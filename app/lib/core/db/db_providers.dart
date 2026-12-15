import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_database.dart';

/// The single local Drift database of the app.
///
/// The provider is lazy: nothing is opened until a feature reads it, so widget
/// tests that never touch the database do not create a `kalori.sqlite` file.
/// The database connection is closed when the `ProviderScope` is disposed.
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});
