import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kalori/core/auth/auth_providers.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/pwa/install_service.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:kalori/features/account/export/export_data.dart';
import 'package:kalori/features/account/export/export_service.dart';
import 'package:kalori/features/account/presentation/account_page.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String accountTestUserId = '00000000-0000-4000-8000-0000000000cc';

Session fakeAccountSession({
  String userId = accountTestUserId,
  String? email = 'rina@example.com',
}) {
  return Session(
    accessToken: 'token-$userId',
    tokenType: 'bearer',
    user: User(
      id: userId,
      email: email,
      appMetadata: const <String, dynamic>{},
      userMetadata: const <String, dynamic>{},
      aud: 'authenticated',
      createdAt: '2026-01-01T00:00:00Z',
    ),
  );
}

/// Records calls and returns canned results. Set [pending] to hold the future,
/// [error] to throw, or [result] to answer.
class FakeDataExporter implements DataExporter {
  final List<({String userId, ExportFormat format})> calls =
      <({String userId, ExportFormat format})>[];
  ExportResult? result;
  Object? error;
  Completer<ExportResult>? pending;

  @override
  Future<ExportResult> export({
    required String userId,
    required ExportFormat format,
  }) async {
    calls.add((userId: userId, format: format));
    final held = pending;
    if (held != null) return held.future;
    final failure = error;
    if (failure != null) throw failure;
    return result ??
        const ExportResult.success(<String>['kaloriku-export-2026-12-15.json']);
  }
}

class _NullProfileController extends ProfileController {
  @override
  Future<Profile?> build() async => null;
}

class AccountHarness {
  AccountHarness({
    Session? session,
    this.db,
    this.exporter,
    this.installService,
    bool signedOut = false,
  }) : sessions = ValueNotifier<Session?>(
         signedOut ? null : (session ?? fakeAccountSession()),
       );

  final AppDatabase? db;
  final DataExporter? exporter;
  final InstallService? installService;
  final ValueNotifier<Session?> sessions;

  Widget build() {
    return ProviderScope(
      overrides: [
        sessionNotifierProvider.overrideWithValue(sessions),
        if (db != null)
          appDatabaseProvider.overrideWithValue(db!)
        else
          profileProvider.overrideWith(_NullProfileController.new),
        if (exporter != null) dataExporterProvider.overrideWithValue(exporter!),
        if (installService != null)
          installServiceProvider.overrideWithValue(installService!),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('id', 'ID'),
        supportedLocales: const [Locale('id', 'ID')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const AccountPage(),
      ),
    );
  }

  Future<void> dispose() async {
    sessions.dispose();
    await db?.close();
  }
}

/// Minimal RFC 4180 parser used to verify the CSV output round-trips.
List<List<String>> parseCsv(String input) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var inQuotes = false;
  var index = 0;

  while (index < input.length) {
    final char = input[index];
    if (inQuotes) {
      if (char == '"') {
        if (index + 1 < input.length && input[index + 1] == '"') {
          field.write('"');
          index += 2;
          continue;
        }
        inQuotes = false;
        index++;
        continue;
      }
      field.write(char);
      index++;
      continue;
    }
    if (char == '"') {
      inQuotes = true;
      index++;
      continue;
    }
    if (char == ',') {
      row.add(field.toString());
      field.clear();
      index++;
      continue;
    }
    if (char == '\r' && index + 1 < input.length && input[index + 1] == '\n') {
      row.add(field.toString());
      field.clear();
      rows.add(row);
      row = <String>[];
      index += 2;
      continue;
    }
    field.write(char);
    index++;
  }

  if (field.isNotEmpty || row.isNotEmpty) {
    row.add(field.toString());
    rows.add(row);
  }
  return rows;
}
