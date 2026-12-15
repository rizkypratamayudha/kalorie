import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/theme/app_tokens.dart';
import 'package:kalori/core/ui/food_thumbnail.dart';
import 'package:kalori/features/ai_photo/ai_photo_models.dart';
import 'package:kalori/features/ai_photo/food_image_picker.dart';
import 'package:kalori/features/ai_photo/presentation/ai_photo_page.dart';
import 'package:material_ui/material_ui.dart';

import 'ai_photo_test_support.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets(
    'photo pick -> compression -> analysis renders candidates and saves AI entries',
    (tester) async {
      useTallSurface(tester);
      final picker = FakeFoodImagePicker(bytes: samplePhotoPng);
      final service = FakeVisionService(result: sampleVisionSuccess());
      final harness = AiPhotoHarness(service: service, picker: picker);
      addTearDown(harness.dispose);
      await openPhoto(tester, harness, query: '?meal=lunch&date=2026-12-10');

      expect(find.byKey(const Key('ai-photo-page')), findsOneWidget);
      expect(find.text('Foto makanan'), findsOneWidget);
      expect(
        find.text(
          'Foto piringmu, kami tebak makanannya. Porsi tetap bisa kamu '
          'koreksi.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('ai-photo-quota')), findsNothing);

      await tapAndSettle(tester, find.byKey(const Key('ai-photo-gallery')));
      expect(picker.calls, [FoodImageSource.gallery]);
      expect(find.byKey(const Key('ai-photo-preview')), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('ai-photo-preview-info')))
            .data,
        contains('1024 × 768 px'),
      );
      expect(service.requests, isEmpty);

      await tapAndSettle(tester, find.byKey(const Key('ai-photo-analyze')));
      expect(service.requests, hasLength(1));
      final sent = service.requests.single;
      expect(sent[0], 0xFF);
      expect(sent[1], 0xD8);
      expect(sent.length, lessThanOrEqualTo(2 * 1024 * 1024));
      final sentImage = img.decodeJpg(sent);
      expect(sentImage, isNotNull);
      expect(sentImage!.width, 1024);
      expect(sentImage.height, 768);

      expect(find.text('Sisa foto hari ini: 4 dari 5'), findsOneWidget);
      expect(find.byKey(const Key('ai-candidate-0')), findsOneWidget);
      expect(find.byKey(const Key('ai-candidate-1')), findsOneWidget);
      expect(find.byKey(const Key('ai-candidate-2')), findsOneWidget);
      expect(find.byType(FoodThumbnail), findsNWidgets(3));
      expect(find.text('nasi putih'), findsOneWidget);
      expect(find.text('ayam goreng'), findsOneWidget);
      expect(find.text('sambal tempe'), findsOneWidget);
      expect(find.text('92%'), findsOneWidget);
      expect(find.text('78%'), findsOneWidget);
      expect(find.text('55%'), findsOneWidget);

      final card0 = find.byKey(const Key('ai-candidate-0'));
      final card2 = find.byKey(const Key('ai-candidate-2'));
      expect(
        find.descendant(of: card0, matching: find.text('data TKPI')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card2, matching: find.text('estimasi AI')),
        findsOneWidget,
      );
      expect(
        find.text('Belum ada di database — tambah manual'),
        findsOneWidget,
      );

      final unmatchedCheck = tester.widget<Checkbox>(
        find.byKey(const Key('ai-candidate-check-2')),
      );
      expect(unmatchedCheck.value, isFalse);
      expect(unmatchedCheck.onChanged, isNull);
      expect(
        tester
            .widget<Checkbox>(find.byKey(const Key('ai-candidate-check-0')))
            .value,
        isTrue,
      );
      expect(
        tester
            .widget<Checkbox>(find.byKey(const Key('ai-candidate-check-1')))
            .value,
        isTrue,
      );

      expect(
        tester.widget<Text>(find.byKey(const Key('ai-portion-value-0'))).data,
        '150 g',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('ai-kcal-0'))).data,
        '195 kkal',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('ai-kcal-1'))).data,
        '270 kkal',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('ai-macros-0'))).data,
        'P 4,05 g · K 42,3 g · L 0,45 g',
      );

      // Editing the portion updates the kcal and macro previews.
      await tapAndSettle(tester, find.byKey(const Key('ai-portion-plus-0')));
      expect(
        tester.widget<Text>(find.byKey(const Key('ai-portion-value-0'))).data,
        '160 g',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('ai-kcal-0'))).data,
        '208 kkal',
      );
      await tapAndSettle(tester, find.byKey(const Key('ai-portion-minus-0')));
      await tapAndSettle(tester, find.byKey(const Key('ai-portion-minus-0')));
      expect(
        tester.widget<Text>(find.byKey(const Key('ai-portion-value-0'))).data,
        '140 g',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('ai-kcal-0'))).data,
        '182 kkal',
      );

      // Meal selector is prefilled from the query and can be changed.
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const Key('ai-meal-lunch')))
            .selected,
        isTrue,
      );
      await tapAndSettle(tester, find.byKey(const Key('ai-meal-dinner')));
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const Key('ai-meal-dinner')))
            .selected,
        isTrue,
      );

      expect(find.text('Tambah 2 item'), findsOneWidget);

      // Matched foods are cached locally.
      final cachedRice = await harness.db.foodDao.globalFoodById('food-rice');
      final cachedChicken = await harness.db.foodDao.globalFoodById(
        'food-chicken',
      );
      expect(cachedRice, isNotNull);
      expect(cachedRice!.name, 'Nasi putih');
      expect(cachedChicken, isNotNull);
      expect(cachedChicken!.name, 'Ayam goreng');

      await tapAndSettle(tester, find.byKey(const Key('ai-photo-add')));

      expect(find.byKey(const Key('ai-photo-page')), findsNothing);
      expect(find.byKey(const Key('ai-photo-host')), findsOneWidget);
      expect(find.text('2 item ditambahkan'), findsOneWidget);
      expect(harness.syncTriggers, 1);

      final entries = await harness.db.select(harness.db.entries).get();
      expect(entries, hasLength(2));
      final rice = entries.firstWhere((e) => e.foodId == 'food-rice');
      expect(rice.nameSnapshot, 'Nasi putih');
      expect(rice.userId, aiTestUserId);
      expect(rice.foodType, FoodType.global);
      expect(rice.source, EntrySource.ai);
      expect(rice.aiConfidence, closeTo(0.92, 0.0001));
      expect(rice.qtyG, 140);
      expect(rice.kcal, closeTo(182, 0.0001));
      expect(rice.protein, closeTo(2.7 * 1.4, 0.0001));
      expect(rice.carb, closeTo(28.2 * 1.4, 0.0001));
      expect(rice.fat, closeTo(0.3 * 1.4, 0.0001));
      expect(rice.meal, Meal.dinner);
      expect(rice.loggedDate, '2026-12-10');
      expect(rice.portionLabel, '140 g');

      final chicken = entries.firstWhere((e) => e.foodId == 'food-chicken');
      expect(chicken.nameSnapshot, 'Ayam goreng');
      expect(chicken.source, EntrySource.ai);
      expect(chicken.aiConfidence, closeTo(0.78, 0.0001));
      expect(chicken.qtyG, 90);
      expect(chicken.kcal, closeTo(270, 0.0001));
      expect(chicken.meal, Meal.dinner);
      expect(chicken.loggedDate, '2026-12-10');

      final outbox = await harness.db.select(harness.db.outbox).get();
      expect(outbox, hasLength(2));
      for (final row in outbox) {
        expect(row.table_name, 'entries');
        expect(row.op, OutboxOp.insert);
        final payload = jsonDecode(row.payload) as Map<String, dynamic>;
        expect(payload['source'], 'ai');
        expect(payload['ai_confidence'], isNotNull);
      }
    },
  );

  testWidgets(
    'unmatched candidates without estimate are disabled and cannot be saved',
    (tester) async {
      useTallSurface(tester);
      final service = FakeVisionService(
        result: VisionEstimateSuccess(
          candidates: [unmatchedCandidate()],
          quota: const AiQuota(limit: 5, used: 2, remaining: 3),
        ),
      );
      final harness = AiPhotoHarness(service: service);
      addTearDown(harness.dispose);
      await openPhoto(tester, harness);
      await pickPhotoAndAnalyze(tester);

      expect(find.text('Sisa foto hari ini: 3 dari 5'), findsOneWidget);
      expect(find.text('estimasi AI'), findsOneWidget);
      expect(
        find.text('Belum ada di database — tambah manual'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('ai-estimate-hint-0')), findsNothing);
      expect(find.byKey(const Key('ai-kcal-0')), findsNothing);
      final checkbox = tester.widget<Checkbox>(
        find.byKey(const Key('ai-candidate-check-0')),
      );
      expect(checkbox.onChanged, isNull);
      expect(checkbox.value, isFalse);

      final addButton = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const Key('ai-photo-add')),
          matching: find.byType(FilledButton),
        ),
      );
      expect(addButton.onPressed, isNull);
      expect(find.text('Tambah 0 item'), findsOneWidget);

      await tapAndSettle(tester, find.byKey(const Key('ai-photo-add')));
      final entries = await harness.db.select(harness.db.entries).get();
      expect(entries, isEmpty);
      expect(harness.syncTriggers, 0);

      await tapAndSettle(tester, find.byKey(const Key('ai-add-custom-0')));
      expect(find.byKey(const Key('custom-food-page')), findsOneWidget);
    },
  );

  testWidgets(
    'estimated AI candidate custom-food CTA prefills the estimate values',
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

      await tapAndSettle(tester, find.byKey(const Key('ai-add-custom-0')));
      expect(find.byKey(const Key('custom-food-page')), findsOneWidget);
      TextField field(String key) =>
          tester.widget<TextField>(find.byKey(Key(key)));
      expect(field('custom-food-name').controller!.text, 'sambal tempe');
      expect(field('custom-food-kcal').controller!.text, '250');
      expect(field('custom-food-protein').controller!.text, '12');
      expect(field('custom-food-carb').controller!.text, '20');
      expect(field('custom-food-fat').controller!.text, '14');
    },
  );

  testWidgets(
    'estimated AI candidate is selectable, recalculates and saves a snapshot without catalog id',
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

      expect(find.text('Sisa foto hari ini: 3 dari 5'), findsOneWidget);
      final badge = find.byKey(const Key('ai-candidate-badge-0'));
      expect(
        find.descendant(of: badge, matching: find.text('estimasi AI')),
        findsOneWidget,
      );
      final badgeDecoration =
          tester.widget<Container>(badge).decoration as BoxDecoration;
      expect(
        (badgeDecoration.border as Border).top.color,
        AppPalette.light.warning,
      );
      expect(
        find.text('Estimasi AI — koreksi porsinya bila perlu.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('ai-estimate-hint-0')), findsOneWidget);
      expect(find.byKey(const Key('ai-unmatched-hint-0')), findsNothing);
      expect(find.byKey(const Key('ai-add-custom-0')), findsOneWidget);

      final checkbox = tester.widget<Checkbox>(
        find.byKey(const Key('ai-candidate-check-0')),
      );
      expect(checkbox.onChanged, isNotNull);
      expect(checkbox.value, isTrue);
      expect(find.text('Tambah 1 item'), findsOneWidget);

      // Can be deselected and reselected like matched candidates.
      await tapAndSettle(tester, find.byKey(const Key('ai-candidate-check-0')));
      expect(
        tester
            .widget<Checkbox>(find.byKey(const Key('ai-candidate-check-0')))
            .value,
        isFalse,
      );
      expect(find.text('Tambah 0 item'), findsOneWidget);
      await tapAndSettle(tester, find.byKey(const Key('ai-candidate-check-0')));
      expect(find.text('Tambah 1 item'), findsOneWidget);

      expect(
        tester.widget<Text>(find.byKey(const Key('ai-portion-value-0'))).data,
        '40 g',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('ai-kcal-0'))).data,
        '100 kkal',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('ai-macros-0'))).data,
        'P 4,8 g · K 8 g · L 5,6 g',
      );

      // Changing the portion recalculates kcal/macros from the estimate.
      await tapAndSettle(tester, find.byKey(const Key('ai-portion-plus-0')));
      expect(
        tester.widget<Text>(find.byKey(const Key('ai-portion-value-0'))).data,
        '50 g',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('ai-kcal-0'))).data,
        '125 kkal',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('ai-macros-0'))).data,
        'P 6 g · K 10 g · L 7 g',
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
      expect(entry.kcal, closeTo(125, 0.0001));
      expect(entry.protein, closeTo(6, 0.0001));
      expect(entry.carb, closeTo(10, 0.0001));
      expect(entry.fat, closeTo(7, 0.0001));
      expect(entry.meal, Meal.lunch);
      expect(entry.loggedDate, '2026-12-10');
      expect(entry.portionLabel, '50 g');

      // Estimated entries are snapshots only; nothing is cached globally.
      final globalFoods = await harness.db.select(harness.db.foodsGlobal).get();
      expect(globalFoods, isEmpty);

      final outbox = await harness.db.select(harness.db.outbox).get();
      expect(outbox, hasLength(1));
      final payload = jsonDecode(outbox.single.payload) as Map<String, dynamic>;
      expect(payload['source'], 'ai');
      expect(payload['food_id'], isNull);
      expect(payload['ai_confidence'], closeTo(0.55, 0.0001));
    },
  );

  testWidgets('mixed matched and estimated selection saves both entries', (
    tester,
  ) async {
    useTallSurface(tester);
    final service = FakeVisionService(
      result: VisionEstimateSuccess(
        candidates: [riceCandidate(), estimatedCandidate()],
        quota: const AiQuota(limit: 5, used: 3, remaining: 2),
      ),
    );
    final harness = AiPhotoHarness(service: service);
    addTearDown(harness.dispose);
    await openPhoto(tester, harness, query: '?meal=dinner&date=2026-12-10');
    await pickPhotoAndAnalyze(tester);

    expect(find.text('Tambah 2 item'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('ai-photo-add')));

    final entries = await harness.db.select(harness.db.entries).get();
    expect(entries, hasLength(2));
    final matched = entries.firstWhere((e) => e.foodId == 'food-rice');
    expect(matched.nameSnapshot, 'Nasi putih');
    expect(matched.foodType, FoodType.global);
    expect(matched.source, EntrySource.ai);
    expect(matched.kcal, closeTo(195, 0.0001));

    final estimated = entries.firstWhere((e) => e.foodId == null);
    expect(estimated.nameSnapshot, 'sambal tempe');
    expect(estimated.foodType, FoodType.global);
    expect(estimated.source, EntrySource.ai);
    expect(estimated.aiConfidence, closeTo(0.55, 0.0001));
    expect(estimated.qtyG, 40);
    expect(estimated.kcal, closeTo(100, 0.0001));
    expect(estimated.protein, closeTo(4.8, 0.0001));
    expect(estimated.carb, closeTo(8, 0.0001));
    expect(estimated.fat, closeTo(5.6, 0.0001));
    expect(estimated.meal, Meal.dinner);
    expect(estimated.loggedDate, '2026-12-10');
    expect(estimated.portionLabel, '40 g');

    final globalFoods = await harness.db.select(harness.db.foodsGlobal).get();
    expect(globalFoods.map((food) => food.id), ['food-rice']);
    final outbox = await harness.db.select(harness.db.outbox).get();
    expect(outbox, hasLength(2));
  });

  testWidgets('matched candidate uses database nutrition over estimate', (
    tester,
  ) async {
    useTallSurface(tester);
    final service = FakeVisionService(
      result: VisionEstimateSuccess(
        candidates: [
          const AiCandidate(
            name: 'nasi putih',
            portionG: 150,
            confidence: 0.92,
            match: riceMatch,
            estimate: AiNutritionEstimate(
              kcal100g: 900,
              protein100g: 90,
              carb100g: 1,
              fat100g: 90,
            ),
          ),
        ],
        quota: const AiQuota(limit: 5, used: 1, remaining: 4),
      ),
    );
    final harness = AiPhotoHarness(service: service);
    addTearDown(harness.dispose);
    await openPhoto(tester, harness);
    await pickPhotoAndAnalyze(tester);

    final badge = find.byKey(const Key('ai-candidate-badge-0'));
    expect(
      find.descendant(of: badge, matching: find.text('data TKPI')),
      findsOneWidget,
    );
    expect(find.text('estimasi AI'), findsNothing);
    expect(find.byKey(const Key('ai-estimate-hint-0')), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const Key('ai-kcal-0'))).data,
      '195 kkal',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('ai-macros-0'))).data,
      'P 4,05 g · K 42,3 g · L 0,45 g',
    );

    await tapAndSettle(tester, find.byKey(const Key('ai-photo-add')));
    final entries = await harness.db.select(harness.db.entries).get();
    final entry = entries.single;
    expect(entry.foodId, 'food-rice');
    expect(entry.kcal, closeTo(195, 0.0001));
    expect(entry.protein, closeTo(2.7 * 1.5, 0.0001));
  });

  testWidgets(
    'portion stepper enforces a minimum of 10 g and toggling selects',
    (tester) async {
      useTallSurface(tester);
      final service = FakeVisionService(
        result: VisionEstimateSuccess(
          candidates: [riceCandidate(portionG: 5)],
          quota: const AiQuota(limit: 5, used: 1, remaining: 4),
        ),
      );
      final harness = AiPhotoHarness(service: service);
      addTearDown(harness.dispose);
      await openPhoto(tester, harness);
      await pickPhotoAndAnalyze(tester);

      // Initial estimate below the minimum is clamped to 10 g.
      expect(
        tester.widget<Text>(find.byKey(const Key('ai-portion-value-0'))).data,
        '10 g',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('ai-kcal-0'))).data,
        '13 kkal',
      );
      await tapAndSettle(tester, find.byKey(const Key('ai-portion-minus-0')));
      expect(
        tester.widget<Text>(find.byKey(const Key('ai-portion-value-0'))).data,
        '10 g',
      );

      expect(find.text('Tambah 1 item'), findsOneWidget);
      await tapAndSettle(tester, find.byKey(const Key('ai-candidate-check-0')));
      expect(
        tester
            .widget<Checkbox>(find.byKey(const Key('ai-candidate-check-0')))
            .value,
        isFalse,
      );
      expect(find.text('Tambah 0 item'), findsOneWidget);
      final disabledButton = tester.widget<FilledButton>(
        find.descendant(
          of: find.byKey(const Key('ai-photo-add')),
          matching: find.byType(FilledButton),
        ),
      );
      expect(disabledButton.onPressed, isNull);

      await tapAndSettle(tester, find.byKey(const Key('ai-candidate-check-0')));
      expect(find.text('Tambah 1 item'), findsOneWidget);
    },
  );

  testWidgets('camera button picks from camera and shows preview', (
    tester,
  ) async {
    useTallSurface(tester);
    final picker = FakeFoodImagePicker(bytes: samplePhotoPng);
    final harness = AiPhotoHarness(picker: picker);
    addTearDown(harness.dispose);
    await openPhoto(tester, harness);

    await tapAndSettle(tester, find.byKey(const Key('ai-photo-camera')));
    expect(picker.calls, [FoodImageSource.camera]);
    expect(find.byKey(const Key('ai-photo-preview')), findsOneWidget);
    expect(find.byKey(const Key('ai-photo-analyze')), findsOneWidget);
  });

  testWidgets('quota exhausted shows neutral copy, quota and manual CTA', (
    tester,
  ) async {
    useTallSurface(tester);
    final service = FakeVisionService(
      result: const VisionQuotaExhausted(
        quota: AiQuota(limit: 5, used: 5, remaining: 0),
      ),
    );
    final harness = AiPhotoHarness(service: service);
    addTearDown(harness.dispose);
    await openPhoto(tester, harness);
    await pickPhotoAndAnalyze(tester);

    expect(find.text('Sisa foto hari ini: 0 dari 5'), findsOneWidget);
    expect(
      find.text('Kuota foto hari ini habis. Coba lagi besok atau cari manual.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('ai-error-manual')), findsOneWidget);

    await tapAndSettle(tester, find.byKey(const Key('ai-error-manual')));
    expect(find.byKey(const Key('food-search-page')), findsOneWidget);
  });

  testWidgets('provider error shows retry and manual CTA; retry can succeed', (
    tester,
  ) async {
    useTallSurface(tester);
    final service = FakeVisionService(result: const VisionProviderError());
    final harness = AiPhotoHarness(service: service);
    addTearDown(harness.dispose);
    await openPhoto(tester, harness);
    await pickPhotoAndAnalyze(tester);

    expect(
      find.text('Foto belum bisa dibaca. Coba lagi atau cari manual.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('ai-error-retry')), findsOneWidget);
    expect(find.byKey(const Key('ai-error-manual')), findsOneWidget);

    service.result = sampleVisionSuccess();
    await tapAndSettle(tester, find.byKey(const Key('ai-error-retry')));
    expect(service.requests, hasLength(2));
    expect(find.byKey(const Key('ai-candidate-0')), findsOneWidget);
  });

  testWidgets('offline, unauthorized and invalid_image results show errors', (
    tester,
  ) async {
    useTallSurface(tester);
    final expectations = <VisionEstimateResult, String>{
      const VisionOffline():
          'Kamu sedang offline. Coba lagi saat tersambung atau cari manual.',
      const VisionUnauthorized():
          'Sesi berakhir. Silakan masuk lagi untuk memakai foto AI.',
      const VisionInvalidImage():
          'Foto belum bisa dibaca. Coba pilih foto lain atau cari manual.',
    };

    for (final entry in expectations.entries) {
      final service = FakeVisionService(result: entry.key);
      final harness = AiPhotoHarness(service: service);
      await openPhoto(tester, harness);
      await pickPhotoAndAnalyze(tester);
      expect(find.text(entry.value), findsOneWidget);
      await harness.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }
  });

  testWidgets('service exceptions fall back to the provider error copy', (
    tester,
  ) async {
    useTallSurface(tester);
    final service = FakeVisionService(error: Exception('boom'));
    final harness = AiPhotoHarness(service: service);
    addTearDown(harness.dispose);
    await openPhoto(tester, harness);
    await pickPhotoAndAnalyze(tester);

    expect(
      find.text('Foto belum bisa dibaca. Coba lagi atau cari manual.'),
      findsOneWidget,
    );
  });

  testWidgets('invalid picked bytes fail locally without calling the service', (
    tester,
  ) async {
    useTallSurface(tester);
    final picker = FakeFoodImagePicker(
      bytes: Uint8List.fromList([1, 2, 3, 4, 5]),
    );
    final service = FakeVisionService(result: sampleVisionSuccess());
    final harness = AiPhotoHarness(service: service, picker: picker);
    addTearDown(harness.dispose);
    await openPhoto(tester, harness);
    await tapAndSettle(tester, find.byKey(const Key('ai-photo-gallery')));

    expect(service.requests, isEmpty);
    expect(
      find.text(
        'Foto belum bisa dibaca. Coba pilih foto lain atau cari manual.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('ai-photo-preview')), findsNothing);
    expect(find.byKey(const Key('ai-error-manual')), findsOneWidget);
  });

  testWidgets(
    'empty candidates show a helpful error instead of an empty list',
    (tester) async {
      useTallSurface(tester);
      final service = FakeVisionService(
        result: const VisionEstimateSuccess(
          candidates: [],
          quota: AiQuota(limit: 5, used: 1, remaining: 4),
        ),
      );
      final harness = AiPhotoHarness(service: service);
      addTearDown(harness.dispose);
      await openPhoto(tester, harness);
      await pickPhotoAndAnalyze(tester);

      expect(find.text('Sisa foto hari ini: 4 dari 5'), findsOneWidget);
      expect(
        find.text(
          'Tidak ada makanan yang dikenali di foto. Coba foto lain atau cari '
          'manual.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('ai-error-manual')), findsOneWidget);
    },
  );

  testWidgets('loading state is shown while analysis is in flight', (
    tester,
  ) async {
    useTallSurface(tester);
    final service = FakeVisionService();
    final completer = Completer<VisionEstimateResult>();
    service.completer = completer;
    final harness = AiPhotoHarness(service: service);
    addTearDown(harness.dispose);
    await openPhoto(tester, harness);
    await tapAndSettle(tester, find.byKey(const Key('ai-photo-gallery')));
    await tester.ensureVisible(find.byKey(const Key('ai-photo-analyze')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('ai-photo-analyze')));
    await tester.pump();

    expect(find.byKey(const Key('ai-photo-analyzing')), findsOneWidget);
    expect(find.text('Menganalisis…'), findsOneWidget);

    completer.complete(sampleVisionSuccess());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai-photo-analyzing')), findsNothing);
    expect(find.byKey(const Key('ai-candidate-0')), findsOneWidget);
  });

  testWidgets('without a session the page shows a safe placeholder', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = AiPhotoHarness(userId: null);
    addTearDown(harness.dispose);
    await openPhoto(tester, harness);

    expect(find.byKey(const Key('ai-photo-page')), findsOneWidget);
    expect(find.text('Sesi berakhir'), findsOneWidget);
    expect(find.byKey(const Key('ai-photo-camera')), findsNothing);
    expect(find.byType(AiPhotoPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
