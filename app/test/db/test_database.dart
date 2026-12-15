import 'package:drift/native.dart';
import 'package:kalori/core/db/app_database.dart';

/// Opens an in-memory database for DAO tests.
///
/// Each call gets its own empty schema; callers must `close()` it.
AppDatabase openTestDatabase() {
  return AppDatabase.forTesting(NativeDatabase.memory());
}

/// Reads the SQL column names of [table] as SQLite reports them.
Future<List<String>> columnNames(AppDatabase db, String table) async {
  final rows = await db.customSelect('pragma table_info($table)').get();
  return rows.map((row) => row.read<String>('name')).toList();
}
