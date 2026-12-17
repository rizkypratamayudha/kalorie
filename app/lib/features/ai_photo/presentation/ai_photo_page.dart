import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/db_dates.dart';
import '../../../core/db/db_providers.dart';
import '../../../core/db/enums.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/food_thumbnail.dart';
import '../../../core/ui/motion.dart';
import '../../../core/ui/neo_widgets.dart';
import '../../../core/ui/primary_button.dart';
import '../../foods/food_format.dart';
import '../../foods/food_providers.dart';
import '../../foods/presentation/custom_food_page.dart';
import '../../foods/presentation/food_search_page.dart';
import '../../onboarding/onboarding_providers.dart';
import '../ai_photo_models.dart';
import '../ai_photo_providers.dart';
import '../food_image_picker.dart';
import '../image_compression.dart';
import 'ai_estimate_edit_sheet.dart';

/// AI food photo flow (`/catat/foto?meal=<meal>&date=<yyyy-MM-dd>`).
///
/// Picks a photo from the camera or gallery, compresses it client-side
/// (≤1024 px, JPEG ~80, EXIF stripped, ≤2 MB), sends it to `vision-estimate`,
/// and lets the user confirm candidates and portions before logging them.
class AiPhotoPage extends ConsumerStatefulWidget {
  const AiPhotoPage({
    super.key,
    this.initialMeal,
    this.initialDate,
    this.clock,
  });

  final Meal? initialMeal;
  final DateTime? initialDate;
  final DateTime Function()? clock;

  @override
  ConsumerState<AiPhotoPage> createState() => _AiPhotoPageState();
}

enum _AiErrorKind {
  quota,
  invalidImage,
  tooLarge,
  provider,
  unauthorized,
  offline,
  pickFailed,
  empty,
}

class _CandidateSelection {
  _CandidateSelection({
    required this.candidate,
    required this.portionG,
    required this.selected,
  }) : _estimate = candidate.estimate;

  final AiCandidate candidate;
  double portionG;
  bool selected;
  AiNutritionEstimate? _estimate;

  AiFoodMatch? get match => candidate.match;
  AiNutritionEstimate? get estimate => _estimate;

  /// Whether the user has saved an edited per-100 g estimate for this
  /// candidate (only estimated candidates can be edited).
  bool get isEstimateEdited {
    final original = candidate.estimate;
    final edited = _estimate;
    if (original == null || edited == null) return false;
    return original.kcal100g != edited.kcal100g ||
        original.protein100g != edited.protein100g ||
        original.carb100g != edited.carb100g ||
        original.fat100g != edited.fat100g;
  }

  void updateEstimate(AiNutritionEstimate value) {
    _estimate = value;
  }

  /// Matched foods and estimated fallbacks are addable; unmatched candidates
  /// without an estimate stay disabled.
  bool get canAdd => match != null || estimate != null;

  double get kcal {
    final m = match;
    if (m != null) return m.kcal100g * portionG / 100;
    final e = estimate;
    if (e != null) return e.kcal100g * portionG / 100;
    return 0;
  }

  double get protein {
    final m = match;
    if (m != null) return m.protein100g * portionG / 100;
    final e = estimate;
    if (e != null) return e.protein100g * portionG / 100;
    return 0;
  }

  double get carb {
    final m = match;
    if (m != null) return m.carb100g * portionG / 100;
    final e = estimate;
    if (e != null) return e.carb100g * portionG / 100;
    return 0;
  }

  double get fat {
    final m = match;
    if (m != null) return m.fat100g * portionG / 100;
    final e = estimate;
    if (e != null) return e.fat100g * portionG / 100;
    return 0;
  }
}

class _AiPhotoPageState extends ConsumerState<AiPhotoPage> {
  late Meal _meal;
  late DateTime _day;

  ProcessedFoodImage? _processed;
  bool _processing = false;
  bool _analyzing = false;
  bool _saving = false;

  AiQuota? _quota;
  _AiErrorKind? _error;
  List<_CandidateSelection> _candidates = [];

  @override
  void initState() {
    super.initState();
    final now = (widget.clock ?? DateTime.now)();
    _meal = widget.initialMeal ?? defaultMealForTime(now);
    _day = dayOnly(widget.initialDate ?? now);
  }

  bool get _busy => _processing || _analyzing || _saving;

  int get _selectedCount =>
      _candidates.where((item) => item.canAdd && item.selected).length;

  String _errorMessage(_AiErrorKind kind) {
    return switch (kind) {
      _AiErrorKind.quota =>
        'Kuota foto hari ini habis. Coba lagi besok atau cari manual.',
      _AiErrorKind.invalidImage =>
        'Foto belum bisa dibaca. Coba pilih foto lain atau cari manual.',
      _AiErrorKind.tooLarge =>
        'Foto terlalu besar setelah dikompresi. Coba foto lain.',
      _AiErrorKind.provider =>
        'Foto belum bisa dibaca. Coba lagi atau cari manual.',
      _AiErrorKind.unauthorized =>
        'Sesi berakhir. Silakan masuk lagi untuk memakai foto AI.',
      _AiErrorKind.offline =>
        'Kamu sedang offline. Coba lagi saat tersambung atau cari manual.',
      _AiErrorKind.pickFailed =>
        'Foto belum bisa dibuka. Coba pilih foto lain.',
      _AiErrorKind.empty =>
        'Tidak ada makanan yang dikenali di foto. Coba foto lain atau cari '
            'manual.',
    };
  }

  Future<void> _pick(FoodImageSource source) async {
    if (_busy) return;
    setState(() {
      _processing = true;
      _error = null;
    });

    final Uint8List? rawBytes;
    try {
      rawBytes = await ref.read(foodImagePickerProvider).pick(source);
    } on Object catch (error) {
      debugPrint('AiPhoto: pick failed: $error');
      if (!mounted) return;
      setState(() {
        _processing = false;
        _error = _AiErrorKind.pickFailed;
      });
      return;
    }
    if (!mounted) return;
    if (rawBytes == null) {
      setState(() => _processing = false);
      return;
    }

    final ProcessedFoodImage processed;
    try {
      processed = compressFoodImage(rawBytes);
    } on ImageCompressionException catch (error) {
      if (!mounted) return;
      setState(() {
        _processing = false;
        _processed = null;
        _candidates = [];
        _error = error.error == ImageCompressionError.tooLarge
            ? _AiErrorKind.tooLarge
            : _AiErrorKind.invalidImage;
      });
      return;
    } on Object catch (error) {
      debugPrint('AiPhoto: compression failed: $error');
      if (!mounted) return;
      setState(() {
        _processing = false;
        _processed = null;
        _candidates = [];
        _error = _AiErrorKind.invalidImage;
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _processing = false;
      _processed = processed;
      _candidates = [];
      _error = null;
    });
  }

  Future<void> _analyze() async {
    final processed = _processed;
    if (processed == null || _busy) return;

    setState(() {
      _analyzing = true;
      _error = null;
      _candidates = [];
    });

    VisionEstimateResult result;
    try {
      result = await ref
          .read(visionServiceProvider)
          .estimate(jpegBytes: processed.bytes);
    } on Object catch (error) {
      debugPrint('AiPhoto: vision request failed: $error');
      result = const VisionProviderError();
    }
    if (!mounted) return;

    switch (result) {
      case final VisionEstimateSuccess success:
        await _cacheMatches(success.candidates);
        if (!mounted) return;
        final selections = [
          for (final candidate in success.candidates.take(3))
            _CandidateSelection(
              candidate: candidate,
              portionG: candidate.portionG < 10 ? 10 : candidate.portionG,
              selected: candidate.canAdd,
            ),
        ];
        setState(() {
          _analyzing = false;
          _quota = success.quota ?? _quota;
          _candidates = selections;
          _error = selections.isEmpty ? _AiErrorKind.empty : null;
        });
      case final VisionQuotaExhausted exhausted:
        setState(() {
          _analyzing = false;
          _quota = exhausted.quota ?? _quota;
          _candidates = [];
          _error = _AiErrorKind.quota;
        });
      case VisionInvalidImage():
        setState(() {
          _analyzing = false;
          _candidates = [];
          _error = _AiErrorKind.invalidImage;
        });
      case VisionUnauthorized():
        setState(() {
          _analyzing = false;
          _candidates = [];
          _error = _AiErrorKind.unauthorized;
        });
      case VisionOffline():
        setState(() {
          _analyzing = false;
          _candidates = [];
          _error = _AiErrorKind.offline;
        });
      case VisionProviderError():
        setState(() {
          _analyzing = false;
          _candidates = [];
          _error = _AiErrorKind.provider;
        });
    }
  }

  Future<void> _cacheMatches(List<AiCandidate> candidates) async {
    final byId = <String, FoodsGlobalCompanion>{};
    for (final candidate in candidates) {
      final match = candidate.match;
      if (match != null) {
        byId[match.id] = match.toCompanion();
      }
    }
    if (byId.isEmpty) return;
    try {
      final db = ref.read(appDatabaseProvider);
      await db.foodDao.upsertGlobalFoods(byId.values);
    } on Object catch (error) {
      debugPrint('AiPhoto: local cache upsert failed: $error');
    }
  }

  void _adjustPortion(int index, double delta) {
    if (_busy) return;
    final item = _candidates[index];
    if (!item.canAdd) return;
    HapticFeedback.selectionClick();
    var next = item.portionG + delta;
    if (next < 10) next = 10;
    next = (next * 100).round() / 100;
    setState(() => item.portionG = next);
  }

  void _toggleCandidate(int index, bool? value) {
    if (_busy) return;
    final item = _candidates[index];
    if (!item.canAdd) return;
    HapticFeedback.selectionClick();
    setState(() => item.selected = value ?? false);
  }

  Future<void> _editEstimate(int index) async {
    if (_busy) return;
    final item = _candidates[index];
    final initial = item.estimate;
    if (item.match != null || initial == null) return;

    final edited = await showAiEstimateEditSheet(
      context,
      foodName: item.candidate.name,
      initial: initial,
    );
    if (edited == null || !mounted) return;
    setState(() => item.updateEstimate(edited));
  }

  Future<void> _save() async {
    if (_busy) return;
    final selected = _candidates
        .where((item) => item.canAdd && item.selected)
        .toList();
    if (selected.isEmpty) return;

    final userId = ref.read(currentUserIdProvider);
    if (userId == null) {
      setState(() => _error = _AiErrorKind.unauthorized);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final writer = ref.read(syncWriterProvider);
    final trigger = ref.read(postWriteSyncTriggerProvider);

    try {
      for (final item in selected) {
        final match = item.match;
        final estimate = item.estimate;
        if (match != null) {
          await writer.addEntry(
            userId: userId,
            name: match.name,
            kcal100g: match.kcal100g,
            protein100g: match.protein100g,
            carb100g: match.carb100g,
            fat100g: match.fat100g,
            qtyG: item.portionG,
            meal: _meal,
            loggedDate: _day,
            foodType: FoodType.global,
            foodId: match.id,
            portionLabel: formatGrams(item.portionG),
            source: EntrySource.ai,
            aiConfidence: item.candidate.confidence,
          );
        } else if (estimate != null) {
          // Estimated entries keep no catalog id: the entry snapshot is the
          // record, and nothing is upserted into `foods_global`.
          await writer.addEntry(
            userId: userId,
            name: item.candidate.name,
            kcal100g: estimate.kcal100g,
            protein100g: estimate.protein100g,
            carb100g: estimate.carb100g,
            fat100g: estimate.fat100g,
            qtyG: item.portionG,
            meal: _meal,
            loggedDate: _day,
            foodType: FoodType.global,
            foodId: null,
            portionLabel: formatGrams(item.portionG),
            source: EntrySource.ai,
            aiConfidence: item.candidate.confidence,
          );
        }
      }
      trigger();
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text('${selected.length} item ditambahkan')),
      );
      Navigator.of(context).maybePop();
    } on Object catch (error) {
      debugPrint('AiPhoto: save failed: $error');
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Gagal menyimpan. Coba lagi.')),
      );
    }
  }

  void _changePhoto() {
    if (_busy) return;
    setState(() {
      _processed = null;
      _candidates = [];
      _error = null;
    });
  }

  void _openManualSearch() {
    final uri = Uri(
      path: '/catat/cari',
      queryParameters: {'meal': _meal.name, 'date': dayKey(_day)},
    );
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.push(uri.toString());
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FoodSearchPage(initialMeal: _meal, initialDate: _day),
      ),
    );
  }

  static String _queryNumber(double value) {
    if (value == value.roundToDouble()) return value.round().toString();
    return value.toString();
  }

  void _openCustomFood(_CandidateSelection item) {
    final estimate = item.estimate;
    final router = GoRouter.maybeOf(context);
    if (estimate == null) {
      if (router != null) {
        router.push('/catat/custom');
        return;
      }
      Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const CustomFoodPage()));
      return;
    }

    final name = item.candidate.name;
    final kcal = _queryNumber(estimate.kcal100g);
    final protein = _queryNumber(estimate.protein100g);
    final carb = _queryNumber(estimate.carb100g);
    final fat = _queryNumber(estimate.fat100g);
    final uri = Uri(
      path: '/catat/custom',
      queryParameters: {
        'name': name,
        'kcal': kcal,
        'protein': protein,
        'carb': carb,
        'fat': fat,
      },
    );
    if (router != null) {
      router.push(uri.toString());
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CustomFoodPage(
          initialName: name,
          initialKcal: kcal,
          initialProtein: protein,
          initialCarb: carb,
          initialFat: fat,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final userId = ref.watch(currentUserIdProvider);

    return Scaffold(
      key: const Key('ai-photo-page'),
      backgroundColor: palette.background,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: userId == null
                ? _buildSignedOut(context)
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 20, 32),
                    children: [
                      _buildHeader(context),
                      const SizedBox(height: AppSpacing.md),
                      ..._buildQuotaAndError(context),
                      if (_candidates.isEmpty)
                        ..._buildPickPhase(context)
                      else
                        ..._buildResultPhase(context),
                      const SizedBox(height: AppSpacing.xl),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final palette = context.palette;
    return Row(
      children: [
        IconButton(
          key: const Key('ai-photo-back'),
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
          color: palette.textPrimary,
          padding: const EdgeInsets.all(8),
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          visualDensity: VisualDensity.compact,
        ),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Text(
            'Foto makanan',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.h1Style(palette.textPrimary),
          ),
        ),
      ],
    );
  }

  Widget _buildSignedOut(BuildContext context) {
    final palette = context.palette;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 20, 32),
      children: [
        _buildHeader(context),
        const SizedBox(height: 110),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: palette.surface,
                  border: Border.all(color: palette.outline),
                ),
                child: Icon(Icons.lock_outline, color: palette.primaryText),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Sesi berakhir',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppTypography.displayFontFamily,
                  fontSize: 22,
                  height: 26 / 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Silakan masuk lagi untuk memakai foto AI.',
                textAlign: TextAlign.center,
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
        ),
      ],
    );
  }

  TextStyle _captionStyle(BuildContext context) {
    final palette = context.palette;
    return TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: 13,
      height: 18 / 13,
      fontWeight: FontWeight.w500,
      color: palette.textSecondary,
    );
  }

  List<Widget> _buildQuotaAndError(BuildContext context) {
    final palette = context.palette;
    final quota = _quota;
    final error = _error;
    return [
      if (quota != null) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(color: palette.textPrimary),
            ),
            child: Text(
              'Sisa foto hari ini: ${quota.remaining} dari ${quota.limit}',
              key: const Key('ai-photo-quota'),
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 12,
                height: 16 / 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
                color: palette.textPrimary,
                fontFeatures: AppTypography.tabularFigures,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      if (error != null) ...[
        Container(
          key: const Key('ai-photo-error'),
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.warning.withValues(alpha: 0.55)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, size: 20, color: palette.warning),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _errorMessage(error),
                      key: const Key('ai-photo-error-message'),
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
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                alignment: WrapAlignment.end,
                children: [
                  if (error == _AiErrorKind.provider && _processed != null)
                    TextButton(
                      key: const Key('ai-error-retry'),
                      onPressed: _busy ? null : _analyze,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      child: const Text('Coba lagi'),
                    ),
                  if (error != _AiErrorKind.unauthorized)
                    TextButton(
                      key: const Key('ai-error-manual'),
                      onPressed: _openManualSearch,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      child: const Text('Cari manual'),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
    ];
  }

  List<Widget> _buildPickPhase(BuildContext context) {
    final palette = context.palette;
    final processed = _processed;
    return [
      Text(
        'Foto piringmu, kami tebak makanannya. Porsi tetap bisa kamu koreksi.',
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 15,
          height: 22 / 15,
          fontWeight: FontWeight.w500,
          color: palette.textSecondary,
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      Text(
        'Tips: foto dari atas, seluruh piring terlihat, dan cahaya cukup agar '
        'estimasi lebih akurat.',
        key: const Key('ai-photo-tips'),
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 13,
          height: 18 / 13,
          fontWeight: FontWeight.w500,
          color: palette.textSecondary,
        ),
      ),
      const SizedBox(height: AppSpacing.lg),
      PrimaryButton(
        key: const Key('ai-photo-camera'),
        label: _processing ? 'Memproses foto…' : 'Ambil foto',
        icon: _processing ? null : Icons.photo_camera_outlined,
        onPressed: _busy ? null : () => _pick(FoodImageSource.camera),
      ),
      const SizedBox(height: AppSpacing.sm),
      SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          key: const Key('ai-photo-gallery'),
          onPressed: _busy ? null : () => _pick(FoodImageSource.gallery),
          icon: const Icon(Icons.photo_library_outlined, size: 20),
          label: const Text('Pilih dari galeri'),
        ),
      ),
      if (_processing) ...[
        const SizedBox(height: AppSpacing.md),
        Row(
          key: const Key('ai-photo-processing'),
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: palette.primaryText,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text('Memproses foto…', style: _captionStyle(context)),
          ],
        ),
      ],
      if (processed != null) ...[
        const SizedBox(height: 20),
        _PhotoPreview(processed: processed, analyzing: _analyzing),
        if (_error != _AiErrorKind.quota &&
            _error != _AiErrorKind.unauthorized) ...[
          const SizedBox(height: AppSpacing.lg),
          PrimaryButton(
            key: const Key('ai-photo-analyze'),
            label: _analyzing ? 'Menganalisis…' : 'Analisis foto',
            icon: _analyzing ? null : Icons.auto_awesome,
            onPressed: _busy ? null : _analyze,
          ),
        ],
        if (_analyzing) ...[
          const SizedBox(height: AppSpacing.lg),
          const _CandidateSkeletonList(),
        ],
      ],
    ];
  }

  List<Widget> _buildResultPhase(BuildContext context) {
    final palette = context.palette;
    final processed = _processed;
    return [
      if (processed != null) ...[
        _PhotoPreview(processed: processed, height: 160),
        const SizedBox(height: AppSpacing.md),
      ],
      Row(
        children: [
          Expanded(
            child: Text(
              'Pilih yang cocok',
              style: TextStyle(
                fontFamily: AppTypography.displayFontFamily,
                fontSize: 22,
                height: 26 / 22,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: palette.textPrimary,
              ),
            ),
          ),
          TextButton(
            key: const Key('ai-photo-change'),
            onPressed: _busy ? null : _changePhoto,
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            child: const Text('Ganti foto'),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.sm),
      for (var i = 0; i < _candidates.length; i++) ...[
        FadeSlideIn(
          delay: Duration(milliseconds: i * 60),
          child: _buildCandidateCard(context, i, _candidates[i]),
        ),
        const SizedBox(height: 10),
      ],
      const SizedBox(height: AppSpacing.sm),
      Text(
        'Waktu makan',
        style: AppTypography.sectionLabelStyle(palette.textSecondary),
      ),
      const SizedBox(height: AppSpacing.sm),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          for (final meal in Meal.values)
            ChoiceChip(
              key: Key('ai-meal-${meal.name}'),
              label: Text(mealLabel(meal)),
              selected: _meal == meal,
              onSelected: _busy ? null : (_) => setState(() => _meal = meal),
            ),
        ],
      ),
      const SizedBox(height: 20),
      if (_selectedCount > 0) ...[
        _SelectedNutritionSummary(
          selected: [
            for (final item in _candidates)
              if (item.canAdd && item.selected) item,
          ],
        ),
        const SizedBox(height: AppSpacing.md),
      ],
      PrimaryButton(
        key: const Key('ai-photo-add'),
        label: _saving ? 'Menyimpan…' : 'Tambah $_selectedCount item',
        labelWidget: _saving
            ? null
            : AnimatedCountText(
                value: _selectedCount.toDouble(),
                format: (v) => 'Tambah ${v.round()} item',
              ),
        icon: _saving ? null : Icons.check,
        onPressed: _busy || _selectedCount == 0 ? null : _save,
      ),
    ];
  }

  Widget _buildCandidateCard(
    BuildContext context,
    int index,
    _CandidateSelection item,
  ) {
    final palette = context.palette;
    final candidate = item.candidate;
    final match = item.match;
    final estimate = item.estimate;
    final hasNutrition = match != null || estimate != null;
    final confidencePercent = (candidate.confidence * 100).round();
    final canEdit = item.canAdd && !_busy;

    return NeoSurface(
      key: Key('ai-candidate-$index'),
      padding: const EdgeInsets.all(AppSpacing.md),
      borderColor: item.selected ? palette.borderStrong : palette.border,
      borderWidth: AppBorderWidth.regular,
      shadowOffset: item.selected ? AppElevation.md : AppElevation.sm,
      radius: AppRadius.lg,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: BounceOnChange(
              trigger: item.selected,
              scale: 1.2,
              child: Checkbox(
                key: Key('ai-candidate-check-$index'),
                value: item.selected,
                onChanged: canEdit
                    ? (value) => _toggleCandidate(index, value)
                    : null,
                activeColor: palette.primary,
                checkColor: palette.onPrimary,
                side: BorderSide(
                  color: canEdit ? palette.textPrimary : palette.outline,
                  width: 1.5,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          FoodThumbnail(
            name: candidate.name,
            category: match?.category,
            imageUrl: match?.imageUrl,
            size: 44,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        candidate.name,
                        style: TextStyle(
                          fontFamily: AppTypography.displayFontFamily,
                          fontSize: 16,
                          height: 20 / 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Container(
                      key: Key('ai-candidate-confidence-$index'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(color: palette.textPrimary),
                      ),
                      child: Text(
                        '$confidencePercent%',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: 12,
                          height: 16 / 12,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                          fontFeatures: AppTypography.tabularFigures,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      key: Key('ai-candidate-badge-$index'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        color: match != null
                            ? null
                            : palette.warning.withValues(alpha: 0.10),
                        border: Border.all(
                          color: match != null
                              ? palette.outline
                              : palette.warning,
                        ),
                      ),
                      child: Text(
                        match != null ? match.badgeLabel : 'estimasi AI',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: 12,
                          height: 16 / 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.1,
                          color: match != null
                              ? palette.textSecondary
                              : palette.warning,
                        ),
                      ),
                    ),
                    if (match == null)
                      Icon(
                        Icons.info_outline,
                        size: 16,
                        color: palette.warning,
                      ),
                    if (item.isEstimateEdited)
                      Container(
                        key: Key('ai-estimate-edited-$index'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.sm,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppRadius.pill),
                          color: palette.primaryContainer,
                          border: Border.all(color: palette.outline),
                        ),
                        child: Text(
                          'diedit',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: 11,
                            height: 14 / 11,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    IconButton.outlined(
                      key: Key('ai-portion-minus-$index'),
                      tooltip: 'Kurangi porsi',
                      onPressed: canEdit
                          ? () => _adjustPortion(index, -10)
                          : null,
                      style: IconButton.styleFrom(
                        backgroundColor: palette.surface,
                        foregroundColor: palette.textPrimary,
                        disabledForegroundColor: palette.textSecondary
                            .withValues(alpha: 0.4),
                        side: BorderSide(
                          color: canEdit
                              ? palette.textPrimary
                              : palette.outline,
                          width: 1.5,
                        ),
                      ),
                      icon: const Icon(Icons.remove_rounded),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      formatGrams(item.portionG),
                      key: Key('ai-portion-value-$index'),
                      style: TextStyle(
                        fontFamily: AppTypography.displayFontFamily,
                        fontSize: 22,
                        height: 28 / 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.4,
                        color: palette.textPrimary,
                        fontFeatures: AppTypography.tabularFigures,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    IconButton.outlined(
                      key: Key('ai-portion-plus-$index'),
                      tooltip: 'Tambah porsi',
                      onPressed: canEdit
                          ? () => _adjustPortion(index, 10)
                          : null,
                      style: IconButton.styleFrom(
                        backgroundColor: palette.surface,
                        foregroundColor: palette.textPrimary,
                        disabledForegroundColor: palette.textSecondary
                            .withValues(alpha: 0.4),
                        side: BorderSide(
                          color: canEdit
                              ? palette.textPrimary
                              : palette.outline,
                          width: 1.5,
                        ),
                      ),
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ],
                ),
                if (hasNutrition) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    formatKcal(item.kcal),
                    key: Key('ai-kcal-$index'),
                    style: TextStyle(
                      fontFamily: AppTypography.displayFontFamily,
                      fontSize: 26,
                      height: 30 / 26,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                      color: palette.primaryText,
                      fontFeatures: AppTypography.tabularFigures,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'P ${formatQuantity(item.protein)} g · '
                    'K ${formatQuantity(item.carb)} g · '
                    'L ${formatQuantity(item.fat)} g',
                    key: Key('ai-macros-$index'),
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 12,
                      height: 16 / 12,
                      fontWeight: FontWeight.w500,
                      color: palette.textSecondary,
                      fontFeatures: AppTypography.tabularFigures,
                    ),
                  ),
                ],
                if (match == null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    estimate != null
                        ? 'Estimasi AI — koreksi porsinya bila perlu.'
                        : 'Belum ada di database — tambah manual',
                    key: estimate != null
                        ? Key('ai-estimate-hint-$index')
                        : Key('ai-unmatched-hint-$index'),
                    style: _captionStyle(context),
                  ),
                  if (estimate != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        key: Key('ai-edit-estimate-$index'),
                        onPressed: _busy ? null : () => _editEstimate(index),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        icon: const Icon(Icons.tune_rounded, size: 18),
                        label: const Text('Edit gizi'),
                      ),
                    ),
                  TextButton.icon(
                    key: Key('ai-add-custom-$index'),
                    onPressed: _busy ? null : () => _openCustomFood(item),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Tambah sebagai makanan custom'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PhotoPreview extends StatelessWidget {
  const _PhotoPreview({
    required this.processed,
    this.height = 220,
    this.analyzing = false,
  });

  final ProcessedFoodImage processed;
  final double height;
  final bool analyzing;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final sizeKb = (processed.sizeBytes / 1024).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        NeoSurface(
          borderColor: palette.borderStrong,
          borderWidth: AppBorderWidth.regular,
          shadowOffset: AppElevation.md,
          radius: AppRadius.lg,
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            height: height,
            width: double.infinity,
            child: ColoredBox(
              color: palette.outline.withValues(alpha: 0.4),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.memory(
                    processed.bytes,
                    key: const Key('ai-photo-preview'),
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    errorBuilder: (context, error, stackTrace) => Center(
                      child: Icon(
                        Icons.image_not_supported_outlined,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                  if (analyzing)
                    const _AnalyzingOverlay(key: Key('ai-photo-analyzing')),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          '${processed.width} × ${processed.height} px · $sizeKb KB',
          key: const Key('ai-photo-preview-info'),
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: 12,
            height: 16 / 12,
            fontWeight: FontWeight.w500,
            color: palette.textSecondary,
            fontFeatures: AppTypography.tabularFigures,
          ),
        ),
      ],
    );
  }
}

/// Rotating status copy shown on the photo while analysis is in flight.
const List<String> _analyzingStatuses = [
  'Mengenali makanan…',
  'Memperkirakan porsi…',
  'Mencocokkan database…',
];

/// Overlay on the photo preview: moving lime scan band, pulsing ring and
/// rotating Indonesian status text (~1.2 s per status).
///
/// Only mounted while `_analyzing` is true; the controller is disposed with
/// the widget when analysis completes, fails or the page is popped. Reduced
/// motion renders a static indicator with the first status.
class _AnalyzingOverlay extends StatefulWidget {
  const _AnalyzingOverlay({super.key});

  @override
  State<_AnalyzingOverlay> createState() => _AnalyzingOverlayState();
}

class _AnalyzingOverlayState extends State<_AnalyzingOverlay>
    with SingleTickerProviderStateMixin {
  // 3 × 1.2 s: one status rotation also drives three scan-band sweeps.
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!MediaQuery.disableAnimationsOf(context)) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = reduceMotion ? 0.0 : _controller.value;
        final statusIndex = reduceMotion
            ? 0
            : ((t * _analyzingStatuses.length).floor() %
                  _analyzingStatuses.length);
        final sweep = reduceMotion ? 0.5 : (t * 3) % 1.0;
        final pulse = reduceMotion
            ? 0.5
            : 0.5 + 0.5 * math.sin(sweep * 2 * math.pi);
        return Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: Colors.black.withValues(alpha: 0.38)),
            // Moving lime scan band.
            Align(
              alignment: Alignment(0, (sweep * 2 - 1) * 0.92),
              child: Container(
                height: 2.5,
                margin: const EdgeInsets.symmetric(horizontal: 18),
                decoration: BoxDecoration(
                  color: palette.primary,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: palette.primary.withValues(alpha: 0.55),
                      blurRadius: 12,
                    ),
                  ],
                ),
              ),
            ),
            // Pulsing center ring.
            Center(
              child: Opacity(
                opacity: 0.55 + 0.45 * pulse,
                child: Transform.scale(
                  scale: 0.92 + 0.14 * pulse,
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: palette.primary, width: 2.5),
                    ),
                    child: Center(
                      child: Icon(
                        Icons.auto_awesome,
                        color: palette.primary,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Rotating status pill near the bottom of the photo.
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.62),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    _analyzingStatuses[statusIndex],
                    key: const Key('ai-analyzing-status'),
                    style: const TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 12,
                      height: 16 / 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Three shimmer skeleton candidate cards shown below the preview while the
/// vision request is in flight.
class _CandidateSkeletonList extends StatelessWidget {
  const _CandidateSkeletonList();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final bone = palette.outline.withValues(alpha: 0.65);

    Widget bar({double width = double.infinity, double height = 12}) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: bone,
          borderRadius: BorderRadius.circular(6),
        ),
      );
    }

    return Column(
      key: const Key('ai-photo-skeleton-list'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          Shimmer(
            child: Container(
              key: Key('ai-candidate-skeleton-$i'),
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.outline),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  bar(width: 20, height: 20),
                  const SizedBox(width: AppSpacing.md),
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: bone,
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        bar(width: 120, height: 14),
                        const SizedBox(height: 8),
                        bar(width: 72, height: 10),
                        const SizedBox(height: 12),
                        bar(width: 140, height: 16),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Compact live total strip shown above the add button in AI photo results.
class _SelectedNutritionSummary extends StatelessWidget {
  const _SelectedNutritionSummary({required this.selected});

  final List<_CandidateSelection> selected;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final totalKcal = selected.fold<double>(0, (sum, i) => sum + i.kcal);
    final totalProtein = selected.fold<double>(0, (sum, i) => sum + i.protein);
    final totalCarb = selected.fold<double>(0, (sum, i) => sum + i.carb);
    final totalFat = selected.fold<double>(0, (sum, i) => sum + i.fat);

    return NeoSurface(
      key: const Key('ai-selected-total'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      backgroundColor: palette.primaryContainer,
      borderColor: palette.borderStrong,
      borderWidth: AppBorderWidth.regular,
      shadowOffset: 3,
      radius: AppRadius.md,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TOTAL DIPILIH (${selected.length} ITEM)',
                  style: AppTypography.sectionLabelStyle(palette.textSecondary),
                ),
                const SizedBox(height: 2),
                Text(
                  'P ${formatQuantity(totalProtein)} g · '
                  'K ${formatQuantity(totalCarb)} g · '
                  'L ${formatQuantity(totalFat)} g',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 12,
                    height: 16 / 12,
                    fontWeight: FontWeight.w500,
                    color: palette.textSecondary,
                    fontFeatures: AppTypography.tabularFigures,
                  ),
                ),
              ],
            ),
          ),
          AnimatedCountText(
            value: totalKcal,
            format: (v) => formatKcal(v),
            textKey: const Key('ai-selected-total-kcal'),
            style: TextStyle(
              fontFamily: AppTypography.displayFontFamily,
              fontSize: 22,
              height: 26 / 22,
              fontWeight: FontWeight.w700,
              color: palette.primaryText,
              fontFeatures: AppTypography.tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}
