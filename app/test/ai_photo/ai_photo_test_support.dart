import 'dart:async';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/db_dates.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:kalori/features/ai_photo/ai_photo_models.dart';
import 'package:kalori/features/ai_photo/ai_photo_providers.dart';
import 'package:kalori/features/ai_photo/ai_photo_service.dart';
import 'package:kalori/features/ai_photo/food_image_picker.dart';
import 'package:kalori/features/ai_photo/presentation/ai_photo_page.dart';
import 'package:kalori/features/foods/food_format.dart';
import 'package:kalori/features/foods/food_models.dart';
import 'package:kalori/features/foods/food_providers.dart';
import 'package:kalori/features/foods/presentation/custom_food_page.dart';
import 'package:kalori/features/foods/presentation/food_search_page.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:material_ui/material_ui.dart';

const String aiTestUserId = '00000000-0000-4000-8000-0000000000aa';

const AiFoodMatch riceMatch = AiFoodMatch(
  id: 'food-rice',
  name: 'Nasi putih',
  kcal100g: 130,
  protein100g: 2.7,
  carb100g: 28.2,
  fat100g: 0.3,
  servings: [FoodServing(label: 'centong', grams: 100)],
  source: FoodSource.tkpi,
);

const AiFoodMatch chickenMatch = AiFoodMatch(
  id: 'food-chicken',
  name: 'Ayam goreng',
  kcal100g: 300,
  protein100g: 25,
  carb100g: 0,
  fat100g: 20,
  servings: [],
  source: FoodSource.tkpi,
);

AiCandidate riceCandidate({double portionG = 150}) => AiCandidate(
  name: 'nasi putih',
  portionG: portionG,
  confidence: 0.92,
  match: riceMatch,
);

AiCandidate chickenCandidate() => const AiCandidate(
  name: 'ayam goreng',
  portionG: 90,
  confidence: 0.78,
  match: chickenMatch,
);

const AiNutritionEstimate tempeEstimate = AiNutritionEstimate(
  kcal100g: 250,
  protein100g: 12,
  carb100g: 20,
  fat100g: 14,
);

AiCandidate unmatchedCandidate() =>
    const AiCandidate(name: 'sambal tempe', portionG: 40, confidence: 0.55);

AiCandidate estimatedCandidate({double portionG = 40}) => AiCandidate(
  name: 'sambal tempe',
  portionG: portionG,
  confidence: 0.55,
  estimate: tempeEstimate,
);

VisionEstimateSuccess sampleVisionSuccess({AiQuota? quota}) {
  return VisionEstimateSuccess(
    candidates: [riceCandidate(), chickenCandidate(), unmatchedCandidate()],
    quota: quota ?? const AiQuota(limit: 5, used: 1, remaining: 4),
  );
}

Uint8List makePng(int width, int height) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(190, 120, 60));
  return img.encodePng(image);
}

final Uint8List samplePhotoPng = makePng(1600, 1200);

class FakeFoodImagePicker implements FoodImagePicker {
  FakeFoodImagePicker({this.bytes});

  Uint8List? bytes;
  Object? error;
  final List<FoodImageSource> calls = [];

  @override
  Future<Uint8List?> pick(FoodImageSource source) async {
    calls.add(source);
    final failure = error;
    if (failure != null) throw failure;
    return bytes;
  }
}

class FakeVisionService implements VisionService {
  FakeVisionService({this.result, this.error});

  VisionEstimateResult? result;
  Object? error;
  Completer<VisionEstimateResult>? completer;
  final List<Uint8List> requests = [];

  @override
  Future<VisionEstimateResult> estimate({required Uint8List jpegBytes}) async {
    requests.add(jpegBytes);
    final pending = completer;
    if (pending != null) return pending.future;
    final failure = error;
    if (failure != null) throw failure;
    return result ?? const VisionEstimateSuccess(candidates: []);
  }
}

class AiPhotoHarness {
  AiPhotoHarness({
    this.userId = aiTestUserId,
    FakeVisionService? service,
    FakeFoodImagePicker? picker,
  }) : service = service ?? FakeVisionService(),
       picker = picker ?? FakeFoodImagePicker(bytes: samplePhotoPng) {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  }

  final String? userId;
  final FakeVisionService service;
  final FakeFoodImagePicker picker;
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
            key: Key('ai-photo-host'),
            body: Center(child: Text('Host')),
          ),
        ),
        GoRoute(
          path: '/catat/foto',
          builder: (context, state) {
            final params = state.uri.queryParameters;
            return AiPhotoPage(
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
        visionServiceProvider.overrideWithValue(service),
        foodImagePickerProvider.overrideWithValue(picker),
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

Future<void> openPhoto(
  WidgetTester tester,
  AiPhotoHarness harness, {
  String query = '',
}) async {
  await tester.pumpWidget(harness.build());
  await tester.pumpAndSettle();
  final router = harness._router!;
  unawaited(router.push('/catat/foto$query'));
  await tester.pumpAndSettle();
}

Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> pickPhotoAndAnalyze(
  WidgetTester tester, {
  bool gallery = false,
}) async {
  await tapAndSettle(
    tester,
    find.byKey(Key(gallery ? 'ai-photo-gallery' : 'ai-photo-camera')),
  );
  await tester.pumpAndSettle();
  await tapAndSettle(tester, find.byKey(const Key('ai-photo-analyze')));
  await tester.pumpAndSettle();
}

void useTallSurface(WidgetTester tester, {double height = 2600}) {
  tester.view.physicalSize = Size(800, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}
