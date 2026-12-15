import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/db_dates.dart';
import '../../../core/db/enums.dart';
import '../../../core/nutrition/nutrition.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/primary_button.dart';
import '../../foods/food_providers.dart';
import '../onboarding_providers.dart';
import 'onboarding_copy.dart';

/// Steps of the 6-step onboarding wizard (`prd.md` §7.1).
enum _Step { sex, age, body, activity, goal, result }

/// Onboarding wizard: collects sex, age, height/weight, activity level and
/// goal, shows the calculated target and saves the profile plus the initial
/// weight log.
///
/// Behaviour:
/// * The wizard only saves after the disclaimer checkbox on the result step is
///   ticked (FR-63).
/// * The profile is saved through [SyncWriter.saveProfile] and the initial
///   weight log through [SyncWriter.upsertWeight] as two separate
///   transactions. If the weight write fails the profile stays saved and a
///   non-blocking snackbar tells the user.
/// * After a successful save the profile provider is refreshed so the router
///   guard redirects from `/onboarding` to `/`; [onCompleted] is an optional
///   test seam that replaces the navigation call.
class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({
    super.key,
    this.onCompleted,
    this.onCancelled,
    this.clock,
    this.editing = false,
    this.initialProfile,
    this.initialWeightKg,
  });

  /// Called instead of navigating to `/` after a successful save. Used by
  /// widget tests that host the page outside the app router.
  final VoidCallback? onCompleted;

  /// Called instead of popping when the user cancels profile editing in edit
  /// mode. Used by widget tests that host the page outside the app router.
  final VoidCallback? onCancelled;

  /// Injectable clock for deterministic tests; defaults to [DateTime.now].
  final DateTime Function()? clock;

  /// Profile edit mode (FR-04): prefills the wizard from [initialProfile] and
  /// [initialWeightKg], saves only the profile (no new weight log) and returns
  /// to the previous screen instead of navigating to `/`.
  final bool editing;

  /// Existing profile to prefill in edit mode.
  final Profile? initialProfile;

  /// Current body weight used for the calculation in edit mode. Defaults to
  /// 60 kg when the user has no weight log yet.
  final double? initialWeightKg;

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  static const int _stepCount = 6;

  final TextEditingController _ageController = TextEditingController();
  final TextEditingController _heightController = TextEditingController();
  final TextEditingController _weightController = TextEditingController();

  int _stepIndex = 0;
  Sex? _sex;
  ActivityLevel? _activity;
  GoalType? _goal;
  double? _rateKgWeek;

  String? _selectionError;
  String? _ageError;
  String? _heightError;
  String? _weightError;
  String? _saveError;

  NutritionResult? _result;
  bool _acknowledged = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final profile = widget.initialProfile;
    if (profile == null) return;

    _sex = profile.sex;
    _activity = profile.activityLevel;
    _goal = profile.goalType;
    _rateKgWeek = profile.goalType == GoalType.maintain
        ? null
        : profile.goalRateKgWeek;
    if (_rateKgWeek != null) {
      final options = rateOptionsFor(profile.goalType);
      if (options.isNotEmpty &&
          !options.any((option) => (option - _rateKgWeek!).abs() < 1e-9)) {
        _rateKgWeek = options.first;
      }
    }

    final now = (widget.clock ?? DateTime.now)();
    try {
      final birthDate = parseDayKey(profile.birthDate);
      _ageController.text = ageFromBirthDate(birthDate, today: now).toString();
    } on FormatException {
      _ageController.text = '';
    }
    _heightController.text = profile.heightCm.toString();
    _weightController.text = formatDecimalId(widget.initialWeightKg ?? 60);
  }

  @override
  void dispose() {
    _ageController.dispose();
    _heightController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  _Step get _step => _Step.values[_stepIndex];

  // ---------------------------------------------------------------------------
  // Input parsing and validation
  // ---------------------------------------------------------------------------

  double? _parseWeight(String raw) {
    final normalized = raw.trim().replaceAll(',', '.');
    if (normalized.isEmpty) return null;
    final value = double.tryParse(normalized);
    if (value == null || !value.isFinite) return null;
    return value;
  }

  bool _validateCurrentStep() {
    switch (_step) {
      case _Step.sex:
        if (_sex == null) {
          setState(() => _selectionError = 'Pilih jenis kelamin dulu.');
          return false;
        }
        setState(() => _selectionError = null);
        return true;

      case _Step.age:
        final raw = _ageController.text.trim();
        final age = int.tryParse(raw);
        final String? error;
        if (raw.isEmpty) {
          error = 'Umur wajib diisi.';
        } else if (age == null ||
            age < NutritionBounds.minAge ||
            age > NutritionBounds.maxAge) {
          error =
              'Umur harus antara ${NutritionBounds.minAge} dan '
              '${NutritionBounds.maxAge} tahun.';
        } else {
          error = null;
        }
        setState(() => _ageError = error);
        return error == null;

      case _Step.body:
        final heightRaw = _heightController.text.trim();
        final height = int.tryParse(heightRaw);
        final weight = _parseWeight(_weightController.text);

        final String? heightError;
        if (heightRaw.isEmpty) {
          heightError = 'Tinggi wajib diisi.';
        } else if (height == null ||
            height < NutritionBounds.minHeightCm ||
            height > NutritionBounds.maxHeightCm) {
          heightError =
              'Tinggi harus antara ${NutritionBounds.minHeightCm} '
              'dan ${NutritionBounds.maxHeightCm} cm.';
        } else {
          heightError = null;
        }

        final String? weightError;
        if (_weightController.text.trim().isEmpty) {
          weightError = 'Berat wajib diisi.';
        } else if (weight == null ||
            weight < NutritionBounds.minWeightKg ||
            weight > NutritionBounds.maxWeightKg) {
          weightError =
              'Berat harus antara '
              '${NutritionBounds.minWeightKg.toStringAsFixed(0)} dan '
              '${NutritionBounds.maxWeightKg.toStringAsFixed(0)} kg.';
        } else {
          weightError = null;
        }

        setState(() {
          _heightError = heightError;
          _weightError = weightError;
        });
        return heightError == null && weightError == null;

      case _Step.activity:
        if (_activity == null) {
          setState(() => _selectionError = 'Pilih level aktivitas dulu.');
          return false;
        }
        setState(() => _selectionError = null);
        return true;

      case _Step.goal:
        if (_goal == null) {
          setState(() => _selectionError = 'Pilih tujuan dulu.');
          return false;
        }
        if (_goal != GoalType.maintain && _rateKgWeek == null) {
          setState(() => _selectionError = 'Pilih kecepatan dulu.');
          return false;
        }
        setState(() => _selectionError = null);
        return true;

      case _Step.result:
        return true;
    }
  }

  NutritionResult? _computeResult() {
    final sex = _sex;
    final activity = _activity;
    final goal = _goal;
    final age = int.tryParse(_ageController.text.trim());
    final height = int.tryParse(_heightController.text.trim());
    final weight = _parseWeight(_weightController.text);
    if (sex == null ||
        activity == null ||
        goal == null ||
        age == null ||
        height == null ||
        weight == null) {
      return null;
    }
    try {
      return calculateNutrition(
        NutritionInput(
          sex: sex,
          age: age,
          heightCm: height,
          weightKg: weight,
          activityLevel: activity,
          goalType: goal,
          goalRateKgWeek: goal == GoalType.maintain ? null : _rateKgWeek,
        ),
      );
    } on ArgumentError {
      return null;
    }
  }

  // ---------------------------------------------------------------------------
  // Navigation between steps
  // ---------------------------------------------------------------------------

  void _goNext() {
    if (_saving) return;
    if (!_validateCurrentStep()) return;

    if (_step == _Step.goal) {
      final result = _computeResult();
      if (result == null) {
        setState(
          () => _selectionError =
              'Data belum lengkap. Periksa kembali jawabanmu.',
        );
        return;
      }
      setState(() {
        _result = result;
        _acknowledged = false;
        _saveError = null;
        _stepIndex++;
      });
      return;
    }

    setState(() => _stepIndex++);
  }

  void _goBack() {
    if (_saving || _stepIndex == 0) return;
    setState(() {
      _stepIndex--;
      _selectionError = null;
      _acknowledged = false;
      _saveError = null;
    });
  }

  void _cancelEdit() {
    if (_saving) return;
    _leaveEdit();
  }

  void _leaveEdit() {
    final onCancelled = widget.onCancelled;
    if (onCancelled != null) {
      onCancelled();
      return;
    }
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go('/akun');
      }
      return;
    }
    Navigator.of(context).maybePop();
  }

  void _selectSex(Sex sex) {
    if (_saving) return;
    setState(() {
      _sex = sex;
      _selectionError = null;
    });
  }

  void _selectActivity(ActivityLevel level) {
    if (_saving) return;
    setState(() {
      _activity = level;
      _selectionError = null;
    });
  }

  void _selectGoal(GoalType goal) {
    if (_saving) return;
    setState(() {
      _goal = goal;
      _selectionError = null;
      _rateKgWeek = switch (goal) {
        GoalType.lose => 0.5,
        GoalType.gain => 0.25,
        GoalType.maintain => null,
      };
    });
  }

  void _selectRate(double rate) {
    if (_saving) return;
    setState(() {
      _rateKgWeek = rate;
      _selectionError = null;
    });
  }

  // ---------------------------------------------------------------------------
  // Saving
  // ---------------------------------------------------------------------------

  Future<void> _finish() async {
    if (_saving || !_acknowledged) return;

    final result = _result;
    final userId = ref.read(currentUserIdProvider);
    final sex = _sex;
    final activity = _activity;
    final goal = _goal;
    final age = int.tryParse(_ageController.text.trim());
    final height = int.tryParse(_heightController.text.trim());
    final weight = _parseWeight(_weightController.text);

    if (result == null ||
        userId == null ||
        sex == null ||
        activity == null ||
        goal == null ||
        age == null ||
        height == null ||
        weight == null) {
      setState(
        () => _saveError = 'Data belum lengkap. Periksa kembali jawabanmu.',
      );
      return;
    }

    setState(() {
      _saving = true;
      _saveError = null;
    });

    final now = (widget.clock ?? DateTime.now)();
    final writer = ref.read(syncWriterProvider);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final initialProfile = widget.initialProfile;
    var weightFailed = false;

    final ProfilesCompanion companion;
    if (widget.editing && initialProfile != null) {
      // Edit mode keeps the original creation timestamp and locale, and only
      // touches the profile row (no new weight log).
      companion = ProfilesCompanion(
        id: Value(userId),
        sex: Value(sex),
        birthDate: Value(dayKey(approximateBirthDate(age, now: now))),
        heightCm: Value(height),
        activityLevel: Value(activity),
        goalType: Value(goal),
        goalRateKgWeek: Value<double?>(
          goal == GoalType.maintain ? null : _rateKgWeek,
        ),
        targetKcal: Value(result.targetKcal),
        proteinG: Value(result.proteinG),
        carbG: Value(result.carbG),
        fatG: Value(result.fatG),
        locale: Value(initialProfile.locale),
        createdAt: Value(initialProfile.createdAt),
      );
    } else {
      companion = ProfilesCompanion.insert(
        id: userId,
        sex: sex,
        birthDate: dayKey(approximateBirthDate(age, now: now)),
        heightCm: height,
        activityLevel: activity,
        goalType: goal,
        goalRateKgWeek: Value<double?>(
          goal == GoalType.maintain ? null : _rateKgWeek,
        ),
        targetKcal: result.targetKcal,
        proteinG: result.proteinG,
        carbG: result.carbG,
        fatG: result.fatG,
        locale: const Value('id-ID'),
      );
    }

    try {
      await writer.saveProfile(companion);
    } catch (error) {
      debugPrint('Onboarding: profile save failed: $error');
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = 'Gagal menyimpan profil. Coba lagi.';
        });
      }
      return;
    }

    // Second, independent transaction: the initial weight log (new users
    // only). A failure here must not undo or block the saved profile.
    if (!widget.editing) {
      try {
        await writer.upsertWeight(
          userId: userId,
          loggedDate: now,
          weightKg: weight,
        );
      } catch (error) {
        weightFailed = true;
        debugPrint('Onboarding: initial weight log failed: $error');
      }
    }

    if (weightFailed) {
      // Non-blocking notice; the profile is already saved. Shown on the root
      // messenger before navigating so it stays visible on the next screen.
      messenger?.showSnackBar(
        const SnackBar(
          content: Text(
            'Profil tersimpan, tetapi berat awal belum tercatat. '
            'Kamu bisa mencatatnya di menu Berat.',
          ),
        ),
      );
    }

    // Publish the saved profile so the router guard can leave `/onboarding`.
    try {
      await refreshProfile(ref);
    } catch (error) {
      debugPrint('Onboarding: profile refresh failed: $error');
    }

    // Fire-and-forget: the network must never block navigation.
    try {
      if (widget.editing) {
        ref.read(postWriteSyncTriggerProvider)();
      } else {
        ref.read(onboardingSyncTriggerProvider)();
      }
    } catch (error) {
      debugPrint('Onboarding: sync trigger failed: $error');
    }

    if (!mounted) return;

    final onCompleted = widget.onCompleted;
    if (onCompleted != null) {
      onCompleted();
      return;
    }
    if (widget.editing) {
      _leaveEdit();
      return;
    }
    GoRouter.maybeOf(context)?.go('/');
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) {
      return Scaffold(
        key: const Key('onboarding-page'),
        body: const SafeArea(
          child: EmptyState(
            icon: Icons.lock_outline,
            title: 'Sesi berakhir',
            message: 'Silakan masuk lagi untuk melanjutkan pengaturan profil.',
          ),
        ),
      );
    }

    final palette = context.palette;
    final width = MediaQuery.sizeOf(context).width;
    final horizontalPadding = width >= 600 ? AppSpacing.xl : AppSpacing.lg;

    return Scaffold(
      key: const Key('onboarding-page'),
      backgroundColor: palette.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SizedBox(
              width: double.infinity,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPadding,
                  vertical: AppSpacing.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildHeader(context),
                    const SizedBox(height: AppSpacing.sm),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      child: LinearProgressIndicator(
                        value: (_stepIndex + 1) / _stepCount,
                        minHeight: 8,
                        backgroundColor: palette.outline,
                        color: palette.primary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    Expanded(
                      child: SingleChildScrollView(
                        key: const Key('onboarding-scroll'),
                        padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                        child: _buildStepContent(context),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    _buildBottomAction(context),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final palette = context.palette;
    final stepLabel = Text(
      'Langkah ${_stepIndex + 1} dari $_stepCount',
      key: const Key('onboarding-step-label'),
      style: AppTypography.sectionLabelStyle(palette.textSecondary),
    );

    if (!widget.editing) {
      return SizedBox(height: 40, child: Row(children: [stepLabel]));
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          IconButton(
            key: const Key('edit-profile-cancel'),
            tooltip: 'Batal',
            onPressed: _saving ? null : _cancelEdit,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            icon: const Icon(Icons.close_rounded),
            color: palette.textPrimary,
          ),
          const SizedBox(width: AppSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Ubah profil',
                  key: const Key('edit-profile-title'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.h1Style(palette.textPrimary),
                ),
                const SizedBox(height: 2),
                stepLabel,
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepContent(BuildContext context) {
    switch (_step) {
      case _Step.sex:
        return _buildSexStep(context);
      case _Step.age:
        return _buildAgeStep(context);
      case _Step.body:
        return _buildBodyStep(context);
      case _Step.activity:
        return _buildActivityStep(context);
      case _Step.goal:
        return _buildGoalStep(context);
      case _Step.result:
        return _buildResultStep(context);
    }
  }

  Widget _buildBackButton(BuildContext context) {
    return Tooltip(
      message: 'Kembali',
      child: OutlinedButton(
        key: const Key('onboarding-back'),
        onPressed: _saving ? null : _goBack,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: EdgeInsets.zero,
        ),
        child: const Icon(Icons.arrow_back_rounded, size: 20),
      ),
    );
  }

  Widget _buildBottomAction(BuildContext context) {
    if (_step == _Step.result) {
      final palette = context.palette;
      final textTheme = Theme.of(context).textTheme;
      final enabled = _acknowledged && !_saving;

      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!_acknowledged)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Text(
                'Centang pernyataan di atas untuk melanjutkan.',
                key: const Key('onboarding-ack-hint'),
                textAlign: TextAlign.center,
                style: textTheme.bodySmall?.copyWith(
                  color: palette.textSecondary,
                ),
              ),
            ),
          Row(
            children: [
              if (_stepIndex > 0) ...[
                _buildBackButton(context),
                const SizedBox(width: AppSpacing.md),
              ],
              Expanded(
                child: PrimaryButton(
                  key: const Key('onboarding-finish'),
                  label: _saving
                      ? 'Menyimpan…'
                      : widget.editing
                      ? 'Simpan perubahan'
                      : 'Mulai mencatat',
                  icon: _saving ? null : Icons.check,
                  onPressed: enabled ? () => unawaited(_finish()) : null,
                ),
              ),
            ],
          ),
        ],
      );
    }

    final isLastInputStep = _stepIndex == _Step.values.length - 2;
    return Row(
      children: [
        if (_stepIndex > 0) ...[
          _buildBackButton(context),
          const SizedBox(width: AppSpacing.md),
        ],
        Expanded(
          child: PrimaryButton(
            key: const Key('onboarding-next'),
            label: isLastInputStep ? 'Lihat hasil' : 'Lanjut',
            onPressed: _saving ? null : _goNext,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Step widgets
  // ---------------------------------------------------------------------------

  Widget _buildStepHeading(
    BuildContext context, {
    required String title,
    required String subtitle,
  }) {
    final palette = context.palette;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppTypography.h1Style(palette.textPrimary)),
          const SizedBox(height: AppSpacing.sm),
          Text(
            subtitle,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 15,
              height: 22 / 15,
              fontWeight: FontWeight.w500,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _fuelFieldDecoration(
    BuildContext context, {
    required String label,
    required String hint,
    required String suffix,
    String? errorText,
  }) {
    final palette = context.palette;
    final labelStyle = TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: 14,
      height: 18 / 14,
      fontWeight: FontWeight.w600,
      color: palette.textSecondary,
    );
    final focusedLabelStyle = labelStyle.copyWith(color: palette.textPrimary);
    InputBorder border(Color color, [double width = 2]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: color, width: width),
    );
    return InputDecoration(
      labelText: label,
      hintText: hint,
      suffixText: suffix,
      errorText: errorText,
      filled: true,
      fillColor: palette.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      labelStyle: labelStyle,
      floatingLabelStyle: focusedLabelStyle,
      hintStyle: labelStyle.copyWith(fontWeight: FontWeight.w500),
      suffixStyle: labelStyle,
      errorStyle: TextStyle(
        fontFamily: AppTypography.fontFamily,
        fontSize: 12,
        height: 16 / 12,
        fontWeight: FontWeight.w600,
        color: palette.danger,
      ),
      border: border(palette.textPrimary),
      enabledBorder: border(palette.textPrimary),
      focusedBorder: border(palette.textPrimary, 2.5),
      disabledBorder: border(palette.outline),
      errorBorder: border(palette.danger),
      focusedErrorBorder: border(palette.danger, 2.5),
    );
  }

  TextStyle _fuelFieldTextStyle(BuildContext context) {
    final palette = context.palette;
    return TextStyle(
      fontFamily: AppTypography.displayFontFamily,
      fontSize: 18,
      height: 24 / 18,
      fontWeight: FontWeight.w700,
      color: palette.textPrimary,
      fontFeatures: AppTypography.tabularFigures,
    );
  }

  Widget _buildSexStep(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildStepHeading(
          context,
          title: 'Tentang kamu',
          subtitle:
              'Kami pakai data ini untuk menghitung perkiraan kebutuhan '
              'kalori harianmu.',
        ),
        Text(
          'Jenis kelamin',
          style: AppTypography.sectionLabelStyle(palette.textSecondary),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: _ChoiceCard(
                key: const Key('onboarding-sex-male'),
                icon: Icons.male,
                title: sexLabel(Sex.male),
                selected: _sex == Sex.male,
                onTap: () => _selectSex(Sex.male),
                enabled: !_saving,
                center: true,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: _ChoiceCard(
                key: const Key('onboarding-sex-female'),
                icon: Icons.female,
                title: sexLabel(Sex.female),
                selected: _sex == Sex.female,
                onTap: () => _selectSex(Sex.female),
                enabled: !_saving,
                center: true,
              ),
            ),
          ],
        ),
        if (_selectionError != null) _InlineError(_selectionError!),
        const SizedBox(height: AppSpacing.md),
        Text(
          'Perhitungan batas aman kalori mengikuti jenis kelamin yang kamu '
          'pilih.',
          style: textTheme.bodySmall?.copyWith(color: palette.textSecondary),
        ),
      ],
    );
  }

  Widget _buildAgeStep(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildStepHeading(
          context,
          title: 'Berapa umurmu?',
          subtitle: 'Umur membantu kami memperkirakan metabolisme tubuhmu.',
        ),
        TextField(
          key: const Key('onboarding-age'),
          controller: _ageController,
          enabled: !_saving,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: _fuelFieldTextStyle(context),
          cursorColor: palette.textPrimary,
          cursorWidth: 1.8,
          decoration: _fuelFieldDecoration(
            context,
            label: 'Umur',
            hint: 'contoh: 28',
            suffix: 'tahun',
            errorText: _ageError,
          ),
          onChanged: (_) {
            if (_ageError != null) setState(() => _ageError = null);
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Masukkan angka ${NutritionBounds.minAge} sampai '
          '${NutritionBounds.maxAge}.',
          style: textTheme.bodySmall?.copyWith(color: palette.textSecondary),
        ),
      ],
    );
  }

  Widget _buildBodyStep(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildStepHeading(
          context,
          title: 'Tinggi dan beratmu',
          subtitle:
              'Dipakai untuk menghitung kebutuhan energi dan protein harian.',
        ),
        TextField(
          key: const Key('onboarding-height'),
          controller: _heightController,
          enabled: !_saving,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: _fuelFieldTextStyle(context),
          cursorColor: palette.textPrimary,
          cursorWidth: 1.8,
          decoration: _fuelFieldDecoration(
            context,
            label: 'Tinggi badan',
            hint: 'contoh: 165',
            suffix: 'cm',
            errorText: _heightError,
          ),
          onChanged: (_) {
            if (_heightError != null) setState(() => _heightError = null);
          },
        ),
        const SizedBox(height: AppSpacing.lg),
        TextField(
          key: const Key('onboarding-weight'),
          controller: _weightController,
          enabled: !_saving,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: TextInputAction.done,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          ],
          style: _fuelFieldTextStyle(context),
          cursorColor: palette.textPrimary,
          cursorWidth: 1.8,
          decoration: _fuelFieldDecoration(
            context,
            label: 'Berat badan',
            hint: 'contoh: 60',
            suffix: 'kg',
            errorText: _weightError,
          ),
          onChanged: (_) {
            if (_weightError != null) setState(() => _weightError = null);
          },
        ),
      ],
    );
  }

  Widget _buildActivityStep(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildStepHeading(
          context,
          title: 'Seberapa aktif kamu?',
          subtitle:
              'Pilih yang paling mendekati aktivitasmu seminggu terakhir.',
        ),
        for (final level in ActivityLevel.values) ...[
          _ChoiceCard(
            key: Key('onboarding-activity-${level.name}'),
            icon: _activityIcon(level),
            title: activityLabel(level),
            description: activityDescription(level),
            selected: _activity == level,
            onTap: () => _selectActivity(level),
            enabled: !_saving,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (_selectionError != null) _InlineError(_selectionError!),
      ],
    );
  }

  Widget _buildGoalStep(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final palette = context.palette;
    final goal = _goal;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildStepHeading(
          context,
          title: 'Apa tujuanmu?',
          subtitle: 'Kamu bisa mengubah target nanti di halaman Akun.',
        ),
        for (final option in GoalType.values) ...[
          _ChoiceCard(
            key: Key('onboarding-goal-${option.name}'),
            icon: _goalIcon(option),
            title: goalLabel(option),
            description: goalDescription(option),
            selected: _goal == option,
            onTap: () => _selectGoal(option),
            enabled: !_saving,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (goal != null && goal != GoalType.maintain) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Kecepatan',
            style: AppTypography.sectionLabelStyle(palette.textSecondary),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Pilih perubahan berat yang realistis untukmu.',
            style: textTheme.bodySmall?.copyWith(color: palette.textSecondary),
          ),
          const SizedBox(height: AppSpacing.md),
          for (final rate in rateOptionsFor(goal)) ...[
            _ChoiceCard(
              key: Key('onboarding-rate-$rate'),
              title: formatWeeklyRate(rate),
              description: rateDescription(goal, rate),
              selected: _rateKgWeek == rate,
              onTap: () => _selectRate(rate),
              enabled: !_saving,
            ),
            const SizedBox(height: AppSpacing.md),
          ],
        ],
        if (_selectionError != null) _InlineError(_selectionError!),
      ],
    );
  }

  Widget _buildResultStep(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final result = _result;
    final goal = _goal;
    final sex = _sex;

    if (result == null || goal == null || sex == null) {
      return const Padding(
        padding: EdgeInsets.all(AppSpacing.xl),
        child: Text('Data belum lengkap. Kembali dan periksa jawabanmu.'),
      );
    }

    final heroStyle = AppTypography.heroStyle(palette.textPrimary)
        .copyWith(fontSize: 56, height: 60 / 56);
    final currentWeight =
        _parseWeight(_weightController.text) ?? widget.initialWeightKg ?? 60;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildStepHeading(
          context,
          title: widget.editing ? 'Target harian barumu' : 'Target harianmu',
          subtitle: widget.editing
              ? 'Dihitung ulang dari data yang baru saja kamu ubah.'
              : 'Dihitung dari data yang baru saja kamu isi.',
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                formatKcal(result.targetKcal),
                key: const Key('onboarding-result-kcal'),
                style: heroStyle,
              ),
              const SizedBox(width: 8),
              Text(
                '/ hari',
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 15,
                  height: 20 / 15,
                  fontWeight: FontWeight.w600,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          weeklyGoalText(goal, _rateKgWeek),
          key: const Key('onboarding-result-weekly'),
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: 15,
            height: 20 / 15,
            fontWeight: FontWeight.w700,
            color: palette.primaryText,
          ),
        ),
        if (widget.editing) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Dihitung dengan berat terakhirmu '
            '${formatWeightKg(currentWeight)}. Berat badan tidak diubah '
            'dari sini.',
            key: const Key('edit-profile-weight-note'),
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 13,
              height: 18 / 13,
              fontWeight: FontWeight.w500,
              color: palette.textSecondary,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.xl),
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.outline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'MAKRO HARIAN',
                style: AppTypography.sectionLabelStyle(palette.textSecondary),
              ),
              const SizedBox(height: AppSpacing.xs),
              _MacroRow(
                key: const Key('onboarding-result-protein'),
                label: 'Protein',
                grams: result.proteinG,
                color: palette.protein,
              ),
              Container(height: 1, color: palette.outline),
              _MacroRow(
                key: const Key('onboarding-result-carb'),
                label: 'Karbo',
                grams: result.carbG,
                color: palette.carb,
              ),
              Container(height: 1, color: palette.outline),
              _MacroRow(
                key: const Key('onboarding-result-fat'),
                label: 'Lemak',
                grams: result.fatG,
                color: palette.fat,
              ),
            ],
          ),
        ),
        if (result.floorClamped) ...[
          const SizedBox(height: AppSpacing.md),
          _SafetyNote(
            key: const Key('onboarding-floor-warning'),
            message:
                'Demi keamanan, target dibatasi minimal '
                '${formatKcal(result.floorKcal)} per hari untuk '
                '${sex == Sex.female ? 'perempuan' : 'laki-laki'}. Kalau kamu '
                'punya kondisi kesehatan khusus, konsultasikan dulu dengan '
                'tenaga kesehatan.',
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Container(
          key: const Key('onboarding-disclaimer'),
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.outline),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 20, color: palette.textSecondary),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Ini perkiraan, bukan nasihat medis.',
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: 15,
                        height: 20 / 15,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Angka dihitung dari data yang kamu masukkan. Untuk '
                      'kondisi medis, kehamilan, atau menyusui, konsultasikan '
                      'dengan tenaga kesehatan.',
                      style: textTheme.bodySmall?.copyWith(
                        color: palette.textSecondary,
                        height: 18 / 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _acknowledged ? palette.textPrimary : palette.outline,
            ),
          ),
          child: InkWell(
            onTap: _saving
                ? null
                : () => setState(() => _acknowledged = !_acknowledged),
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
              child: Row(
                children: [
                  Checkbox(
                    key: const Key('onboarding-disclaimer-checkbox'),
                    value: _acknowledged,
                    onChanged: _saving
                        ? null
                        : (value) =>
                              setState(() => _acknowledged = value ?? false),
                    activeColor: palette.primary,
                    checkColor: palette.onPrimary,
                    side: BorderSide(color: palette.textPrimary, width: 1.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      'Saya paham ini perkiraan, bukan nasihat medis.',
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_saveError != null) ...[
          const SizedBox(height: AppSpacing.sm),
          _SaveError(message: _saveError!),
        ],
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Feature-local widgets
// -----------------------------------------------------------------------------

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    super.key,
    required this.title,
    required this.selected,
    required this.onTap,
    this.description,
    this.icon,
    this.enabled = true,
    this.center = false,
  });

  final String title;
  final String? description;
  final IconData? icon;
  final bool selected;
  final bool enabled;
  final bool center;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selectedBg = isDark ? palette.primary : palette.textPrimary;
    final selectedFg = isDark ? palette.onPrimary : palette.primary;
    final foreground = !enabled
        ? palette.textSecondary.withValues(alpha: 0.55)
        : selected
        ? selectedFg
        : palette.textPrimary;
    final descriptionColor = selected
        ? selectedFg.withValues(alpha: 0.72)
        : palette.textSecondary;
    final iconColor = !enabled
        ? palette.textSecondary.withValues(alpha: 0.55)
        : selected
        ? selectedFg
        : palette.textSecondary;
    final borderColor = !enabled
        ? palette.outline
        : selected
        ? selectedBg
        : palette.textPrimary;

    final textColumn = Column(
      crossAxisAlignment: center
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          textAlign: center ? TextAlign.center : TextAlign.start,
          style: TextStyle(
            fontFamily: AppTypography.displayFontFamily,
            fontSize: 16,
            height: 20 / 16,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
            color: foreground,
          ),
        ),
        if (description != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            description!,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 13,
              height: 18 / 13,
              fontWeight: FontWeight.w500,
              color: descriptionColor,
            ),
          ),
        ],
      ],
    );

    final indicator = Icon(
      selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
      size: 22,
      color: !enabled
          ? palette.textSecondary.withValues(alpha: 0.4)
          : selected
          ? selectedFg
          : palette.textSecondary.withValues(alpha: 0.6),
    );

    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      child: Material(
        color: selected ? selectedBg : palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: borderColor, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          overlayColor: WidgetStateProperty.resolveWith((states) {
            if (!states.contains(WidgetState.pressed)) return null;
            return selected
                ? selectedFg.withValues(alpha: 0.12)
                : palette.textPrimary.withValues(alpha: 0.06);
          }),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: center
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null) ...[
                          Icon(icon, size: 28, color: iconColor),
                          const SizedBox(height: AppSpacing.sm),
                        ],
                        textColumn,
                        const SizedBox(height: AppSpacing.sm),
                        indicator,
                      ],
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        if (icon != null) ...[
                          Icon(icon, size: 24, color: iconColor),
                          const SizedBox(width: AppSpacing.md),
                        ],
                        Expanded(child: textColumn),
                        const SizedBox(width: AppSpacing.sm),
                        indicator,
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MacroRow extends StatelessWidget {
  const _MacroRow({
    super.key,
    required this.label,
    required this.grams,
    required this.color,
  });

  final String label;
  final int grams;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Semantics(
      label: '$label $grams gram',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Container(
              width: 4,
              height: 22,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 15,
                  height: 20 / 15,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
              ),
            ),
            Text(
              '$grams g',
              style: TextStyle(
                fontFamily: AppTypography.displayFontFamily,
                fontSize: 18,
                height: 22 / 18,
                fontWeight: FontWeight.w700,
                color: palette.primaryText,
                fontFeatures: AppTypography.tabularFigures,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SafetyNote extends StatelessWidget {
  const _SafetyNote({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.warning.withValues(alpha: 0.55)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 20, color: palette.warning),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 14,
                height: 20 / 14,
                fontWeight: FontWeight.w500,
                color: palette.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Text(
        message,
        key: const Key('onboarding-error'),
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: context.palette.danger),
      ),
    );
  }
}

class _SaveError extends StatelessWidget {
  const _SaveError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: palette.danger.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: palette.danger.withValues(alpha: 0.4)),
      ),
      child: Text(
        message,
        key: const Key('onboarding-save-error'),
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: palette.danger),
      ),
    );
  }
}

IconData _activityIcon(ActivityLevel level) => switch (level) {
  ActivityLevel.sedentary => Icons.weekend_outlined,
  ActivityLevel.light => Icons.directions_walk,
  ActivityLevel.moderate => Icons.directions_run,
  ActivityLevel.active => Icons.fitness_center,
  ActivityLevel.very_active => Icons.bolt,
};

IconData _goalIcon(GoalType goal) => switch (goal) {
  GoalType.lose => Icons.trending_down,
  GoalType.maintain => Icons.trending_flat,
  GoalType.gain => Icons.trending_up,
};
