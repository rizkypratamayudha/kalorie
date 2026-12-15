import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/features/ai_photo/ai_photo_models.dart';
import 'package:material_ui/material_ui.dart';

import 'ai_photo_test_support.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets(
    'only estimated candidates expose the Edit gizi action; matched and unmatched do not',
    (tester) async {
      useTallSurface(tester);
      final service = FakeVisionService(
        result: VisionEstimateSuccess(
          candidates: [
            riceCandidate(),
            estimatedCandidate(),
            unmatchedCandidate(),
          ],
          quota: const AiQuota(limit: 5, used: 1, remaining: 4),
        ),
      );
      final harness = AiPhotoHarness(service: service);
      addTearDown(harness.dispose);
      await openPhoto(tester, harness);
      await pickPhotoAndAnalyze(tester);

      expect(find.byKey(const Key('ai-edit-estimate-0')), findsNothing);
      expect(find.byKey(const Key('ai-edit-estimate-1')), findsOneWidget);
      expect(find.byKey(const Key('ai-edit-estimate-2')), findsNothing);
      expect(find.text('Edit gizi'), findsOneWidget);
    },
  );

  testWidgets(
    'edit sheet validates kcal > 0 and macros >= 0; cancel leaves preview unchanged',
    (tester) async {
      useTallSurface(tester);
      final service = FakeVisionService(
        result: VisionEstimateSuccess(
          candidates: [estimatedCandidate()],
          quota: const AiQuota(limit: 5, used: 2, remaining: 3),
        ),
      );
      final harness = AiPhotoHarness(service: service);
      addTearDown(harness.dispose);
      await openPhoto(tester, harness);
      await pickPhotoAndAnalyze(tester);

      await tapAndSettle(tester, find.byKey(const Key('ai-edit-estimate-0')));
      expect(find.byKey(const Key('ai-estimate-sheet')), findsOneWidget);
      expect(find.text('Edit estimasi gizi'), findsOneWidget);
      expect(find.text('sambal tempe'), findsWidgets);

      String fieldText(String key) =>
          tester.widget<TextField>(find.byKey(Key(key))).controller!.text;
      expect(fieldText('ai-estimate-kcal'), '250');
      expect(fieldText('ai-estimate-protein'), '12');
      expect(fieldText('ai-estimate-carb'), '20');
      expect(fieldText('ai-estimate-fat'), '14');

      // Empty kcal.
      await tester.enterText(find.byKey(const Key('ai-estimate-kcal')), '');
      await tapAndSettle(tester, find.byKey(const Key('ai-estimate-save')));
      expect(find.text('Kalori wajib diisi.'), findsOneWidget);
      expect(find.byKey(const Key('ai-estimate-sheet')), findsOneWidget);

      // Zero and invalid kcal.
      await tester.enterText(find.byKey(const Key('ai-estimate-kcal')), '0');
      await tapAndSettle(tester, find.byKey(const Key('ai-estimate-save')));
      expect(find.text('Kalori harus lebih dari 0.'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('ai-estimate-kcal')), 'abc');
      await tapAndSettle(tester, find.byKey(const Key('ai-estimate-save')));
      expect(find.text('Kalori harus berupa angka.'), findsOneWidget);

      // Valid kcal, then check macro validation one field at a time.
      await tester.enterText(find.byKey(const Key('ai-estimate-kcal')), '300');
      await tester.enterText(
        find.byKey(const Key('ai-estimate-protein')),
        '-5',
      );
      await tapAndSettle(tester, find.byKey(const Key('ai-estimate-save')));
      expect(
        find.text('Protein harus berupa angka 0 atau lebih.'),
        findsOneWidget,
      );

      await tester.enterText(find.byKey(const Key('ai-estimate-protein')), '');
      await tapAndSettle(tester, find.byKey(const Key('ai-estimate-save')));
      expect(find.text('Protein wajib diisi.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('ai-estimate-protein')),
        '12',
      );
      await tester.enterText(
        find.byKey(const Key('ai-estimate-carb')),
        'not-a-number',
      );
      await tapAndSettle(tester, find.byKey(const Key('ai-estimate-save')));
      expect(
        find.text('Karbo harus berupa angka 0 atau lebih.'),
        findsOneWidget,
      );

      await tester.enterText(find.byKey(const Key('ai-estimate-carb')), '20');
      await tester.enterText(find.byKey(const Key('ai-estimate-fat')), '-1');
      await tapAndSettle(tester, find.byKey(const Key('ai-estimate-save')));
      expect(
        find.text('Lemak harus berupa angka 0 atau lebih.'),
        findsOneWidget,
      );

      // Cancel/dismiss leaves the candidate preview and edited badge untouched.
      await tapAndSettle(tester, find.byKey(const Key('ai-estimate-cancel')));
      expect(find.byKey(const Key('ai-estimate-sheet')), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(const Key('ai-kcal-0'))).data,
        '100 kkal',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('ai-macros-0'))).data,
        'P 4,8 g · K 8 g · L 5,6 g',
      );
      expect(find.byKey(const Key('ai-estimate-edited-0')), findsNothing);
      expect(await harness.db.select(harness.db.entries).get(), isEmpty);
      expect(harness.syncTriggers, 0);
    },
  );

  testWidgets(
    'saving edited macros recalculates the preview and the saved AI snapshot',
    (tester) async {
      useTallSurface(tester);
      final service = FakeVisionService(
        result: VisionEstimateSuccess(
          candidates: [estimatedCandidate()],
          quota: const AiQuota(limit: 5, used: 2, remaining: 3),
        ),
      );
      final harness = AiPhotoHarness(service: service);
      addTearDown(harness.dispose);
      await openPhoto(tester, harness, query: '?meal=lunch&date=2026-12-10');
      await pickPhotoAndAnalyze(tester);

      expect(find.byKey(const Key('ai-estimate-edited-0')), findsNothing);
      await tapAndSettle(tester, find.byKey(const Key('ai-edit-estimate-0')));
      await tester.enterText(find.byKey(const Key('ai-estimate-kcal')), '300');
      await tester.enterText(
        find.byKey(const Key('ai-estimate-protein')),
        '10,5',
      );
      await tester.enterText(find.byKey(const Key('ai-estimate-carb')), '0');
      await tester.enterText(find.byKey(const Key('ai-estimate-fat')), '12.5');
      await tapAndSettle(tester, find.byKey(const Key('ai-estimate-save')));

      expect(find.byKey(const Key('ai-estimate-sheet')), findsNothing);
      expect(find.byKey(const Key('ai-estimate-edited-0')), findsOneWidget);
      expect(find.text('diedit'), findsOneWidget);

      // 40 g portion with edited per-100 g values: 300/10.5/0/12.5.
      expect(
        tester.widget<Text>(find.byKey(const Key('ai-kcal-0'))).data,
        '120 kkal',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('ai-macros-0'))).data,
        'P 4,2 g · K 0 g · L 5 g',
      );

      // Stepper keeps recalculating from the edited values: 50 g.
      await tapAndSettle(tester, find.byKey(const Key('ai-portion-plus-0')));
      expect(
        tester.widget<Text>(find.byKey(const Key('ai-kcal-0'))).data,
        '150 kkal',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('ai-macros-0'))).data,
        'P 5,25 g · K 0 g · L 6,25 g',
      );

      await tapAndSettle(tester, find.byKey(const Key('ai-photo-add')));
      expect(find.text('1 item ditambahkan'), findsOneWidget);
      expect(harness.syncTriggers, 1);

      final entries = await harness.db.select(harness.db.entries).get();
      expect(entries, hasLength(1));
      final entry = entries.single;
      expect(entry.nameSnapshot, 'sambal tempe');
      expect(entry.foodId, isNull);
      expect(entry.foodType, FoodType.global);
      expect(entry.source, EntrySource.ai);
      expect(entry.aiConfidence, closeTo(0.55, 0.0001));
      expect(entry.qtyG, 50);
      expect(entry.kcal, closeTo(150, 0.0001));
      expect(entry.protein, closeTo(5.25, 0.0001));
      expect(entry.carb, closeTo(0, 0.0001));
      expect(entry.fat, closeTo(6.25, 0.0001));
      expect(entry.meal, Meal.lunch);
      expect(entry.loggedDate, '2026-12-10');
      expect(entry.portionLabel, '50 g');

      // Edited estimates stay snapshots only; no global foods are cached.
      expect(await harness.db.select(harness.db.foodsGlobal).get(), isEmpty);
      final outbox = await harness.db.select(harness.db.outbox).get();
      expect(outbox, hasLength(1));
    },
  );
}
