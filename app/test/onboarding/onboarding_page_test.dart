import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalori/core/db/app_database.dart';
import 'package:kalori/core/db/db_providers.dart';
import 'package:kalori/core/db/enums.dart';
import 'package:kalori/core/nutrition/nutrition.dart';
import 'package:kalori/core/sync/sync_providers.dart';
import 'package:kalori/core/sync/sync_writer.dart';
import 'package:kalori/core/theme/app_theme.dart';
import 'package:kalori/core/ui/primary_button.dart';
import 'package:kalori/features/onboarding/onboarding_providers.dart';
import 'package:kalori/features/onboarding/presentation/onboarding_page.dart';
import 'package:material_ui/material_ui.dart';

const String _userId = '00000000-0000-4000-8000-000000000001';
final DateTime _fixedNow = DateTime(2026, 12, 15, 9, 30);

class _FailingWeightWriter extends SyncWriter {
  _FailingWeightWriter(super.db);

  @override
  Future<WeightLog> upsertWeight({
    required String userId,
    required DateTime loggedDate,
    required double weightKg,
  }) async {
    throw StateError('weight write failed');
  }
}

class _FailingProfileWriter extends SyncWriter {
  _FailingProfileWriter(super.db);

  @override
  Future<Profile> saveProfile(ProfilesCompanion profile) async {
    throw StateError('profile write failed');
  }
}

class _Harness {
  _Harness({
    this.userId = _userId,
    this.weightFails = false,
    this.profileFails = false,
  }) {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    if (profileFails) {
      writer = _FailingProfileWriter(db);
    } else if (weightFails) {
      writer = _FailingWeightWriter(db);
    }
  }

  final String? userId;
  final bool weightFails;
  final bool profileFails;
  late final AppDatabase db;
  SyncWriter? writer;
  int syncTriggers = 0;
  int completions = 0;

  Widget build() {
    return ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserIdProvider.overrideWithValue(userId),
        if (writer != null) syncWriterProvider.overrideWithValue(writer!),
        onboardingSyncTriggerProvider.overrideWithValue(() => syncTriggers++),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: OnboardingPage(
          clock: () => _fixedNow,
          onCompleted: () => completions++,
        ),
      ),
    );
  }

  Future<void> dispose() => db.close();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _fillToResult(
  WidgetTester tester, {
  String sex = 'female',
  String age = '28',
  String height = '160',
  String weight = '60',
  String activity = 'light',
  String goal = 'lose',
  String rate = '0.5',
}) async {
  await _tap(tester, find.byKey(Key('onboarding-sex-$sex')));
  await _tap(tester, find.byKey(const Key('onboarding-next')));

  await tester.enterText(find.byKey(const Key('onboarding-age')), age);
  await tester.pump();
  await _tap(tester, find.byKey(const Key('onboarding-next')));

  await tester.enterText(find.byKey(const Key('onboarding-height')), height);
  await tester.enterText(find.byKey(const Key('onboarding-weight')), weight);
  await tester.pump();
  await _tap(tester, find.byKey(const Key('onboarding-next')));

  await _tap(tester, find.byKey(Key('onboarding-activity-$activity')));
  await _tap(tester, find.byKey(const Key('onboarding-next')));

  await _tap(tester, find.byKey(Key('onboarding-goal-$goal')));
  if (goal != 'maintain') {
    await _tap(tester, find.byKey(Key('onboarding-rate-$rate')));
  }
  await _tap(tester, find.byKey(const Key('onboarding-next')));
}

Future<void> _acknowledge(WidgetTester tester) async {
  await _tap(tester, find.byKey(const Key('onboarding-disclaimer-checkbox')));
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets(
    'completes all 6 steps, saves profile and initial weight, then triggers sync',
    (tester) async {
      final harness = _Harness();
      addTearDown(harness.dispose);
      await tester.pumpWidget(harness.build());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('onboarding-page')), findsOneWidget);
      expect(find.text('Langkah 1 dari 6'), findsOneWidget);
      expect(find.byKey(const Key('onboarding-back')), findsNothing);
      expect(find.byKey(const Key('onboarding-next')), findsOneWidget);

      await _fillToResult(tester);

      final expected = calculateNutrition(
        const NutritionInput(
          sex: Sex.female,
          age: 28,
          heightCm: 160,
          weightKg: 60,
          activityLevel: ActivityLevel.light,
          goalType: GoalType.lose,
          goalRateKgWeek: 0.5,
        ),
      );

      expect(find.text('Langkah 6 dari 6'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('onboarding-result-kcal'))).data,
        '${formatThousandsForTest(expected.targetKcal)} kkal',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('onboarding-result-weekly'))).data,
        'turun 0,5 kg / minggu',
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('onboarding-result-protein')),
          matching: find.text('96 g'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('onboarding-result-carb')),
          matching: find.text('${expected.carbG} g'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('onboarding-result-fat')),
          matching: find.text('${expected.fatG} g'),
        ),
        findsOneWidget,
      );
      expect(find.text('Ini perkiraan, bukan nasihat medis.'), findsOneWidget);
      expect(find.byKey(const Key('onboarding-floor-warning')), findsNothing);

      // The finish button is disabled until the disclaimer is acknowledged.
      final finishFinder = find.byKey(const Key('onboarding-finish'));
      expect(tester.widget<PrimaryButton>(finishFinder).onPressed, isNull);
      expect(find.byKey(const Key('onboarding-ack-hint')), findsOneWidget);

      await tester.tap(finishFinder);
      await tester.pumpAndSettle();
      expect(await harness.db.profileDao.getProfile(_userId), isNull);
      expect(harness.completions, 0);

      await _acknowledge(tester);
      expect(find.byKey(const Key('onboarding-ack-hint')), findsNothing);
      expect(tester.widget<PrimaryButton>(finishFinder).onPressed, isNotNull);

      await _tap(tester, finishFinder);

      // Profile row.
      final profile = await harness.db.profileDao.getProfile(_userId);
      expect(profile, isNotNull);
      expect(profile!.sex, Sex.female);
      expect(profile.birthDate, '1998-12-15');
      expect(profile.heightCm, 160);
      expect(profile.activityLevel, ActivityLevel.light);
      expect(profile.goalType, GoalType.lose);
      expect(profile.goalRateKgWeek, 0.5);
      expect(profile.targetKcal, expected.targetKcal);
      expect(profile.proteinG, expected.proteinG);
      expect(profile.carbG, expected.carbG);
      expect(profile.fatG, expected.fatG);
      expect(profile.locale, 'id-ID');

      // Initial weight log for the same day.
      final weight = await harness.db.weightDao.weightForDate(
        _userId,
        _fixedNow,
      );
      expect(weight, isNotNull);
      expect(weight!.weightKg, 60);
      expect(weight.loggedDate, '2026-12-15');

      // Both writes went through the outbox.
      final outbox = await harness.db.select(harness.db.outbox).get();
      expect(outbox.map((row) => row.table_name).toSet(), {
        'profiles',
        'weight_logs',
      });

      expect(harness.completions, 1);
      expect(harness.syncTriggers, 1);
    },
  );

  testWidgets('shows the safety warning when the target is floor clamped', (
    tester,
  ) async {
    final harness = _Harness();
    addTearDown(harness.dispose);
    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    // Female 45 y, 150 cm, 45 kg, sedentary, lose 0.75 -> raw target 376.8,
    // clamped to 1200.
    await _fillToResult(
      tester,
      sex: 'female',
      age: '45',
      height: '150',
      weight: '45',
      activity: 'sedentary',
      goal: 'lose',
      rate: '0.75',
    );

    final warning = find.byKey(const Key('onboarding-floor-warning'));
    expect(warning, findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('onboarding-result-kcal'))).data,
      '1.200 kkal',
    );
    expect(
      find.descendant(of: warning, matching: find.textContaining('1.200 kkal')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: warning, matching: find.textContaining('perempuan')),
      findsOneWidget,
    );

    await _acknowledge(tester);
    await _tap(tester, find.byKey(const Key('onboarding-finish')));

    final profile = await harness.db.profileDao.getProfile(_userId);
    expect(profile, isNotNull);
    expect(profile!.targetKcal, 1200);
    expect(harness.completions, 1);
  });

  testWidgets(
    'maintain hides the rate options, accepts a comma decimal weight and saves a null rate',
    (tester) async {
      final harness = _Harness();
      addTearDown(harness.dispose);
      await tester.pumpWidget(harness.build());
      await tester.pumpAndSettle();

      await _tap(tester, find.byKey(const Key('onboarding-sex-female')));
      await _tap(tester, find.byKey(const Key('onboarding-next')));
      await tester.enterText(find.byKey(const Key('onboarding-age')), '28');
      await tester.pump();
      await _tap(tester, find.byKey(const Key('onboarding-next')));
      await tester.enterText(find.byKey(const Key('onboarding-height')), '160');
      await tester.enterText(find.byKey(const Key('onboarding-weight')), '60,5');
      await tester.pump();
      await _tap(tester, find.byKey(const Key('onboarding-next')));
      await _tap(tester, find.byKey(const Key('onboarding-activity-light')));
      await _tap(tester, find.byKey(const Key('onboarding-next')));

      // No rate options before a goal is chosen; lose shows them.
      expect(find.byKey(const Key('onboarding-rate-0.5')), findsNothing);
      await _tap(tester, find.byKey(const Key('onboarding-goal-lose')));
      expect(find.byKey(const Key('onboarding-rate-0.25')), findsOneWidget);
      expect(find.byKey(const Key('onboarding-rate-0.5')), findsOneWidget);
      expect(find.byKey(const Key('onboarding-rate-0.75')), findsOneWidget);

      await _tap(tester, find.byKey(const Key('onboarding-goal-maintain')));
      expect(find.byKey(const Key('onboarding-rate-0.25')), findsNothing);
      expect(find.byKey(const Key('onboarding-rate-0.5')), findsNothing);
      expect(find.byKey(const Key('onboarding-rate-0.75')), findsNothing);

      await _tap(tester, find.byKey(const Key('onboarding-next')));
      expect(
        tester.widget<Text>(find.byKey(const Key('onboarding-result-weekly'))).data,
        'menjaga berat badan',
      );

      final expected = calculateNutrition(
        const NutritionInput(
          sex: Sex.female,
          age: 28,
          heightCm: 160,
          weightKg: 60.5,
          activityLevel: ActivityLevel.light,
          goalType: GoalType.maintain,
        ),
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('onboarding-result-kcal'))).data,
        '${formatThousandsForTest(expected.targetKcal)} kkal',
      );

      await _acknowledge(tester);
      await _tap(tester, find.byKey(const Key('onboarding-finish')));

      final profile = await harness.db.profileDao.getProfile(_userId);
      expect(profile, isNotNull);
      expect(profile!.goalType, GoalType.maintain);
      expect(profile.goalRateKgWeek, isNull);
      expect(profile.targetKcal, expected.targetKcal);
      expect(profile.proteinG, expected.proteinG);

      final weight = await harness.db.weightDao.weightForDate(
        _userId,
        _fixedNow,
      );
      expect(weight!.weightKg, 60.5);
      expect(harness.completions, 1);
    },
  );

  testWidgets('validates each step inline and stays on the current step', (
    tester,
  ) async {
    final harness = _Harness();
    addTearDown(harness.dispose);
    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    // Step 1: sex.
    await _tap(tester, find.byKey(const Key('onboarding-next')));
    expect(find.text('Pilih jenis kelamin dulu.'), findsOneWidget);
    expect(find.text('Langkah 1 dari 6'), findsOneWidget);

    await _tap(tester, find.byKey(const Key('onboarding-sex-male')));
    expect(find.text('Pilih jenis kelamin dulu.'), findsNothing);
    await _tap(tester, find.byKey(const Key('onboarding-next')));
    expect(find.text('Langkah 2 dari 6'), findsOneWidget);
    expect(find.byKey(const Key('onboarding-back')), findsOneWidget);

    // Step 2: age.
    await tester.enterText(find.byKey(const Key('onboarding-age')), '12');
    await _tap(tester, find.byKey(const Key('onboarding-next')));
    expect(find.text('Umur harus antara 13 dan 100 tahun.'), findsOneWidget);
    expect(find.text('Langkah 2 dari 6'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('onboarding-age')), '101');
    await _tap(tester, find.byKey(const Key('onboarding-next')));
    expect(find.text('Umur harus antara 13 dan 100 tahun.'), findsOneWidget);
    expect(find.text('Langkah 2 dari 6'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('onboarding-age')), '28');
    await _tap(tester, find.byKey(const Key('onboarding-next')));
    expect(find.text('Langkah 3 dari 6'), findsOneWidget);

    // Step 3: height & weight.
    await tester.enterText(find.byKey(const Key('onboarding-height')), '90');
    await tester.enterText(find.byKey(const Key('onboarding-weight')), '500');
    await _tap(tester, find.byKey(const Key('onboarding-next')));
    expect(find.text('Tinggi harus antara 100 dan 250 cm.'), findsOneWidget);
    expect(find.text('Berat harus antara 20 dan 400 kg.'), findsOneWidget);
    expect(find.text('Langkah 3 dari 6'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('onboarding-height')), '175');
    await tester.enterText(find.byKey(const Key('onboarding-weight')), '75');
    await _tap(tester, find.byKey(const Key('onboarding-next')));
    expect(find.text('Langkah 4 dari 6'), findsOneWidget);

    // Step 4: activity.
    await _tap(tester, find.byKey(const Key('onboarding-next')));
    expect(find.text('Pilih level aktivitas dulu.'), findsOneWidget);
    expect(find.text('Langkah 4 dari 6'), findsOneWidget);

    await _tap(tester, find.byKey(const Key('onboarding-activity-moderate')));
    await _tap(tester, find.byKey(const Key('onboarding-next')));
    expect(find.text('Langkah 5 dari 6'), findsOneWidget);

    // Step 5: goal.
    await _tap(tester, find.byKey(const Key('onboarding-next')));
    expect(find.text('Pilih tujuan dulu.'), findsOneWidget);
    expect(find.text('Langkah 5 dari 6'), findsOneWidget);

    await _tap(tester, find.byKey(const Key('onboarding-goal-lose')));
    await _tap(tester, find.byKey(const Key('onboarding-next')));
    expect(find.text('Langkah 6 dari 6'), findsOneWidget);

    // Nothing was saved while only validating.
    expect(await harness.db.profileDao.getProfile(_userId), isNull);
    expect(harness.completions, 0);
  });

  testWidgets('back navigation keeps answers and recomputes the result', (
    tester,
  ) async {
    final harness = _Harness();
    addTearDown(harness.dispose);
    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    await _fillToResult(tester, goal: 'lose', rate: '0.5');
    final loseResult = calculateNutrition(
      const NutritionInput(
        sex: Sex.female,
        age: 28,
        heightCm: 160,
        weightKg: 60,
        activityLevel: ActivityLevel.light,
        goalType: GoalType.lose,
        goalRateKgWeek: 0.5,
      ),
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('onboarding-result-kcal'))).data,
      '${formatThousandsForTest(loseResult.targetKcal)} kkal',
    );

    // Acknowledge, then go back: the acknowledgement must be reset.
    await _acknowledge(tester);
    expect(
      tester.widget<PrimaryButton>(find.byKey(const Key('onboarding-finish'))).onPressed,
      isNotNull,
    );

    await _tap(tester, find.byKey(const Key('onboarding-back')));
    expect(find.text('Langkah 5 dari 6'), findsOneWidget);

    // Gain only offers 0.25 and 0.5; 0.75 is hidden.
    await _tap(tester, find.byKey(const Key('onboarding-goal-gain')));
    expect(find.byKey(const Key('onboarding-rate-0.25')), findsOneWidget);
    expect(find.byKey(const Key('onboarding-rate-0.5')), findsOneWidget);
    expect(find.byKey(const Key('onboarding-rate-0.75')), findsNothing);

    await _tap(tester, find.byKey(const Key('onboarding-rate-0.5')));
    await _tap(tester, find.byKey(const Key('onboarding-next')));
    expect(find.text('Langkah 6 dari 6'), findsOneWidget);

    final gainResult = calculateNutrition(
      const NutritionInput(
        sex: Sex.female,
        age: 28,
        heightCm: 160,
        weightKg: 60,
        activityLevel: ActivityLevel.light,
        goalType: GoalType.gain,
        goalRateKgWeek: 0.5,
      ),
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('onboarding-result-kcal'))).data,
      '${formatThousandsForTest(gainResult.targetKcal)} kkal',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('onboarding-result-weekly'))).data,
      'naik 0,5 kg / minggu',
    );
    expect(
      tester.widget<PrimaryButton>(find.byKey(const Key('onboarding-finish'))).onPressed,
      isNull,
    );
  });

  testWidgets(
    'keeps the profile when the initial weight log fails and shows a snackbar',
    (tester) async {
      final harness = _Harness(weightFails: true);
      addTearDown(harness.dispose);
      await tester.pumpWidget(harness.build());
      await tester.pumpAndSettle();

      await _fillToResult(tester);
      await _acknowledge(tester);
      await _tap(tester, find.byKey(const Key('onboarding-finish')));

      expect(await harness.db.profileDao.getProfile(_userId), isNotNull);
      expect(
        await harness.db.weightDao.weightForDate(_userId, _fixedNow),
        isNull,
      );
      expect(
        find.textContaining('Profil tersimpan, tetapi berat awal belum tercatat'),
        findsOneWidget,
      );
      expect(harness.completions, 1);
      expect(harness.syncTriggers, 1);
    },
  );

  testWidgets('shows a save error and re-enables the button when profile save fails', (
    tester,
  ) async {
    final harness = _Harness(profileFails: true);
    addTearDown(harness.dispose);
    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    await _fillToResult(tester);
    await _acknowledge(tester);
    await _tap(tester, find.byKey(const Key('onboarding-finish')));

    expect(find.text('Gagal menyimpan profil. Coba lagi.'), findsOneWidget);
    expect(find.byKey(const Key('onboarding-page')), findsOneWidget);
    expect(await harness.db.profileDao.getProfile(_userId), isNull);
    expect(harness.completions, 0);
    expect(harness.syncTriggers, 0);
    expect(
      tester.widget<PrimaryButton>(find.byKey(const Key('onboarding-finish'))).onPressed,
      isNotNull,
    );
  });

  testWidgets('works on a narrow mobile viewport without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final harness = _Harness();
    addTearDown(harness.dispose);
    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    // The longest content is the result step with the safety note.
    await _fillToResult(
      tester,
      sex: 'female',
      age: '45',
      height: '150',
      weight: '45',
      activity: 'sedentary',
      goal: 'lose',
      rate: '0.75',
    );
    expect(find.byKey(const Key('onboarding-floor-warning')), findsOneWidget);

    await _acknowledge(tester);
    await _tap(tester, find.byKey(const Key('onboarding-finish')));

    expect(harness.completions, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows a graceful empty state without a session', (tester) async {
    final harness = _Harness(userId: null);
    addTearDown(harness.dispose);
    await tester.pumpWidget(harness.build());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('onboarding-page')), findsOneWidget);
    expect(find.text('Sesi berakhir'), findsOneWidget);
    expect(find.byKey(const Key('onboarding-next')), findsNothing);
  });
}

/// Minimal `id-ID` thousands formatter for test expectations (mirrors
/// `NumberFormat.decimalPattern('id_ID')` without importing intl here).
String formatThousandsForTest(int value) {
  final digits = value.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return buffer.toString();
}
