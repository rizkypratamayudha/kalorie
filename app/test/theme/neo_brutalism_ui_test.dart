import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:kalori/core/theme/app_tokens.dart';
import 'package:kalori/core/ui/app_card.dart';
import 'package:kalori/core/ui/neo_widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../diary/diary_test_support.dart';
import '../insights/insights_test_support.dart';
import '../weight/weight_test_support.dart';

Widget _wrapWidget(Widget child, {bool reduceMotion = false}) {
  return MaterialApp(
    theme: AppTheme.light,
    home: MediaQuery(
      data: MediaQueryData(
        size: const Size(800, 600),
        disableAnimations: reduceMotion,
      ),
      child: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('id_ID');
  });

  test('AppPalette defines Neo-Brutalist border and shadow tokens', () {
    expect(AppPalette.light.border, const Color(0xFF12110D));
    expect(AppPalette.light.borderStrong, const Color(0xFF12110D));
    expect(AppPalette.light.shadow, const Color(0xFF12110D));

    expect(AppPalette.dark.border, const Color(0xFF3E3A2F));
    expect(AppPalette.dark.borderStrong, const Color(0xFFF5F1E6));
    expect(AppPalette.dark.shadow, const Color(0xFF2D2A20));

    final copied = AppPalette.light.copyWith(
      border: const Color(0xFF111111),
      shadow: const Color(0xFF222222),
    );
    expect(copied.border, const Color(0xFF111111));
    expect(copied.shadow, const Color(0xFF222222));

    final mid = AppPalette.light.lerp(AppPalette.dark, 0.5);
    expect(
      mid.border,
      Color.lerp(AppPalette.light.border, AppPalette.dark.border, 0.5),
    );
    expect(
      mid.shadow,
      Color.lerp(AppPalette.light.shadow, AppPalette.dark.shadow, 0.5),
    );
  });

  testWidgets('NeoSurface, NeoBadge, NeoSectionHeader and AppCard render cleanly', (
    tester,
  ) async {
    var tapped = 0;
    await tester.pumpWidget(
      _wrapWidget(
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const NeoSectionHeader(title: 'Ringkasan'),
            const SizedBox(height: 8),
            const NeoBadge(label: 'Sisa hari ini', dotColor: Color(0xFFFF5A1F)),
            const SizedBox(height: 8),
            NeoSurface(
              key: const Key('neo-surface'),
              child: const Text('Surface content'),
            ),
            const SizedBox(height: 8),
            AppCard(
              inkKey: const Key('neo-app-card'),
              onTap: () => tapped++,
              child: const Text('Interactive card'),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('RINGKASAN'), findsOneWidget);
    expect(find.text('SISA HARI INI'), findsOneWidget);
    expect(find.text('Surface content'), findsOneWidget);

    final container = tester.widget<Container>(
      find.descendant(
        of: find.byKey(const Key('neo-surface')),
        matching: find.byType(Container),
      ),
    );
    final decoration = container.decoration as BoxDecoration;
    expect(decoration.border, isNotNull);
    expect(decoration.boxShadow, hasLength(1));
    expect(decoration.boxShadow!.first.blurRadius, 0);
    expect(decoration.boxShadow!.first.offset, const Offset(4, 4));

    await tester.tap(find.byKey(const Key('neo-app-card')));
    await tester.pumpAndSettle();
    expect(tapped, 1);
  });

  testWidgets('NeoPressable reacts to pointer down and respects reduced motion', (
    tester,
  ) async {
    bool? lastPressed;
    await tester.pumpWidget(
      _wrapWidget(
        NeoPressable(
          pressDepth: 2,
          builder: (context, pressed) {
            lastPressed = pressed;
            return const SizedBox(
              key: Key('press-target'),
              width: 120,
              height: 48,
            );
          },
        ),
      ),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('press-target'))),
    );
    await tester.pump();
    expect(lastPressed, isTrue);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(lastPressed, isFalse);

    await tester.pumpWidget(
      _wrapWidget(
        NeoPressable(
          pressDepth: 2,
          builder: (context, pressed) {
            lastPressed = pressed;
            return const SizedBox(
              key: Key('press-target'),
              width: 120,
              height: 48,
            );
          },
        ),
        reduceMotion: true,
      ),
    );
    final reducedGesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('press-target'))),
    );
    await tester.pump();
    expect(lastPressed, isFalse);
    await reducedGesture.up();
  });

  testWidgets('Desktop 2-column layout renders Home, History and Weight cleanly', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // 1. HomePage desktop layout
    final diaryHarness = DiaryHarness();
    addTearDown(diaryHarness.dispose);
    await seedProfile(diaryHarness.db);
    await seedFoods(diaryHarness.db);
    await diaryHarness.writer.addEntry(
      userId: testUserId,
      name: 'Nasi putih',
      kcal100g: 130,
      protein100g: 2.4,
      carb100g: 28.6,
      qtyG: 100,
      meal: Meal.breakfast,
      loggedDate: DateTime.now(),
      foodId: riceId,
    );

    await tester.pumpWidget(diaryHarness.buildHome());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('diary-remaining-value')), findsOneWidget);
    expect(find.byKey(const Key('diary-add-breakfast')), findsOneWidget);
    expect(find.byKey(const Key('diary-water-card')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 2. HistoryPage desktop layout
    final insightsHarness = InsightsHarness();
    addTearDown(insightsHarness.dispose);
    await insightsHarness.seedProfile();
    await insightsHarness.addEntry(date: insightsToday(), kcal: 500, protein: 25);

    await tester.pumpWidget(insightsHarness.buildHistory());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('history-content')), findsOneWidget);
    expect(find.byKey(const Key('history-heatmap-card')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // 3. WeightPage desktop layout
    final weightHarness = WeightHarness();
    addTearDown(weightHarness.dispose);
    await weightHarness.seedWeight(date: weightToday(), kg: 68.4);

    await tester.pumpWidget(weightHarness.buildWeight());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('weight-content')), findsOneWidget);
    expect(find.byKey(const Key('weight-goal-card')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
