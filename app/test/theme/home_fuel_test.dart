import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:kalori/core/theme/app_tokens.dart';
import 'package:kalori/core/ui/food_thumbnail.dart';
import 'package:kalori/core/ui/fuel_gauge.dart';
import 'package:kalori/features/diary/presentation/home_page.dart';
import 'package:kalori/features/foods/food_providers.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';

import '../diary/diary_test_support.dart';

Widget _themedHome(DiaryHarness harness, ThemeData theme) {
  return ProviderScope(
    overrides: [
      appDatabaseProvider.overrideWithValue(harness.db),
      currentUserIdProvider.overrideWithValue(testUserId),
      postWriteSyncTriggerProvider.overrideWithValue(() {}),
    ],
    child: MaterialApp(
      theme: theme,
      locale: const Locale('id', 'ID'),
      supportedLocales: const [Locale('id', 'ID')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const HomePage(),
    ),
  );
}

Future<void> _seedPopulatedDay(DiaryHarness harness) async {
  await seedProfile(harness.db);
  await seedFoods(harness.db);
  final today = DateTime.now();
  await harness.writer.addEntry(
    userId: testUserId,
    name: 'Nasi putih',
    kcal100g: 100,
    protein100g: 2,
    carb100g: 20,
    qtyG: 150,
    meal: Meal.breakfast,
    loggedDate: today,
    foodType: FoodType.global,
    foodId: riceId,
    portionLabel: '1,5 centong',
  );
  await harness.writer.addEntry(
    userId: testUserId,
    name: 'Ayam goreng',
    kcal100g: 200,
    protein100g: 10,
    fat100g: 5,
    qtyG: 100,
    meal: Meal.lunch,
    loggedDate: today,
    foodId: chickenId,
    portionLabel: '100 g',
  );
  await harness.writer.addEntry(
    userId: testUserId,
    name: 'Nasi putih',
    kcal100g: 100,
    protein100g: 2,
    carb100g: 20,
    qtyG: 50,
    meal: Meal.snack,
    loggedDate: today,
    foodId: riceId,
    portionLabel: '50 g',
  );
}

void main() {
  setUpAll(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    await initializeDateFormatting('id_ID');
  });

  testWidgets('seeded dashboard renders hero, gauge, bento and meals', (
    tester,
  ) async {
    useTallSurface(tester);
    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await _seedPopulatedDay(harness);

    await tester.pumpWidget(harness.buildHome());
    await tester.pumpAndSettle();

    // Date row + hero.
    expect(find.byKey(const Key('diary-prev-day')), findsOneWidget);
    expect(find.byKey(const Key('diary-next-day')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('diary-day-label'))).data,
      'Hari ini',
    );
    expect(find.text('SISA HARI INI'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('diary-remaining-value'))).data,
      '1.600',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('diary-consumed-target'))).data,
      '400 / 2.000',
    );
    expect(find.text('Sisa 1.600 kkal hari ini'), findsOneWidget);

    // Fuel gauge carries the consumed fraction.
    final gaugeFinder = find.byKey(const Key('diary-fuel-gauge'));
    expect(gaugeFinder, findsOneWidget);
    expect(tester.widget<FuelGauge>(gaugeFinder).fraction, closeTo(0.2, 1e-6));
    expect(find.text('20% dari target'), findsOneWidget);
    expect(find.text('Target 2.000 kkal'), findsOneWidget);

    // Bento tiles: three macros + target.
    expect(find.text('MAKRO'), findsOneWidget);
    expect(find.text('Protein'), findsOneWidget);
    expect(find.text('Karbo'), findsOneWidget);
    expect(find.text('Lemak'), findsOneWidget);
    expect(find.text('Target'), findsOneWidget);
    expect(find.text('14 / 100 g'), findsOneWidget);
    expect(find.text('40 / 250 g'), findsOneWidget);
    expect(find.text('5 / 60 g'), findsOneWidget);
    expect(find.text('2.000 kkal'), findsOneWidget);
    expect(find.text('20% terpakai'), findsOneWidget);
    expect(find.byKey(const Key('diary-stat-protein')), findsOneWidget);
    expect(find.byKey(const Key('diary-stat-carb')), findsOneWidget);
    expect(find.byKey(const Key('diary-stat-fat')), findsOneWidget);
    expect(find.byKey(const Key('diary-stat-target')), findsOneWidget);

    // Meals: uppercase labels, subtotals, rows and add actions.
    for (final label in ['SARAPAN', 'MAKAN SIANG', 'MAKAN MALAM', 'CAMILAN']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.byKey(const Key('diary-subtotal-breakfast')), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('diary-subtotal-breakfast')))
          .data,
      '150 kkal',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('diary-subtotal-dinner'))).data,
      '0 kkal',
    );
    for (final meal in Meal.values) {
      expect(find.byKey(Key('diary-add-${meal.name}')), findsOneWidget);
    }
    expect(find.byKey(const Key('diary-empty-dinner')), findsOneWidget);
    expect(find.byKey(const Key('diary-empty-breakfast')), findsNothing);
    expect(find.text('Belum ada catatan.'), findsOneWidget);
    expect(find.byType(FoodThumbnail), findsNWidgets(3));

    final entries = await harness.db.select(harness.db.entries).get();
    expect(entries, hasLength(3));
    for (final entry in entries) {
      expect(find.byKey(Key('diary-entry-${entry.id}')), findsOneWidget);
      expect(find.byKey(Key('diary-entry-kcal-${entry.id}')), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('light and dark Fuel themes render at 360x800 without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final harness = DiaryHarness();
    addTearDown(harness.dispose);
    await _seedPopulatedDay(harness);

    final cases = <(ThemeData, AppPalette)>[
      (AppTheme.light, AppPalette.light),
      (AppTheme.dark, AppPalette.dark),
    ];

    for (final (theme, palette) in cases) {
      await tester.pumpWidget(_themedHome(harness, theme));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final context = tester.element(find.byType(Scaffold).first);
      final resolved = Theme.of(context);
      expect(resolved.colorScheme.primary, const Color(0xFFC6F24E));
      expect(resolved.colorScheme.onPrimary, const Color(0xFF12110D));
      expect(resolved.colorScheme.surface, palette.surface);
      expect(resolved.colorScheme.outline, palette.outline);
      expect(resolved.scaffoldBackgroundColor, palette.background);
      expect(resolved.appBarTheme.titleTextStyle?.fontFamily, 'SpaceGrotesk');
      expect(resolved.textTheme.bodyMedium?.fontFamily, 'PlusJakartaSans');
      expect(
        tester
            .widget<Scaffold>(find.byKey(const Key('home-page')))
            .backgroundColor,
        palette.background,
      );

      // Scroll through the whole dashboard looking for layout overflows.
      await tester.drag(
        find.byKey(const Key('diary-home-scroll')),
        const Offset(0, -700),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.drag(
        find.byKey(const Key('diary-home-scroll')),
        const Offset(0, -700),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
