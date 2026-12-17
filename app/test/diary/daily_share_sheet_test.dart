import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/features/diary/presentation/daily_share_sheet.dart';
import 'package:kalori/features/water/water_providers.dart';
import 'package:material_ui/material_ui.dart';

import 'diary_test_support.dart';

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('id_ID');
  });

  test('formatDailyShareText builds clean Indonesian recap text', () {
    final text = formatDailyShareText(
      dateLabel: 'Rabu, 16 Des 2026',
      consumedKcal: 1500,
      targetKcal: 2000,
      proteinG: 90,
      carbG: 170,
      fatG: 45,
      fiberG: 18,
      water: const WaterDayState(intakeMl: 1500, targetMl: 2000),
      activityKcal: 220,
      streak: 5,
    );

    expect(text, contains('Ringkasan Kaloriku — Rabu, 16 Des 2026'));
    expect(text, contains('Kalori: 1.500 / 2.000 kkal (75%)'));
    expect(text, contains('P 90 g · K 170 g · L 45 g'));
    expect(text, contains('Serat: 18 / 25 g'));
    expect(text, contains('Air minum: 1.500 ml / 2.000 ml'));
    expect(text, contains('Aktivitas: 220 kkal terbakar'));
    expect(text, contains('Streak: 5 hari beruntun'));
    expect(text, contains('kaloriku.my.id'));
  });

  testWidgets('HomePage share button opens poster sheet and copies summary', (
    tester,
  ) async {
    useTallSurface(tester);
    String? copiedText;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await seedProfile(harness.db);
    await harness.writer.addEntry(
      userId: testUserId,
      name: 'Nasi putih',
      kcal100g: 180,
      protein100g: 3,
      carb100g: 39.8,
      qtyG: 150,
      meal: Meal.lunch,
      loggedDate: DateTime.now(),
    );

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('diary-share-day')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('daily-share-sheet')), findsOneWidget);
    expect(find.byKey(const Key('daily-share-poster')), findsOneWidget);
    expect(find.text('KALORIKU'), findsOneWidget);

    final copyBtn = find.byKey(const Key('daily-share-copy'));
    await tester.ensureVisible(copyBtn);
    await tester.tap(copyBtn);
    await tester.pumpAndSettle();
    expect(find.text('Ringkasan disalin!'), findsOneWidget);
    expect(copiedText, contains('Ringkasan Kaloriku'));
    expect(copiedText, contains('270 / 2.000 kkal'));
  });
}
