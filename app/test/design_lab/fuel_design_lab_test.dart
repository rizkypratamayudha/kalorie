import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/app/app.dart';
import 'package:kalori/app/router.dart';
import 'package:kalori/core/auth/auth_providers.dart';
import 'package:kalori/features/dev/design_lab/fuel/fuel_design_lab_page.dart';
import 'package:kalori/features/dev/design_lab/fuel/fuel_sample_data.dart';
import 'package:kalori/features/dev/design_lab/fuel/fuel_tokens.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Loads the real fonts declared in pubspec so widget layouts measure with
/// the same metrics as the app (not the test font).
Future<void> _loadLabFonts() async {
  final display = FontLoader('SpaceGrotesk')
    ..addFont(rootBundle.load('assets/fonts/SpaceGrotesk-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/SpaceGrotesk-Bold.ttf'));
  await display.load();
  final body = FontLoader('PlusJakartaSans')
    ..addFont(rootBundle.load('assets/fonts/PlusJakartaSans-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/PlusJakartaSans-Medium.ttf'))
    ..addFont(rootBundle.load('assets/fonts/PlusJakartaSans-SemiBold.ttf'))
    ..addFont(rootBundle.load('assets/fonts/PlusJakartaSans-Bold.ttf'));
  await body.load();
  try {
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  } catch (_) {
    // Icon glyphs are not needed for layout assertions.
  }
}

FuelPalette? _scopePalette(WidgetTester tester) {
  final finder = find.byType(FuelScope);
  if (finder.evaluate().isEmpty) return null;
  return tester.widget<FuelScope>(finder).palette;
}

Future<void> _pumpLab(
  WidgetTester tester, {
  required FuelLabScreen screen,
  required FuelLabTheme theme,
  Size size = const Size(430, 900),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Builder(
        builder: (context) {
          final media = MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale));
          return MediaQuery(
            data: media,
            child: FuelDesignLabPage(
              initialScreen: screen,
              initialTheme: theme,
            ),
          );
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _expectScrollsCleanly(
  WidgetTester tester,
  Key scrollKey, {
  double totalDrag = -3000,
  double step = -500,
}) async {
  expect(tester.takeException(), isNull);
  var remaining = totalDrag;
  while (remaining < 0) {
    final drag = remaining.abs() > step.abs() ? step : remaining;
    await tester.drag(find.byKey(scrollKey), Offset(0, drag));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    remaining -= drag;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(_loadLabFonts);

  group('query parsing', () {
    test('screen defaults to home and accepts search/portion', () {
      expect(FuelLabScreen.parse(null), FuelLabScreen.home);
      expect(FuelLabScreen.parse('home'), FuelLabScreen.home);
      expect(FuelLabScreen.parse('search'), FuelLabScreen.search);
      expect(FuelLabScreen.parse('portion'), FuelLabScreen.portion);
      expect(FuelLabScreen.parse('unknown'), FuelLabScreen.home);
    });

    test('theme defaults to light and accepts dark', () {
      expect(FuelLabTheme.parse(null), FuelLabTheme.light);
      expect(FuelLabTheme.parse('light'), FuelLabTheme.light);
      expect(FuelLabTheme.parse('dark'), FuelLabTheme.dark);
      expect(FuelLabTheme.parse('sepia'), FuelLabTheme.light);
    });

    test('id-ID number formatting uses dots and commas', () {
      expect(fuelKcal(1480), '1.480');
      expect(fuelKcal(504), '504');
      expect(fuelQty(1.5), '1,5');
      expect(fuelQty(1.2), '1,2');
      expect(fuelQty(12), '12');
      expect(fuelQty(12.4), '12,4');
    });
  });

  group('home', () {
    for (final theme in FuelLabTheme.values) {
      testWidgets('renders key content (${theme.name})', (tester) async {
        await _pumpLab(tester, screen: FuelLabScreen.home, theme: theme);
        expect(tester.takeException(), isNull);

        expect(find.text('Selasa, 15 Des'), findsOneWidget);
        expect(find.text('12 hari'), findsOneWidget);
        expect(find.text('SISA HARI INI'), findsOneWidget);
        expect(find.text('620'), findsOneWidget);
        expect(find.text('kkal'), findsOneWidget);
        expect(find.text('1.480 dari 2.100 kkal'), findsOneWidget);
        expect(find.text('70% dari target'), findsOneWidget);
        expect(find.text('Target 2.100 kkal'), findsOneWidget);

        expect(find.text('MAKRO'), findsOneWidget);
        expect(find.text('PROTEIN'), findsOneWidget);
        expect(find.text('KARBO'), findsOneWidget);
        expect(find.text('LEMAK'), findsOneWidget);
        expect(find.text('AIR'), findsOneWidget);
        expect(find.text('1,2'), findsOneWidget);
        expect(find.text('/ 2,5 L'), findsOneWidget);

        expect(find.text('SARAPAN'), findsOneWidget);
        expect(find.text('420 kkal'), findsOneWidget);
        expect(find.text('Nasi putih'), findsWidgets);
        expect(find.text('1 centong'), findsOneWidget);
        expect(find.text('Kopi susu'), findsOneWidget);

        // Bottom navigation: five slots, active item has the lime dot.
        expect(find.byKey(const Key('fuel-nav-home')), findsOneWidget);
        expect(find.byKey(const Key('fuel-nav-history')), findsOneWidget);
        expect(find.byKey(const Key('fuel-nav-add')), findsOneWidget);
        expect(find.byKey(const Key('fuel-nav-weight')), findsOneWidget);
        expect(find.byKey(const Key('fuel-nav-account')), findsOneWidget);

        // Scroll to the remaining meals (ListView builds lazily).
        await _expectScrollsCleanly(tester, const Key('fuel-home-scroll'));
        expect(find.text('680 kkal'), findsOneWidget);
        expect(find.text('CAMILAN'), findsOneWidget);
        expect(find.text('0 kkal'), findsOneWidget);
        expect(find.text('Tambah'), findsOneWidget);
        expect(find.text('MAKAN MALAM'), findsOneWidget);
        expect(find.text('380 kkal'), findsOneWidget);
        expect(find.text('1,5 centong'), findsOneWidget);
        expect(find.text('Tumis kangkung'), findsOneWidget);
      });
    }

    testWidgets('no overflow at 360x800 in light and dark', (tester) async {
      for (final theme in FuelLabTheme.values) {
        await _pumpLab(
          tester,
          screen: FuelLabScreen.home,
          theme: theme,
          size: const Size(360, 800),
        );
        await _expectScrollsCleanly(tester, const Key('fuel-home-scroll'));
      }
    });

    testWidgets('gauge fill animates on load and respects reduced motion', (
      tester,
    ) async {
      FractionallySizedBox fill() {
        return tester.widget<FractionallySizedBox>(
          find.descendant(
            of: find.byKey(const Key('fuel-gauge')),
            matching: find.byType(FractionallySizedBox),
          ),
        );
      }

      Future<void> pumpHome({required bool disableAnimations}) async {
        tester.view.physicalSize = const Size(430, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(disableAnimations: disableAnimations),
                child: const FuelDesignLabPage(),
              ),
            ),
          ),
        );
      }

      // Motion allowed: first frame starts at 0 and settles at ~70%.
      await pumpHome(disableAnimations: false);
      expect(fill().widthFactor, 0);
      await tester.pumpAndSettle();
      expect(
        fill().widthFactor,
        closeTo(FuelSampleData.targetFraction, 0.0001),
      );

      // Reduced motion: already at the final value on the first frame.
      await pumpHome(disableAnimations: true);
      expect(
        fill().widthFactor,
        closeTo(FuelSampleData.targetFraction, 0.0001),
      );
    });

    testWidgets('no overflow at 360x800 with 1.3x text scale', (tester) async {
      for (final theme in FuelLabTheme.values) {
        await _pumpLab(
          tester,
          screen: FuelLabScreen.home,
          theme: theme,
          size: const Size(360, 800),
          textScale: 1.3,
        );
        await _expectScrollsCleanly(tester, const Key('fuel-home-scroll'));
      }
    });

    testWidgets('nav add and empty meal open search; inactive tabs toast', (
      tester,
    ) async {
      await _pumpLab(
        tester,
        screen: FuelLabScreen.home,
        theme: FuelLabTheme.light,
      );

      await tester.tap(find.byKey(const Key('fuel-nav-history')));
      await tester.pumpAndSettle();
      expect(find.text('Prototype'), findsOneWidget);

      await tester.tap(find.byKey(const Key('fuel-nav-add')));
      await tester.pumpAndSettle();
      expect(find.text('Catat makan'), findsOneWidget);

      // Back arrow returns to the home prototype.
      await tester.tap(find.byKey(const Key('fuel-search-back')));
      await tester.pumpAndSettle();
      expect(find.text('SISA HARI INI'), findsOneWidget);

      // The empty "Camilan" row also jumps to search.
      await tester.drag(
        find.byKey(const Key('fuel-home-scroll')),
        const Offset(0, -2000),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('fuel-add-Camilan')));
      await tester.pumpAndSettle();
      expect(find.text('Catat makan'), findsOneWidget);
    });
  });

  group('search', () {
    for (final theme in FuelLabTheme.values) {
      testWidgets('renders key content (${theme.name})', (tester) async {
        await _pumpLab(tester, screen: FuelLabScreen.search, theme: theme);
        expect(tester.takeException(), isNull);

        expect(find.text('Catat makan'), findsOneWidget);
        expect(find.text('Cari makanan…'), findsOneWidget);
        expect(find.text('Scan'), findsOneWidget);
        expect(find.text('Foto'), findsOneWidget);

        expect(find.text('SERING DICATAT'), findsOneWidget);
        expect(find.text('Nasi putih'), findsWidgets);
        expect(find.text('Terakhir 1,5 centong'), findsOneWidget);
        expect(find.text('Terakhir 1 butir'), findsOneWidget);
        expect(find.text('Terakhir 1 gelas'), findsOneWidget);
        expect(find.text('Terakhir 1 potong'), findsOneWidget);

        for (final category in [
          'Semua',
          'Nasi',
          'Lauk',
          'Sayur',
          'Buah',
          'Minuman',
        ]) {
          expect(find.text(category), findsOneWidget);
        }

        expect(find.text('HASIL'), findsOneWidget);
        expect(find.text('4 makanan'), findsOneWidget);
        expect(find.text('TKPI'), findsNWidgets(4));
        expect(find.text('180 kkal / 100 g'), findsOneWidget);
        expect(find.text('168 kkal / 100 g'), findsOneWidget);
        expect(find.text('155 kkal / 100 g'), findsOneWidget);
        expect(find.text('120 kkal / 100 g'), findsOneWidget);
        expect(find.text('Nasi rames'), findsOneWidget);
        expect(find.text('Nasi tim'), findsOneWidget);

        // Full-screen flow: bottom navigation is hidden.
        expect(find.byKey(const Key('fuel-nav-home')), findsNothing);
        expect(find.byKey(const Key('fuel-nav-add')), findsNothing);
        expect(find.text('Riwayat'), findsNothing);
      });
    }

    testWidgets('no overflow at 360x800 in light and dark', (tester) async {
      for (final theme in FuelLabTheme.values) {
        await _pumpLab(
          tester,
          screen: FuelLabScreen.search,
          theme: theme,
          size: const Size(360, 800),
        );
        await _expectScrollsCleanly(tester, const Key('fuel-search-scroll'));
      }
    });

    testWidgets('no overflow at 360x800 with 1.3x text scale', (tester) async {
      for (final theme in FuelLabTheme.values) {
        await _pumpLab(
          tester,
          screen: FuelLabScreen.search,
          theme: theme,
          size: const Size(360, 800),
          textScale: 1.3,
        );
        await _expectScrollsCleanly(tester, const Key('fuel-search-scroll'));
      }
    });

    testWidgets('rows, quick add and action buttons show Prototype toast', (
      tester,
    ) async {
      await _pumpLab(
        tester,
        screen: FuelLabScreen.search,
        theme: FuelLabTheme.light,
      );

      Future<void> dismissSnack() async {
        await tester.pump(const Duration(milliseconds: 1400));
        await tester.pumpAndSettle();
        expect(find.text('Prototype'), findsNothing);
      }

      Future<void> tapVisible(Key key) async {
        final finder = find.byKey(key);
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tapVisible(const Key('fuel-action-scan'));
      expect(find.text('Prototype'), findsOneWidget);
      await dismissSnack();

      await tapVisible(const Key('fuel-action-photo'));
      expect(find.text('Prototype'), findsOneWidget);
      await dismissSnack();

      await tapVisible(const Key('fuel-quick-add-Nasi putih'));
      expect(find.text('Prototype'), findsOneWidget);
      await dismissSnack();

      await tapVisible(const Key('fuel-quick-Nasi putih'));
      expect(find.text('Prototype'), findsOneWidget);
      await dismissSnack();

      await tapVisible(const Key('fuel-category-Lauk'));
      expect(tester.takeException(), isNull);

      await tapVisible(const Key('fuel-result-Nasi goreng'));
      expect(find.text('Prototype'), findsOneWidget);
      await dismissSnack();

      await tapVisible(const Key('fuel-result-Nasi tim'));
      expect(find.text('Prototype'), findsOneWidget);
    });
  });

  group('portion', () {
    for (final theme in FuelLabTheme.values) {
      testWidgets('renders key content (${theme.name})', (tester) async {
        await _pumpLab(tester, screen: FuelLabScreen.portion, theme: theme);
        expect(tester.takeException(), isNull);

        expect(find.text('Nasi goreng'), findsOneWidget);
        expect(find.text('168 kkal / 100 g'), findsOneWidget);
        expect(find.text('504'), findsOneWidget);
        expect(find.text('kkal'), findsOneWidget);
        expect(find.text('P 12 g'), findsOneWidget);
        expect(find.text('K 72 g'), findsOneWidget);
        expect(find.text('L 18 g'), findsOneWidget);

        expect(find.text('gram'), findsOneWidget);
        expect(find.text('centong'), findsOneWidget);
        expect(find.text('porsi'), findsOneWidget);

        expect(find.text('300'), findsOneWidget);
        expect(find.text('g'), findsOneWidget);

        expect(find.text('Sarapan'), findsOneWidget);
        expect(find.text('Makan siang'), findsOneWidget);
        expect(find.text('Makan malam'), findsOneWidget);
        expect(find.text('Camilan'), findsOneWidget);

        expect(find.text('Tambah ke Makan siang · 504 kkal'), findsOneWidget);
        expect(find.text('Hapus catatan'), findsOneWidget);

        // Full-screen sheet: bottom navigation is hidden.
        expect(find.byKey(const Key('fuel-nav-home')), findsNothing);
      });
    }

    testWidgets('no overflow at 360x800 in light and dark', (tester) async {
      for (final theme in FuelLabTheme.values) {
        await _pumpLab(
          tester,
          screen: FuelLabScreen.portion,
          theme: theme,
          size: const Size(360, 800),
        );
        await _expectScrollsCleanly(tester, const Key('fuel-portion-scroll'));
      }
    });

    testWidgets('no overflow at 360x800 with 1.3x text scale', (tester) async {
      for (final theme in FuelLabTheme.values) {
        await _pumpLab(
          tester,
          screen: FuelLabScreen.portion,
          theme: theme,
          size: const Size(360, 800),
          textScale: 1.3,
        );
        await _expectScrollsCleanly(tester, const Key('fuel-portion-scroll'));
      }
    });

    testWidgets('stepper, units and meal chips update the live preview', (
      tester,
    ) async {
      await _pumpLab(
        tester,
        screen: FuelLabScreen.portion,
        theme: FuelLabTheme.light,
      );

      // +10 g -> 310 g, 521 kkal, macros with id-ID decimals.
      await tester.tap(find.byKey(const Key('fuel-stepper-plus')));
      await tester.pumpAndSettle();
      expect(find.text('310'), findsOneWidget);
      expect(find.text('521'), findsOneWidget);
      expect(find.text('P 12,4 g'), findsOneWidget);
      expect(find.text('K 74,4 g'), findsOneWidget);
      expect(find.text('L 18,6 g'), findsOneWidget);
      expect(find.text('Tambah ke Makan siang · 521 kkal'), findsOneWidget);

      // -10 g -> back to 300 g / 504 kkal.
      await tester.tap(find.byKey(const Key('fuel-stepper-minus')));
      await tester.pumpAndSettle();
      expect(find.text('300'), findsOneWidget);
      expect(find.text('504'), findsOneWidget);

      // "porsi": 300 g = 1,5 porsi (200 g each), same calories.
      await tester.tap(find.byKey(const Key('fuel-unit-porsi')));
      await tester.pumpAndSettle();
      expect(find.text('1,5'), findsOneWidget);
      expect(find.text('porsi'), findsNWidgets(2)); // pill + stepper suffix
      expect(find.text('1 porsi = 200 g'), findsOneWidget);
      expect(find.text('504'), findsOneWidget);

      // "centong": 300 g = 3 centong (100 g each).
      await tester.tap(find.byKey(const Key('fuel-unit-centong')));
      await tester.pumpAndSettle();
      expect(find.text('3'), findsOneWidget);
      expect(find.text('centong'), findsNWidgets(2));
      expect(find.text('1 centong = 100 g'), findsOneWidget);
      expect(find.text('504'), findsOneWidget);

      // Stepping in centong uses 0,5 steps and id-ID decimals.
      await tester.tap(find.byKey(const Key('fuel-stepper-plus')));
      await tester.pumpAndSettle();
      expect(find.text('3,5'), findsOneWidget);
      expect(find.text('588'), findsOneWidget); // 350 g * 1,68

      // Meal chip updates the CTA.
      await tester.tap(find.byKey(const Key('fuel-meal-makan-malam')));
      await tester.pumpAndSettle();
      expect(find.text('Tambah ke Makan malam · 588 kkal'), findsOneWidget);

      // CTA and delete stay prototype-only.
      await tester.ensureVisible(find.byKey(const Key('fuel-portion-cta')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('fuel-portion-cta')));
      await tester.pumpAndSettle();
      expect(find.text('Prototype'), findsOneWidget);

      // Let the toast expire so it no longer floats over the delete action.
      await tester.pump(const Duration(milliseconds: 1400));
      await tester.pumpAndSettle();
      expect(find.text('Prototype'), findsNothing);

      await tester.ensureVisible(find.byKey(const Key('fuel-portion-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('fuel-portion-delete')));
      await tester.pumpAndSettle();
      expect(find.text('Prototype'), findsOneWidget);
    });

    testWidgets('gram stepper stops at the 10 g minimum', (tester) async {
      await _pumpLab(
        tester,
        screen: FuelLabScreen.portion,
        theme: FuelLabTheme.dark,
      );
      for (var i = 0; i < 35; i++) {
        final minus = find.byKey(const Key('fuel-stepper-minus'));
        await tester.tap(minus);
        await tester.pumpAndSettle();
      }
      expect(find.text('10'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('lab chrome', () {
    testWidgets('segmented controls switch screen and theme', (tester) async {
      await _pumpLab(
        tester,
        screen: FuelLabScreen.home,
        theme: FuelLabTheme.light,
      );
      expect(_scopePalette(tester), same(FuelPalette.light));
      expect(find.text('SISA HARI INI'), findsOneWidget);

      await tester.tap(find.byKey(const Key('lab-tab-dark')));
      await tester.pumpAndSettle();
      expect(_scopePalette(tester), same(FuelPalette.dark));

      await tester.tap(find.byKey(const Key('lab-tab-search')));
      await tester.pumpAndSettle();
      expect(find.text('Catat makan'), findsOneWidget);

      await tester.tap(find.byKey(const Key('lab-tab-portion')));
      await tester.pumpAndSettle();
      expect(find.text('Nasi goreng'), findsOneWidget);

      await tester.tap(find.byKey(const Key('lab-tab-light')));
      await tester.pumpAndSettle();
      expect(_scopePalette(tester), same(FuelPalette.light));

      await tester.tap(find.byKey(const Key('lab-tab-home')));
      await tester.pumpAndSettle();
      expect(find.text('SISA HARI INI'), findsOneWidget);
    });

    testWidgets('desktop width centers the 430px canvas', (tester) async {
      await _pumpLab(
        tester,
        screen: FuelLabScreen.home,
        theme: FuelLabTheme.light,
        size: const Size(1280, 900),
      );
      expect(tester.takeException(), isNull);
      final scaffold = tester.getRect(
        find.byKey(const Key('fuel-lab-scaffold')),
      );
      // 430 max width minus the 1px hairline frame on each side on desktop.
      expect(scaffold.width, lessThanOrEqualTo(430));
      expect(scaffold.width, greaterThanOrEqualTo(426));
      expect(scaffold.center.dx, 640);
    });

    testWidgets('wide phone 430x900 lays out cleanly in dark', (tester) async {
      for (final screen in FuelLabScreen.values) {
        await _pumpLab(
          tester,
          screen: screen,
          theme: FuelLabTheme.dark,
          size: const Size(430, 900),
        );
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('deep link /dev/designlab/fuel', () {
    testWidgets('opens requested screen and theme from query params', (
      tester,
    ) async {
      final container = ProviderContainer(
        overrides: [
          authGuardEnabledProvider.overrideWithValue(false),
          sessionNotifierProvider.overrideWithValue(
            ValueNotifier<Session?>(null),
          ),
        ],
      );
      addTearDown(container.dispose);
      final router = container.read(routerProvider);

      router.go('/dev/designlab/fuel?screen=portion&theme=dark');
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const KaloriApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Nasi goreng'), findsOneWidget);
      expect(find.text('504'), findsOneWidget);
      expect(_scopePalette(tester), same(FuelPalette.dark));

      router.go('/dev/designlab/fuel?screen=search&theme=light');
      await tester.pumpAndSettle();
      expect(find.text('Catat makan'), findsOneWidget);
      expect(find.text('SERING DICATAT'), findsOneWidget);
      expect(_scopePalette(tester), same(FuelPalette.light));

      router.go('/dev/designlab/fuel');
      await tester.pumpAndSettle();
      expect(find.text('SISA HARI INI'), findsOneWidget);
      expect(_scopePalette(tester), same(FuelPalette.light));
    });
  });
}
