import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/features/account/export/export_data.dart';
import 'package:kalori/features/account/export/export_service.dart';
import 'package:material_ui/material_ui.dart';

import 'account_test_support.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('shows session card, Data & privasi actions and sign-out', (
    tester,
  ) async {
    final harness = AccountHarness(exporter: FakeDataExporter());
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('account-page')), findsOneWidget);
    expect(find.text('Akun'), findsOneWidget);
    expect(find.text('Masuk sebagai'), findsOneWidget);
    expect(find.text('rina@example.com'), findsOneWidget);
    expect(find.textContaining('Supabase'), findsNothing);
    expect(find.text('Data & privasi'), findsOneWidget);
    expect(find.byKey(const Key('account-data-section')), findsOneWidget);
    expect(find.text('Ekspor data'), findsOneWidget);
    expect(find.byKey(const Key('export-json-button')), findsOneWidget);
    expect(find.byKey(const Key('export-csv-button')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('export-json-button')),
        matching: find.text('Ekspor JSON'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('export-csv-button')),
        matching: find.text('Ekspor CSV'),
      ),
      findsOneWidget,
    );
    expect(find.widgetWithText(FilledButton, 'Keluar'), findsOneWidget);
  });

  testWidgets('signed-out state shows Belum masuk and no export actions', (
    tester,
  ) async {
    final harness = AccountHarness(signedOut: true);
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    expect(find.text('Belum masuk.'), findsOneWidget);
    expect(find.text('Data & privasi'), findsNothing);
    expect(find.byKey(const Key('export-json-button')), findsNothing);
    expect(find.byKey(const Key('export-csv-button')), findsNothing);
  });

  testWidgets('Ekspor JSON invokes the exporter and shows the file name', (
    tester,
  ) async {
    final exporter = FakeDataExporter()
      ..result = const ExportResult.success([
        'kaloriku-export-2026-12-15.json',
      ]);
    final harness = AccountHarness(exporter: exporter);
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('export-json-button')));
    await tester.pumpAndSettle();

    expect(exporter.calls, hasLength(1));
    expect(exporter.calls.single.userId, accountTestUserId);
    expect(exporter.calls.single.format, ExportFormat.json);
    expect(
      find.text('Data diekspor: kaloriku-export-2026-12-15.json'),
      findsOneWidget,
    );
  });

  testWidgets('Ekspor CSV invokes the exporter with csv and lists the files', (
    tester,
  ) async {
    final exporter = FakeDataExporter()
      ..result = const ExportResult.success([
        'kaloriku-entries-2026-12-15.csv',
        'kaloriku-weights-2026-12-15.csv',
        'kaloriku-profile-2026-12-15.json',
      ]);
    final harness = AccountHarness(exporter: exporter);
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('export-csv-button')));
    await tester.pumpAndSettle();

    expect(exporter.calls, hasLength(1));
    expect(exporter.calls.single.userId, accountTestUserId);
    expect(exporter.calls.single.format, ExportFormat.csv);
    expect(
      find.text(
        'Data diekspor: kaloriku-entries-2026-12-15.csv, '
        'kaloriku-weights-2026-12-15.csv, '
        'kaloriku-profile-2026-12-15.json',
      ),
      findsOneWidget,
    );
  });

  testWidgets('shows a loading state and disables both buttons while exporting', (
    tester,
  ) async {
    final pending = Completer<ExportResult>();
    final exporter = FakeDataExporter()..pending = pending;
    final harness = AccountHarness(exporter: exporter);
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('export-json-button')));
    await tester.pump();

    expect(find.text('Menyiapkan…'), findsOneWidget);
    expect(find.text('Ekspor JSON'), findsNothing);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('export-json-button')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('export-csv-button')))
          .onPressed,
      isNull,
    );

    pending.complete(
      const ExportResult.success(['kaloriku-export-2026-12-15.json']),
    );
    await tester.pumpAndSettle();

    expect(find.text('Menyiapkan…'), findsNothing);
    expect(find.text('Ekspor JSON'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('export-json-button')))
          .onPressed,
      isNotNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('export-csv-button')))
          .onPressed,
      isNotNull,
    );
    expect(
      find.text('Data diekspor: kaloriku-export-2026-12-15.json'),
      findsOneWidget,
    );
  });

  testWidgets('a failure result shows its message and re-enables the buttons', (
    tester,
  ) async {
    final exporter = FakeDataExporter()
      ..result = const ExportResult.failure(
        LocalDataExporter.unsupportedMessage,
      );
    final harness = AccountHarness(exporter: exporter);
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('export-json-button')));
    await tester.pumpAndSettle();

    expect(find.text(LocalDataExporter.unsupportedMessage), findsOneWidget);
    expect(find.byKey(const Key('account-page')), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('export-json-button')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('an unexpected exporter exception is caught and reported', (
    tester,
  ) async {
    final exporter = FakeDataExporter()..error = StateError('boom');
    final harness = AccountHarness(exporter: exporter);
    addTearDown(harness.dispose);

    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('export-csv-button')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text(LocalDataExporter.failureMessage), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const Key('export-csv-button')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets(
    'real exporter on non-web falls back gracefully with a message',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final harness = AccountHarness(db: db);
      addTearDown(harness.dispose);
      await db.profileDao.upsertProfile(
        ProfilesCompanion.insert(
          id: accountTestUserId,
          sex: Sex.female,
          birthDate: '1998-01-01',
          heightCm: 160,
          activityLevel: ActivityLevel.light,
          goalType: GoalType.maintain,
          targetKcal: 2000,
          proteinG: 100,
          carbG: 250,
          fatG: 60,
        ),
      );

      await tester.pumpWidget(harness.build());
      await tester.pumpAndSettle();

      // Target summary card is shown when a local profile exists.
      expect(find.byKey(const Key('account-target-summary')), findsOneWidget);
      expect(find.text('2.000 kkal / hari'), findsOneWidget);
      expect(find.text('Jaga berat'), findsOneWidget);
      expect(find.text('100 g'), findsOneWidget);
      expect(find.text('250 g'), findsOneWidget);
      expect(find.text('60 g'), findsOneWidget);

      final exportJson = find.byKey(const Key('export-json-button'));
      await tester.ensureVisible(exportJson);
      await tester.pumpAndSettle();
      await tester.tap(exportJson);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text(LocalDataExporter.unsupportedMessage), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('export-json-button')))
            .onPressed,
        isNotNull,
      );
    },
  );
}
