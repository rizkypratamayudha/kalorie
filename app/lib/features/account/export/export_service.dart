import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/db_providers.dart';
import 'export_data.dart';
import 'export_file.dart';
import 'export_sink.dart';

/// Sends one generated [ExportFile] to the user (browser download, etc.).
/// Returns `true` when the file was handed off successfully.
typedef ExportFileSink = Future<bool> Function(ExportFile file);

/// Result of an export attempt, shown by the account screen.
class ExportResult {
  const ExportResult.success(this.fileNames)
    : ok = true,
      message = null;

  const ExportResult.failure(this.message)
    : ok = false,
      fileNames = const <String>[];

  final bool ok;

  /// Names of the files that were produced (empty on failure).
  final List<String> fileNames;

  /// User-facing failure message (`null` on success).
  final String? message;
}

/// Exports the local data of one user. Overridable in widget tests so the
/// account screen can be tested without touching the database or the browser.
abstract interface class DataExporter {
  Future<ExportResult> export({
    required String userId,
    required ExportFormat format,
  });
}

/// Default [DataExporter]: reads the local Drift database and hands every
/// generated file to [ExportFileSink]. Never throws: database or platform
/// failures come back as an [ExportResult.failure] with an Indonesian message.
class LocalDataExporter implements DataExporter {
  LocalDataExporter({
    required this.db,
    required this.sink,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  /// Shown when the platform sink cannot download files (non-web builds).
  static const String unsupportedMessage =
      'Ekspor file belum didukung di perangkat ini. '
      'Buka lewat browser untuk mengunduh.';

  /// Shown when reading or writing the export fails unexpectedly.
  static const String failureMessage = 'Gagal mengekspor data. Coba lagi.';

  final AppDatabase db;
  final ExportFileSink sink;
  final DateTime Function() _now;

  /// Reads the live (not soft deleted) profile, entries, weight logs and
  /// custom foods of [userId] from the local database, ordered deterministically.
  Future<ExportSnapshot> loadSnapshot(String userId) async {
    final profile = await db.profileDao.getProfile(userId);
    final entries = await (db.select(db.entries)
          ..where((row) => row.userId.equals(userId) & row.deletedAt.isNull())
          ..orderBy([
            (row) => OrderingTerm.asc(row.loggedDate),
            (row) => OrderingTerm.asc(row.createdAt),
            (row) => OrderingTerm.asc(row.id),
          ]))
        .get();
    final weightLogs = await (db.select(db.weightLogs)
          ..where((row) => row.userId.equals(userId) & row.deletedAt.isNull())
          ..orderBy([(row) => OrderingTerm.asc(row.loggedDate)]))
        .get();
    final foodsUser = await (db.select(db.foodsUser)
          ..where((row) => row.userId.equals(userId) & row.deletedAt.isNull())
          ..orderBy([
            (row) => OrderingTerm.asc(row.name.lower()),
            (row) => OrderingTerm.asc(row.id),
          ]))
        .get();
    final activities = await (db.select(db.activities)
          ..where((row) => row.userId.equals(userId) & row.deletedAt.isNull())
          ..orderBy([
            (row) => OrderingTerm.asc(row.loggedDate),
            (row) => OrderingTerm.asc(row.createdAt),
            (row) => OrderingTerm.asc(row.id),
          ]))
        .get();

    return ExportSnapshot(
      userId: userId,
      exportedAt: _now().toUtc(),
      profile: profile,
      entries: entries,
      weightLogs: weightLogs,
      foodsUser: foodsUser,
      activities: activities,
    );
  }

  @override
  Future<ExportResult> export({
    required String userId,
    required ExportFormat format,
  }) async {
    try {
      final snapshot = await loadSnapshot(userId);
      final files = buildExportFiles(snapshot, format);
      for (final file in files) {
        final handedOff = await sink(file);
        if (!handedOff) {
          return const ExportResult.failure(unsupportedMessage);
        }
      }
      return ExportResult.success(<String>[
        for (final file in files) file.name,
      ]);
    } catch (error, stackTrace) {
      debugPrint('Export: failed: $error\n$stackTrace');
      return const ExportResult.failure(failureMessage);
    }
  }
}

/// Sink used by [LocalDataExporter]: the web Blob download in production, a
/// graceful `false` on non-web platforms. Overridable in tests.
final exportFileSinkProvider = Provider<ExportFileSink>(
  (ref) => downloadExportFile,
);

/// Clock used for `exported_at` and file-name dates. Overridable in tests.
final exportClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// Exporter bound to the local database and the platform sink. Override in
/// widget tests so no browser APIs are touched.
final dataExporterProvider = Provider<DataExporter>((ref) {
  return LocalDataExporter(
    db: ref.watch(appDatabaseProvider),
    sink: ref.watch(exportFileSinkProvider),
    now: ref.watch(exportClockProvider),
  );
});
