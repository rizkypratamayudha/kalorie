import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/sync/local_data_reset.dart';
import 'package:kalori/features/water/water_providers.dart';
import 'package:kalori/features/weight/weight_providers.dart';
import 'package:material_ui/material_ui.dart';

import '../diary/diary_test_support.dart';

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('id_ID');
  });

  testWidgets('WaterTrackerCard logs glasses, updates target, and marks goal met', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('diary-water-card')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('water-intake-value'))).data,
      '0 ml',
    );
    expect(find.byKey(const Key('water-goal-met')), findsNothing);

    await tester.tap(find.byKey(const Key('water-add-250')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('water-intake-value'))).data,
      '250 ml',
    );

    await tester.tap(find.byKey(const Key('water-add-500')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('water-intake-value'))).data,
      '750 ml',
    );

    await tester.tap(find.byKey(const Key('water-minus-250')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('water-intake-value'))).data,
      '500 ml',
    );

    // Interactive glass icons: tap glass 4 -> 1.000 ml; tap glass 4 again -> 750 ml.
    expect(find.byKey(const Key('water-glasses-row')), findsOneWidget);
    await tester.tap(find.byKey(const Key('water-glass-4')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('water-intake-value'))).data,
      '1.000 ml',
    );
    await tester.tap(find.byKey(const Key('water-glass-4')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('water-intake-value'))).data,
      '750 ml',
    );

    // Lower daily target to 500 ml and confirm goal-met badge appears.
    await tester.tap(find.byKey(const Key('water-target-edit')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('water-target-input')), '500');
    await tester.tap(find.byKey(const Key('water-target-save')));
    await tester.pumpAndSettle();

    expect(find.text('Target 500 ml'), findsOneWidget);
    expect(find.byKey(const Key('water-goal-met')), findsOneWidget);
  });

  test('clearLocalUserData wipes user meta keys but keeps catalog_version', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);

    await db.syncDao.setMeta('catalog_version', '3');
    await db.syncDao.setMeta(waterIntakeMetaKey('u1', '2026-12-16'), '750');
    await db.syncDao.setMeta(waterTargetMetaKey('u1'), '2500');
    await db.syncDao.setMeta(weightGoalMetaKey('u1'), '62.5');

    await clearLocalUserData(db);

    expect(await db.syncDao.getMeta('catalog_version'), '3');
    expect(await db.syncDao.getMeta(waterIntakeMetaKey('u1', '2026-12-16')), isNull);
    expect(await db.syncDao.getMeta(waterTargetMetaKey('u1')), isNull);
    expect(await db.syncDao.getMeta(weightGoalMetaKey('u1')), isNull);
  });
}
