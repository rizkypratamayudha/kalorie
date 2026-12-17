import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/enums.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/primary_button.dart';
import '../food_format.dart';
import '../food_providers.dart';

/// Opens a bottom sheet for logging raw calories (with optional name & macros)
/// without creating a custom food item.
///
/// Saves directly to `entries` via [SyncWriter.addEntry] with `foodId: null`
/// and `portionLabel: 'Catat cepat'`, so the entry syncs seamlessly and works
/// offline. Returns the saved [Entry] or `null` if cancelled.
Future<Entry?> showQuickCalorieSheet(
  BuildContext context, {
  required String userId,
  required Meal initialMeal,
  required DateTime loggedDate,
}) {
  return showModalBottomSheet<Entry>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.palette.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => _QuickCalorieSheet(
      userId: userId,
      initialMeal: initialMeal,
      loggedDate: loggedDate,
    ),
  );
}

class _QuickCalorieSheet extends ConsumerStatefulWidget {
  const _QuickCalorieSheet({
    required this.userId,
    required this.initialMeal,
    required this.loggedDate,
  });

  final String userId;
  final Meal initialMeal;
  final DateTime loggedDate;

  @override
  ConsumerState<_QuickCalorieSheet> createState() => _QuickCalorieSheetState();
}

class _QuickCalorieSheetState extends ConsumerState<_QuickCalorieSheet> {
  static const double _maxKcal = 5000;
  static const double _maxMacroG = 500;

  final _nameController = TextEditingController();
  final _kcalController = TextEditingController();
  final _proteinController = TextEditingController();
  final _carbController = TextEditingController();
  final _fatController = TextEditingController();

  late Meal _meal;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _meal = widget.initialMeal;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _kcalController.dispose();
    _proteinController.dispose();
    _carbController.dispose();
    _fatController.dispose();
    super.dispose();
  }

  double? _parseNumber(String raw) {
    final trimmed = raw.trim().replaceAll(',', '.');
    if (trimmed.isEmpty) return null;
    final value = double.tryParse(trimmed);
    if (value == null || !value.isFinite) return null;
    return value;
  }

  Future<void> _save() async {
    if (_saving) return;

    final kcal = _parseNumber(_kcalController.text);
    if (kcal == null || kcal <= 0 || kcal > _maxKcal) {
      setState(() => _error = 'Masukkan kalori antara 1 sampai 5.000 kkal.');
      return;
    }

    double parseOptionalMacro(TextEditingController ctrl, String fieldName) {
      if (ctrl.text.trim().isEmpty) return 0;
      final parsed = _parseNumber(ctrl.text);
      if (parsed == null || parsed < 0 || parsed > _maxMacroG) {
        throw FormatException(
          '$fieldName harus antara 0 sampai 500 g.',
        );
      }
      return parsed;
    }

    final double protein;
    final double carb;
    final double fat;
    try {
      protein = parseOptionalMacro(_proteinController, 'Protein');
      carb = parseOptionalMacro(_carbController, 'Karbohidrat');
      fat = parseOptionalMacro(_fatController, 'Lemak');
    } on FormatException catch (e) {
      setState(() => _error = e.message);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final name = _nameController.text.trim().isEmpty
        ? 'Kalori cepat'
        : _nameController.text.trim();
    final writer = ref.read(syncWriterProvider);
    final trigger = ref.read(postWriteSyncTriggerProvider);

    try {
      // `qtyG: 100` stores the entered totals 1:1 with `*_100g`.
      final saved = await writer.addEntry(
        userId: widget.userId,
        name: name,
        kcal100g: kcal,
        protein100g: protein,
        carb100g: carb,
        fat100g: fat,
        qtyG: 100,
        meal: _meal,
        loggedDate: widget.loggedDate,
        foodType: FoodType.user,
        foodId: null,
        portionLabel: 'Catat cepat',
        source: EntrySource.manual,
      );
      trigger();
      if (!mounted) return;
      Navigator.of(context).pop(saved);
    } catch (error) {
      debugPrint('QuickCalorieSheet: save failed: $error');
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
    final textTheme = Theme.of(context).textTheme;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final numberFormatters = <TextInputFormatter>[
      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
    ];

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: viewInsets.bottom),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              key: const Key('quick-calorie-sheet'),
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
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Catat kalori cepat',
                              style: AppTypography.h1Style(palette.textPrimary),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Langsung masukkan estimasi kalori tanpa cari makanan.',
                              style: textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: const Key('quick-calorie-close'),
                        tooltip: 'Tutup',
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  TextField(
                    key: const Key('quick-calorie-kcal'),
                    controller: _kcalController,
                    autofocus: true,
                    enabled: !_saving,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: numberFormatters,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Kalori (kkal) *',
                      hintText: 'Contoh: 350',
                      suffixText: 'kkal',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    key: const Key('quick-calorie-name'),
                    controller: _nameController,
                    enabled: !_saving,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    maxLength: 80,
                    decoration: const InputDecoration(
                      labelText: 'Catatan / nama (opsional)',
                      hintText: 'Contoh: Makan prasmanan',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'MAKRO OPSIONAL (GRAM)',
                    style: AppTypography.sectionLabelStyle(
                      palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('quick-calorie-protein'),
                          controller: _proteinController,
                          enabled: !_saving,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: numberFormatters,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Protein',
                            suffixText: 'g',
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: TextField(
                          key: const Key('quick-calorie-carb'),
                          controller: _carbController,
                          enabled: !_saving,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: numberFormatters,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Karbo',
                            suffixText: 'g',
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: TextField(
                          key: const Key('quick-calorie-fat'),
                          controller: _fatController,
                          enabled: !_saving,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: numberFormatters,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _save(),
                          decoration: const InputDecoration(
                            labelText: 'Lemak',
                            suffixText: 'g',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text('Waktu makan', style: textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      for (final meal in Meal.values)
                        ChoiceChip(
                          key: Key('quick-calorie-meal-${meal.name}'),
                          label: Text(mealLabel(meal)),
                          selected: _meal == meal,
                          onSelected: _saving
                              ? null
                              : (_) => setState(() => _meal = meal),
                        ),
                    ],
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      _error!,
                      key: const Key('quick-calorie-error'),
                      style: textTheme.bodySmall?.copyWith(
                        color: palette.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  PrimaryButton(
                    key: const Key('quick-calorie-save'),
                    label: _saving ? 'Menyimpan…' : 'Simpan kalori',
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
