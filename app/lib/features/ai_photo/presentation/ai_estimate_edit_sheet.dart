import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/primary_button.dart';
import '../../foods/food_format.dart';
import '../ai_photo_models.dart';

/// Opens the Fuel bottom sheet for editing the per-100 g nutrition estimate of
/// an AI-estimated candidate. Returns the edited estimate, or `null` when the
/// user cancels or dismisses the sheet.
Future<AiNutritionEstimate?> showAiEstimateEditSheet(
  BuildContext context, {
  required String foodName,
  required AiNutritionEstimate initial,
}) {
  return showModalBottomSheet<AiNutritionEstimate>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.palette.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) =>
        _AiEstimateEditSheet(foodName: foodName, initial: initial),
  );
}

class _AiEstimateEditSheet extends StatefulWidget {
  const _AiEstimateEditSheet({required this.foodName, required this.initial});

  final String foodName;
  final AiNutritionEstimate initial;

  @override
  State<_AiEstimateEditSheet> createState() => _AiEstimateEditSheetState();
}

class _AiEstimateEditSheetState extends State<_AiEstimateEditSheet> {
  late final TextEditingController _kcalController = TextEditingController(
    text: formatQuantity(widget.initial.kcal100g),
  );
  late final TextEditingController _proteinController = TextEditingController(
    text: formatQuantity(widget.initial.protein100g),
  );
  late final TextEditingController _carbController = TextEditingController(
    text: formatQuantity(widget.initial.carb100g),
  );
  late final TextEditingController _fatController = TextEditingController(
    text: formatQuantity(widget.initial.fat100g),
  );

  String? _kcalError;
  String? _proteinError;
  String? _carbError;
  String? _fatError;

  @override
  void dispose() {
    _kcalController.dispose();
    _proteinController.dispose();
    _carbController.dispose();
    _fatController.dispose();
    super.dispose();
  }

  static double? _parseNumber(String raw) {
    final normalized = raw.trim().replaceAll(',', '.');
    if (normalized.isEmpty) return null;
    final value = double.tryParse(normalized);
    if (value == null || !value.isFinite) return null;
    return value;
  }

  static String? _validateKcal(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Kalori wajib diisi.';
    final value = _parseNumber(trimmed);
    if (value == null) return 'Kalori harus berupa angka.';
    if (value <= 0) return 'Kalori harus lebih dari 0.';
    return null;
  }

  static String? _validateMacro(String raw, String label) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '$label wajib diisi.';
    final value = _parseNumber(trimmed);
    if (value == null || value < 0) {
      return '$label harus berupa angka 0 atau lebih.';
    }
    return null;
  }

  void _save() {
    final kcalError = _validateKcal(_kcalController.text);
    final proteinError = _validateMacro(_proteinController.text, 'Protein');
    final carbError = _validateMacro(_carbController.text, 'Karbo');
    final fatError = _validateMacro(_fatController.text, 'Lemak');

    if (kcalError != null ||
        proteinError != null ||
        carbError != null ||
        fatError != null) {
      setState(() {
        _kcalError = kcalError;
        _proteinError = proteinError;
        _carbError = carbError;
        _fatError = fatError;
      });
      return;
    }

    Navigator.of(context).pop(
      AiNutritionEstimate(
        kcal100g: _parseNumber(_kcalController.text)!,
        protein100g: _parseNumber(_proteinController.text)!,
        carb100g: _parseNumber(_carbController.text)!,
        fat100g: _parseNumber(_fatController.text)!,
      ),
    );
  }

  InputDecoration _decoration({
    required String label,
    required String suffixText,
    String? errorText,
  }) {
    return InputDecoration(
      labelText: label,
      suffixText: suffixText,
      errorText: errorText,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
    );
  }

  Widget _numberField({
    required Key key,
    required TextEditingController controller,
    required String label,
    required String suffixText,
    required String? errorText,
    required VoidCallback onChanged,
  }) {
    return TextField(
      key: key,
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: TextInputAction.next,
      onChanged: (_) => onChanged(),
      decoration: _decoration(
        label: label,
        suffixText: suffixText,
        errorText: errorText,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final viewInsets = MediaQuery.viewInsetsOf(context);

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: viewInsets.bottom),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              key: const Key('ai-estimate-sheet'),
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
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
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Edit estimasi gizi',
                          style: AppTypography.h1Style(palette.textPrimary),
                        ),
                      ),
                      IconButton(
                        key: const Key('ai-estimate-close'),
                        tooltip: 'Tutup',
                        onPressed: () => Navigator.of(context).pop(),
                        color: palette.textSecondary,
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  Text(
                    widget.foodName,
                    key: const Key('ai-estimate-food-name'),
                    style: textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Nilai gizi per 100 g. Koma atau titik diterima.',
                    style: textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  _numberField(
                    key: const Key('ai-estimate-kcal'),
                    controller: _kcalController,
                    label: 'Kalori',
                    suffixText: 'kkal/100 g',
                    errorText: _kcalError,
                    onChanged: () {
                      if (_kcalError != null) {
                        setState(() => _kcalError = null);
                      }
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _numberField(
                    key: const Key('ai-estimate-protein'),
                    controller: _proteinController,
                    label: 'Protein',
                    suffixText: 'g/100 g',
                    errorText: _proteinError,
                    onChanged: () {
                      if (_proteinError != null) {
                        setState(() => _proteinError = null);
                      }
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _numberField(
                    key: const Key('ai-estimate-carb'),
                    controller: _carbController,
                    label: 'Karbo',
                    suffixText: 'g/100 g',
                    errorText: _carbError,
                    onChanged: () {
                      if (_carbError != null) {
                        setState(() => _carbError = null);
                      }
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _numberField(
                    key: const Key('ai-estimate-fat'),
                    controller: _fatController,
                    label: 'Lemak',
                    suffixText: 'g/100 g',
                    errorText: _fatError,
                    onChanged: () {
                      if (_fatError != null) {
                        setState(() => _fatError = null);
                      }
                    },
                  ),
                  if (_kcalError != null ||
                      _proteinError != null ||
                      _carbError != null ||
                      _fatError != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Periksa kembali nilai gizi yang ditandai.',
                      key: const Key('ai-estimate-error'),
                      style: textTheme.bodySmall?.copyWith(
                        color: palette.danger,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  PrimaryButton(
                    key: const Key('ai-estimate-save'),
                    label: 'Simpan',
                    icon: Icons.check,
                    onPressed: _save,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextButton(
                    key: const Key('ai-estimate-cancel'),
                    onPressed: () => Navigator.of(context).pop(),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    child: const Text('Batal'),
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
