import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/ui/food_thumbnail.dart';
import 'package:kalori/features/ai_photo/ai_photo_models.dart';
import 'package:material_ui/material_ui.dart';

import 'ai_photo_test_support.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets(
    'analyzing shows overlay, rotating status and shimmer skeletons, then '
    'result cards with thumbnails',
    (tester) async {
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
      expect(find.byKey(const Key('ai-photo-preview')), findsOneWidget);
      expect(find.byKey(const Key('ai-photo-skeleton-list')), findsOneWidget);
      expect(find.byKey(const Key('ai-candidate-skeleton-0')), findsOneWidget);
      expect(find.byKey(const Key('ai-candidate-skeleton-1')), findsOneWidget);
      expect(find.byKey(const Key('ai-candidate-skeleton-2')), findsOneWidget);
      expect(find.text('Mengenali makanan…'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 1250));
      expect(find.text('Memperkirakan porsi…'), findsOneWidget);
      expect(find.text('Mengenali makanan…'), findsNothing);

      await tester.pump(const Duration(milliseconds: 1200));
      expect(find.text('Mencocokkan database…'), findsOneWidget);

      completer.complete(sampleVisionSuccess());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ai-photo-analyzing')), findsNothing);
      expect(find.byKey(const Key('ai-photo-skeleton-list')), findsNothing);
      expect(find.byKey(const Key('ai-candidate-0')), findsOneWidget);
      expect(find.byKey(const Key('ai-candidate-1')), findsOneWidget);
      expect(find.byKey(const Key('ai-candidate-2')), findsOneWidget);
      expect(find.byType(FoodThumbnail), findsNWidgets(3));
      expect(find.text('Tambah 2 item'), findsOneWidget);
    },
  );

  testWidgets('candidate checkbox bounce and CTA count update settle', (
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
    await openPhoto(tester, harness);
    await pickPhotoAndAnalyze(tester);

    expect(find.text('Tambah 2 item'), findsOneWidget);
    expect(find.byKey(const Key('ai-selected-total')), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('ai-candidate-check-1')));
    expect(find.text('Tambah 1 item'), findsOneWidget);
    await tapAndSettle(tester, find.byKey(const Key('ai-candidate-check-1')));
    expect(find.text('Tambah 2 item'), findsOneWidget);
  });

  testWidgets('reduced motion keeps the analyzing overlay static and settles', (
    tester,
  ) async {
    useTallSurface(tester);
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );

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
    expect(find.text('Mengenali makanan…'), findsOneWidget);

    // No repeating ticker under reduced motion: pumping time keeps the
    // first status and does not schedule ongoing frames.
    await tester.pump(const Duration(milliseconds: 2000));
    expect(find.text('Mengenali makanan…'), findsOneWidget);

    completer.complete(sampleVisionSuccess());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('ai-candidate-0')), findsOneWidget);
  });
}
