import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/db_dates.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:kalori/features/barcode/barcode_models.dart';
import 'package:kalori/features/barcode/barcode_providers.dart';
import 'package:kalori/features/barcode/barcode_service.dart';
import 'package:kalori/features/barcode/presentation/barcode_scan_page.dart';
import 'package:kalori/features/foods/food_format.dart';
import 'package:kalori/features/foods/food_models.dart';
import 'package:kalori/features/foods/food_providers.dart';
import 'package:kalori/features/foods/presentation/custom_food_page.dart';
import 'package:kalori/features/foods/presentation/food_search_page.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';

const String barcodeTestUserId = '00000000-0000-4000-8000-0000000000aa';
const String barcodeProductId = 'food-barcode-1';

BarcodeFood sampleBarcodeFood({
  String id = barcodeProductId,
  String name = 'Indomilk Susu UHT',
  String? brand = 'Indomilk',
  String barcode = '8991234567890',
}) {
  return BarcodeFood(
    id: id,
    name: name,
    brand: brand,
    barcode: barcode,
    kcal100g: 120,
    protein100g: 5,
    carb100g: 10,
    fat100g: 6,
    fiber100g: 0.5,
    servings: const [FoodServing(label: 'gelas', grams: 250)],
    category: 'minuman',
    source: FoodSource.off,
    verified: false,
  );
}

class FakeBarcodeService implements BarcodeService {
  FakeBarcodeService({this.result, this.error});

  BarcodeLookupResult? result;
  Object? error;
  Completer<BarcodeLookupResult>? completer;
  final List<String> barcodes = [];

  @override
  Future<BarcodeLookupResult> lookup(String barcode) async {
    barcodes.add(barcode);
    final pending = completer;
    if (pending != null) return pending.future;
    final failure = error;
    if (failure != null) throw failure;
    return result ?? const BarcodeNotFound();
  }
}

class BarcodeHarness {
  BarcodeHarness({this.userId = barcodeTestUserId, FakeBarcodeService? service})
    : service = service ?? FakeBarcodeService() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  }

  final String? userId;
  final FakeBarcodeService service;
  late final AppDatabase db;
  int syncTriggers = 0;
  GoRouter? _router;

  Widget build() {
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const Scaffold(
            key: Key('barcode-host'),
            body: Center(child: Text('Host')),
          ),
        ),
        GoRoute(
          path: '/catat/scan',
          builder: (context, state) {
            final params = state.uri.queryParameters;
            return BarcodeScanPage(
              initialMeal: mealFromQuery(params['meal']),
              initialDate: _parseDate(params['date']),
              clock: _fixedClock,
            );
          },
        ),
        GoRoute(
          path: '/catat/cari',
          builder: (context, state) {
            final params = state.uri.queryParameters;
            return FoodSearchPage(
              initialMeal: mealFromQuery(params['meal']),
              initialDate: _parseDate(params['date']),
            );
          },
        ),
        GoRoute(
          path: '/catat/custom',
          builder: (context, state) {
            final params = state.uri.queryParameters;
            return CustomFoodPage(
              foodId: params['id'],
              initialName: params['name'],
              initialBarcode: params['barcode'],
              initialKcal: params['kcal'],
              initialProtein: params['protein'],
              initialCarb: params['carb'],
              initialFat: params['fat'],
              initialFiber: params['fiber'],
            );
          },
        ),
      ],
    );
    _router = router;

    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(userId),
        postWriteSyncTriggerProvider.overrideWithValue(() => syncTriggers++),
        barcodeServiceProvider.overrideWithValue(service),
        barcodeCameraSupportedProvider.overrideWithValue(false),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: router,
        locale: const Locale('id', 'ID'),
        supportedLocales: const [Locale('id', 'ID')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
      ),
    );
  }

  Future<void> dispose() async {
    _router?.dispose();
    await db.close();
  }
}

DateTime _fixedClock() => DateTime(2026, 12, 15, 9);

DateTime? _parseDate(String? raw) {
  if (raw == null) return null;
  try {
    return parseDayKey(raw);
  } on FormatException {
    return null;
  }
}

Future<void> openScan(
  WidgetTester tester,
  BarcodeHarness harness, {
  String query = '',
}) async {
  await tester.pumpWidget(harness.build());
  await tester.pumpAndSettle();
  final router = harness._router!;
  unawaited(router.push('/catat/scan$query'));
  await tester.pumpAndSettle();
}

Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void useTallSurface(WidgetTester tester, {double height = 1800}) {
  tester.view.physicalSize = Size(800, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}
