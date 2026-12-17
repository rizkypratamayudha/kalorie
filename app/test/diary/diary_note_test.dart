import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/db/db_dates.dart';
import 'package:kalori/core/sync/local_data_reset.dart';
import 'package:kalori/features/diary/diary_notes_providers.dart';
import 'package:material_ui/material_ui.dart';

import 'diary_test_support.dart';

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('id_ID');
  });

  testWidgets('HomePage saves, displays, and clears daily diary notes', (
    tester,
  ) async {
    useTallSurface(tester, height: 2200);
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('diary-note-card')), findsOneWidget);

    await tester.tap(find.byKey(const Key('diary-note-edit')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('diary-note-input')),
      'Lari pagi 5 km, tidur cukup',
    );
    await tester.tap(find.byKey(const Key('diary-note-save')));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(const Key('diary-note-text'))).data,
      'Lari pagi 5 km, tidur cukup',
    );

    // Clear removes the note and restores the placeholder copy.
    await tester.tap(find.byKey(const Key('diary-note-edit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('diary-note-clear')));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(const Key('diary-note-text'))).data,
      contains('Tulis catatan singkat'),
    );

    // Re-save and verify sign-out reset wipes the note.
    final todayKey = dayKey(DateTime.now());
    await harness.db.syncDao.setMeta(
      diaryNoteMetaKey(testUserId, todayKey),
      'Catatan sementara',
    );
    await clearLocalUserData(harness.db);
    expect(
      await harness.db.syncDao.getMeta(diaryNoteMetaKey(testUserId, todayKey)),
      isNull,
    );
  });
}
