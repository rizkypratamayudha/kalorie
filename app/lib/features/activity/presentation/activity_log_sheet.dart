import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/sync/sync_providers.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/primary_button.dart';
import '../../foods/food_format.dart';
import '../../foods/food_providers.dart';
import '../../weight/weight_input.dart';
import '../activity_met.dart';

/// Opens the bottom sheet to log an activity for [day].
///
/// Returns `true` when saved, `null` when dismissed.
Future<bool?> showActivityLogSheet(
  BuildContext context, {
  required String userId,
  required DateTime day,
  double? latestWeightKg,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.palette.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => _ActivityLogSheet(
      userId: userId,
      day: day,
      latestWeightKg: latestWeightKg,
    ),
  );
}

class _ActivityLogSheet extends ConsumerStatefulWidget {
  const _ActivityLogSheet({
    required this.userId,
    required this.day,
    required this.latestWeightKg,
  });

  final String userId;
  final DateTime day;
  final double? latestWeightKg;

  @override
  ConsumerState<_ActivityLogSheet> createState() => _ActivityLogSheetState();
}

class _ActivityLogSheetState extends ConsumerState<_ActivityLogSheet> {
  final _durationController = TextEditingController();
  late final TextEditingController _weightController;
  String _presetKey = kActivityPresets.first.key;
  bool _saving = false;
  String? _durationError;
  String? _weightError;
  String? _saveError;

  ActivityPreset get _preset => activityPresetByKey(_presetKey)!;

  @override
  void initState() {
    super.initState();
    final latest = widget.latestWeightKg;
    _weightController = TextEditingController(
      text: latest == null ? '' : formatQuantity(latest),
    );
    _durationController.addListener(_onInputChanged);
    _weightController.addListener(_onInputChanged);
  }

  @override
  void dispose() {
    _durationController.removeListener(_onInputChanged);
    _weightController.removeListener(_onInputChanged);
    _durationController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  void _onInputChanged() {
    if (!mounted) return;
    setState(() {
      _durationError = null;
      _weightError = null;
      _saveError = null;
    });
  }

  double? get _previewKcal {
    final duration = parseDurationInput(_durationController.text);
    final weight = parseWeightInput(_weightController.text);
    if (duration == null ||
        duration < kMinActivityDurationMin ||
        duration > kMaxActivityDurationMin ||
        weight == null ||
        weight < minWeightKg ||
        weight > maxWeightKg) {
      return null;
    }
    return estimateCaloriesBurned(
      met: _preset.met,
      weightKg: weight,
      durationMin: duration,
    );
  }

  Future<void> _save() async {
    if (_saving) return;

    final durationError = validateDurationInput(_durationController.text);
    final weightError = validateWeightInput(_weightController.text);
    if (durationError != null || weightError != null) {
      setState(() {
        _durationError = durationError;
        _weightError = weightError;
      });
      return;
    }

    final durationMin = parseDurationInput(_durationController.text)!;
    final weightKg = parseWeightInput(_weightController.text)!;
    setState(() {
      _saving = true;
      _saveError = null;
    });

    try {
      await ref
          .read(syncWriterProvider)
          .addActivity(
            userId: widget.userId,
            activityName: _preset.name,
            met: _preset.met,
            durationMin: durationMin,
            weightKg: weightKg,
            loggedDate: widget.day,
          );
      ref.read(postWriteSyncTriggerProvider)();
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      debugPrint('ActivityLogSheet: save failed: $error');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = 'Gagal menyimpan aktivitas. Coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final preview = _previewKcal;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: viewInsets.bottom),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              key: const Key('activity-sheet'),
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: palette.textSecondary.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Catat aktivitas',
                              key: const Key('activity-sheet-title'),
                              style: AppTypography.h1Style(
                                palette.textPrimary,
                              ).copyWith(fontSize: 24, height: 28 / 24),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              formatDiaryDate(widget.day),
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: 13,
                                height: 18 / 13,
                                fontWeight: FontWeight.w500,
                                color: palette.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: const Key('activity-sheet-close'),
                        tooltip: 'Tutup',
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(context).pop(),
                        color: palette.textSecondary,
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  DropdownButtonFormField<String>(
                    key: const Key('activity-preset'),
                    initialValue: _presetKey,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Jenis aktivitas',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final preset in kActivityPresets)
                        DropdownMenuItem(
                          value: preset.key,
                          child: Text(
                            '${preset.name} · ${formatQuantity(preset.met)} MET',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) {
                            if (value == null) return;
                            setState(() {
                              _presetKey = value;
                              _saveError = null;
                            });
                          },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('activity-duration'),
                          controller: _durationController,
                          enabled: !_saving,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.next,
                          decoration: InputDecoration(
                            labelText: 'Durasi',
                            hintText: '30',
                            suffixText: 'menit',
                            border: const OutlineInputBorder(),
                            errorText: _durationError,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: TextField(
                          key: const Key('activity-weight'),
                          controller: _weightController,
                          enabled: !_saving,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => unawaited(_save()),
                          decoration: InputDecoration(
                            labelText: 'Berat badan',
                            suffixText: 'kg',
                            border: const OutlineInputBorder(),
                            errorText: _weightError,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    key: const Key('activity-kcal-preview'),
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: palette.primary.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: palette.outline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Perkiraan kalori terbakar',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: 12,
                            height: 16 / 12,
                            fontWeight: FontWeight.w600,
                            color: palette.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          preview == null ? '—' : formatKcal(preview),
                          key: const Key('activity-kcal-preview-value'),
                          style: TextStyle(
                            fontFamily: AppTypography.displayFontFamily,
                            fontSize: 24,
                            height: 28 / 24,
                            fontWeight: FontWeight.w700,
                            color: palette.textPrimary,
                            fontFeatures: AppTypography.tabularFigures,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Estimasi MET × berat badan × durasi',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: 11,
                            height: 14 / 11,
                            fontWeight: FontWeight.w500,
                            color: palette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_saveError != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      _saveError!,
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: palette.danger,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  PrimaryButton(
                    key: const Key('activity-save'),
                    label: _saving ? 'Menyimpan…' : 'Simpan aktivitas',
                    onPressed: _saving ? null : _save,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
