import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/sync/sync_providers.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/primary_button.dart';
import '../../foods/food_format.dart';
import '../../foods/food_providers.dart';
import '../weight_input.dart';

/// Opens the bottom sheet to log (or update) the weight of [today].
///
/// Pass [currentKg] when the day already has a log: the field is prefilled and
/// the sheet switches to "Perbarui berat hari ini". Returns `true` when a
/// weight was saved, `null` when dismissed.
Future<bool?> showWeightLogSheet(
  BuildContext context, {
  required String userId,
  required DateTime today,
  double? currentKg,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.palette.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) {
      return _WeightLogSheet(
        userId: userId,
        today: today,
        currentKg: currentKg,
      );
    },
  );
}

class _WeightLogSheet extends ConsumerStatefulWidget {
  const _WeightLogSheet({
    required this.userId,
    required this.today,
    required this.currentKg,
  });

  final String userId;
  final DateTime today;
  final double? currentKg;

  @override
  ConsumerState<_WeightLogSheet> createState() => _WeightLogSheetState();
}

class _WeightLogSheetState extends ConsumerState<_WeightLogSheet> {
  late final TextEditingController _controller;
  bool _saving = false;
  String? _error;

  bool get _isUpdate => widget.currentKg != null;

  @override
  void initState() {
    super.initState();
    final current = widget.currentKg;
    _controller = TextEditingController(
      text: current == null ? '' : formatQuantity(current),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;

    final raw = _controller.text;
    final error = validateWeightInput(raw);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final weightKg = parseWeightInput(raw);
    if (weightKg == null) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    final writer = ref.read(syncWriterProvider);
    final trigger = ref.read(postWriteSyncTriggerProvider);
    try {
      await writer.upsertWeight(
        userId: widget.userId,
        loggedDate: widget.today,
        weightKg: weightKg,
      );
      trigger();
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      debugPrint('WeightLogSheet: save failed: $error');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Gagal menyimpan. Coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final labelStyle = TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: 14,
      height: 18 / 14,
      fontWeight: FontWeight.w600,
      color: palette.textSecondary,
    );
    InputBorder border(Color color, [double width = 2]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: color, width: width),
    );

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: viewInsets.bottom),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              key: const Key('weight-log-sheet'),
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
                              _isUpdate
                                  ? 'Perbarui berat hari ini'
                                  : 'Catat berat hari ini',
                              key: const Key('weight-sheet-title'),
                              style: AppTypography.h1Style(
                                palette.textPrimary,
                              ).copyWith(fontSize: 24, height: 28 / 24),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              formatDiaryDate(widget.today),
                              key: const Key('weight-sheet-date'),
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
                        key: const Key('weight-sheet-close'),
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
                  TextField(
                    key: const Key('weight-input'),
                    controller: _controller,
                    enabled: !_saving,
                    autofocus: true,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.done,
                    onChanged: (_) {
                      if (_error != null) {
                        setState(() => _error = null);
                      }
                    },
                    onSubmitted: (_) => unawaited(_save()),
                    style: TextStyle(
                      fontFamily: AppTypography.displayFontFamily,
                      fontSize: 28,
                      height: 32 / 28,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                      fontFeatures: AppTypography.tabularFigures,
                    ),
                    cursorColor: palette.textPrimary,
                    cursorWidth: 1.8,
                    decoration: InputDecoration(
                      labelText: 'Berat badan',
                      suffixText: 'kg',
                      filled: true,
                      fillColor: palette.surface,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 18,
                      ),
                      labelStyle: labelStyle,
                      floatingLabelStyle: labelStyle.copyWith(
                        color: palette.textPrimary,
                      ),
                      suffixStyle: labelStyle.copyWith(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                      border: border(
                        _error != null ? palette.danger : palette.textPrimary,
                      ),
                      enabledBorder: border(
                        _error != null ? palette.danger : palette.textPrimary,
                      ),
                      focusedBorder: border(
                        _error != null ? palette.danger : palette.textPrimary,
                        2.5,
                      ),
                      disabledBorder: border(palette.outline),
                      errorBorder: border(palette.danger),
                      focusedErrorBorder: border(palette.danger, 2.5),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      _error!,
                      key: const Key('weight-input-error'),
                      style: TextStyle(
                        fontFamily: AppTypography.fontFamily,
                        fontSize: 12,
                        height: 16 / 12,
                        fontWeight: FontWeight.w600,
                        color: palette.danger,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  PrimaryButton(
                    key: const Key('weight-save'),
                    label: _saving ? 'Menyimpan…' : 'Simpan',
                    icon: _saving ? null : Icons.check,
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
