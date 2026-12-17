import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/enums.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/app_card.dart';
import '../../../core/ui/food_thumbnail.dart';
import '../../../core/ui/motion.dart';
import '../../../core/ui/primary_button.dart';
import '../food_format.dart';
import '../food_models.dart';
import '../food_providers.dart';
import '../food_servings_fallback.dart';

/// Result returned by [showPortionSheet].
class PortionSheetResult {
  const PortionSheetResult._({this.entry, this.deleted = false});

  const PortionSheetResult.saved(Entry entry) : this._(entry: entry);

  const PortionSheetResult.deleted() : this._(deleted: true);

  /// The entry that was created or updated (null when deleted).
  final Entry? entry;

  /// Whether an existing entry was soft deleted.
  final bool deleted;
}

/// Scales a stored snapshot value proportionally when the quantity changes.
///
/// When [oldQty] is zero (corrupt legacy row) the value is returned unchanged
/// instead of producing infinity or NaN.
double scaleEntryNutrition({
  required double value,
  required double oldQty,
  required double newQty,
}) {
  if (oldQty <= 0 || !oldQty.isFinite) return value;
  return value * newQty / oldQty;
}

/// Opens the portion bottom sheet.
///
/// * **Add mode**: pass [food]; [initialMeal] and [loggedDate] preselected the
///   entry. Defaults to 100 g so a food can be logged in two taps.
/// * **Edit mode**: pass [entry] (and optionally the resolved [food] for its
///   serving units). Quantity changes scale the stored snapshot proportionally
///   and the row is saved with [SyncWriter.upsertEntry], preserving its id,
///   creation time and food reference. A delete action soft deletes the entry.
Future<PortionSheetResult?> showPortionSheet(
  BuildContext context, {
  required String userId,
  FoodItem? food,
  Entry? entry,
  required Meal initialMeal,
  required DateTime loggedDate,
  List<FoodServing>? servings,
  EntrySource source = EntrySource.manual,
}) {
  assert(
    entry != null || food != null,
    'showPortionSheet needs a food (add) or an entry (edit).',
  );

  return showModalBottomSheet<PortionSheetResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: context.palette.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) {
      final explicitServings = servings ?? food?.servings ?? const <FoodServing>[];
      final resolvedServings = explicitServings.isNotEmpty
          ? explicitServings
          : (food != null ? suggestIndonesianServings(food) : const <FoodServing>[]);
      return _PortionSheet(
        userId: userId,
        food: food,
        entry: entry,
        initialMeal: initialMeal,
        loggedDate: loggedDate,
        servings: resolvedServings,
        source: source,
      );
    },
  );
}

class _PortionUnit {
  const _PortionUnit({
    required this.label,
    required this.unitSuffix,
    required this.grams,
    required this.step,
    required this.min,
  });

  /// Chip label (`gram` or the serving label).
  final String label;

  /// Suffix shown next to the stepper value (`g` or the serving label).
  final String unitSuffix;

  /// Grams in one unit.
  final double grams;
  final double step;
  final double min;

  bool get isGram => label == 'gram';
}

const _gramUnit = _PortionUnit(
  label: 'gram',
  unitSuffix: 'g',
  grams: 1,
  step: 10,
  min: 10,
);

class _PortionSheet extends ConsumerStatefulWidget {
  const _PortionSheet({
    required this.userId,
    required this.food,
    required this.entry,
    required this.initialMeal,
    required this.loggedDate,
    required this.servings,
    required this.source,
  });

  final String userId;
  final FoodItem? food;
  final Entry? entry;
  final Meal initialMeal;
  final DateTime loggedDate;
  final List<FoodServing> servings;

  /// Source recorded on new entries (`manual`, `barcode` or `ai`).
  final EntrySource source;

  @override
  ConsumerState<_PortionSheet> createState() => _PortionSheetState();
}

class _PortionSheetState extends ConsumerState<_PortionSheet> {
  /// Manual gram entry and the portion stepper both validate against 1..5000 g.
  static const int _minGrams = 1;
  static const int _maxGrams = 5000;

  late final List<_PortionUnit> _units;
  late Meal _meal;
  int _selectedUnit = 0;
  late double _quantity;
  bool _saving = false;
  String? _error;

  final TextEditingController _gramController = TextEditingController();
  final FocusNode _gramFocus = FocusNode();
  bool _editingGrams = false;
  String? _gramInputError;

  bool get _isEdit => widget.entry != null;

  @override
  void initState() {
    super.initState();
    _units = [
      _gramUnit,
      for (final serving in widget.servings)
        _PortionUnit(
          label: serving.label,
          unitSuffix: serving.label,
          grams: serving.grams,
          step: 0.5,
          min: 0.5,
        ),
    ];

    final entry = widget.entry;
    if (entry != null) {
      _meal = entry.meal;
      _quantity = entry.qtyG;
      final label = entry.portionLabel;
      if (label != null) {
        for (var i = 1; i < _units.length; i++) {
          final units = entry.qtyG / _units[i].grams;
          if (label.endsWith(' ${_units[i].label}') && units >= 0.5) {
            _selectedUnit = i;
            _quantity = _roundToStep(units, 0.5);
            break;
          }
        }
      }
    } else {
      _meal = widget.initialMeal;
      _quantity = 100;
    }
  }

  @override
  void dispose() {
    _gramController.dispose();
    _gramFocus.dispose();
    super.dispose();
  }

  static double _roundToStep(double value, double step) {
    if (step <= 0) return value;
    return (value / step).round() * step;
  }

  _PortionUnit get _unit => _units[_selectedUnit];

  double get _grams => _quantity * _unit.grams;

  bool get _isValid =>
      _quantity > 0 &&
      _grams >= _minGrams &&
      _grams <= _maxGrams &&
      _gramInputError == null;

  String? _gramValidationError(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'Jumlah gram wajib diisi.';
    final value = int.tryParse(trimmed);
    if (value == null) return 'Masukkan angka gram yang valid.';
    if (value < _minGrams) return 'Jumlah gram minimal 1 g.';
    if (value > _maxGrams) return 'Jumlah gram maksimal 5.000 g.';
    return null;
  }

  int? _parseGramText(String raw) => int.tryParse(raw.trim());

  String get _portionLabel {
    if (_unit.isGram) return formatGrams(_grams);
    return '${formatQuantity(_quantity)} ${_unit.label}';
  }

  String get _name =>
      widget.entry?.nameSnapshot ?? widget.food?.name ?? 'Makanan';

  double get _kcalPer100 {
    final food = widget.food;
    if (food != null) return food.kcal100g;
    final entry = widget.entry;
    if (entry != null && entry.qtyG > 0) return entry.kcal / entry.qtyG * 100;
    return entry?.kcal ?? 0;
  }

  // Live preview: in edit mode the stored snapshot is scaled proportionally so
  // the preview matches exactly what gets saved.
  double _preview(double Function(Entry entry) fromEntry, double per100) {
    final entry = widget.entry;
    if (entry != null) {
      return scaleEntryNutrition(
        value: fromEntry(entry),
        oldQty: entry.qtyG,
        newQty: _grams,
      );
    }
    return per100 * _grams / 100;
  }

  double get _previewKcal => _preview((e) => e.kcal, _kcalPer100);

  double get _previewProtein =>
      _preview((e) => e.protein, widget.food?.protein100g ?? 0);

  double get _previewCarb =>
      _preview((e) => e.carb, widget.food?.carb100g ?? 0);

  double get _previewFat => _preview((e) => e.fat, widget.food?.fat100g ?? 0);

  double? get _previewFiber {
    final fiber100g = widget.food?.fiber100g;
    if (fiber100g == null) return null;
    return fiber100g * _grams / 100;
  }

  void _startGramEdit() {
    if (_saving || !_unit.isGram) return;
    final text = _grams.round().toString();
    setState(() {
      _editingGrams = true;
      _gramInputError = null;
      _error = null;
      _gramController.value = TextEditingValue(
        text: text,
        selection: TextSelection(baseOffset: 0, extentOffset: text.length),
      );
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editingGrams) _gramFocus.requestFocus();
    });
  }

  void _onGramChanged(String raw) {
    if (!_editingGrams) return;
    final error = _gramValidationError(raw);
    final parsed = _parseGramText(raw);
    setState(() {
      _gramInputError = error;
      _quantity = parsed == null ? 0 : parsed.toDouble();
      _error = null;
    });
  }

  void _confirmGramInput() {
    if (!_editingGrams) return;
    final raw = _gramController.text;
    final error = _gramValidationError(raw);
    if (error != null) {
      final parsed = _parseGramText(raw);
      setState(() {
        _gramInputError = error;
        _quantity = parsed == null ? 0 : parsed.toDouble();
        _error = null;
      });
      return;
    }
    final parsed = _parseGramText(raw)!;
    setState(() {
      _quantity = parsed.toDouble();
      _gramInputError = null;
      _editingGrams = false;
      _error = null;
    });
    _gramFocus.unfocus();
  }

  void _changeQuantity(double direction) {
    if (_saving) return;
    if (_editingGrams) {
      final error = _gramValidationError(_gramController.text);
      if (error != null) {
        setState(() => _gramInputError = error);
        return;
      }
      _gramFocus.unfocus();
    }
    final unit = _unit;
    var next = _quantity + direction * unit.step;
    if (direction < 0 && next < unit.min) {
      // Stepper still clamps to its own minimum (10 g for grams), but a lower
      // manually typed amount is not bumped upwards by pressing minus.
      next = _quantity < unit.min ? _quantity : unit.min;
    }
    if (next < 0) next = 0;
    final maxQty = _maxGrams / unit.grams;
    if (next > maxQty) {
      next = (maxQty / unit.step).floor() * unit.step;
    }
    next = (next * 100).round() / 100;
    HapticFeedback.selectionClick();
    setState(() {
      _quantity = next;
      _editingGrams = false;
      _gramInputError = null;
      _error = null;
    });
  }

  void _applyPreset(double qty) {
    if (_saving) return;
    HapticFeedback.selectionClick();
    if (_editingGrams) {
      _gramFocus.unfocus();
    }
    setState(() {
      _quantity = qty;
      _editingGrams = false;
      _gramInputError = null;
      _error = null;
    });
  }

  void _selectUnit(int index) {
    if (_saving || index == _selectedUnit) return;
    if (_editingGrams) {
      final error = _gramValidationError(_gramController.text);
      if (error != null) {
        setState(() => _gramInputError = error);
        return;
      }
      _gramFocus.unfocus();
    }
    final target = _units[index];
    final grams = _grams;
    double next;
    if (grams > 0) {
      next = _roundToStep(grams / target.grams, target.step);
      if (next < target.min) next = target.min;
    } else {
      next = target.min;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _selectedUnit = index;
      _quantity = (next * 100).round() / 100;
      _editingGrams = false;
      _gramInputError = null;
      _error = null;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_unit.isGram && _editingGrams) {
      final raw = _gramController.text;
      final error = _gramValidationError(raw);
      if (error != null) {
        final parsed = _parseGramText(raw);
        setState(() {
          _gramInputError = error;
          _quantity = parsed == null ? 0 : parsed.toDouble();
          _error = null;
        });
        return;
      }
      final parsed = _parseGramText(raw);
      if (parsed != null) _quantity = parsed.toDouble();
      _editingGrams = false;
      _gramInputError = null;
      _gramFocus.unfocus();
    }
    if (!_isValid) {
      final message = _grams > _maxGrams
          ? 'Porsi maksimal 5.000 g.'
          : 'Porsi minimal 1 g.';
      setState(() {
        if (_unit.isGram && _gramInputError != null) {
          _error = null;
        } else {
          _error = message;
        }
      });
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final writer = ref.read(syncWriterProvider);
    final trigger = ref.read(postWriteSyncTriggerProvider);
    final qtyG = _grams;
    final portionLabel = _portionLabel;

    try {
      final Entry saved;
      final existing = widget.entry;
      if (existing != null) {
        saved = await writer.upsertEntry(
          existing
              .toCompanion(false)
              .copyWith(
                qtyG: Value(qtyG),
                kcal: Value(
                  scaleEntryNutrition(
                    value: existing.kcal,
                    oldQty: existing.qtyG,
                    newQty: qtyG,
                  ),
                ),
                protein: Value(
                  scaleEntryNutrition(
                    value: existing.protein,
                    oldQty: existing.qtyG,
                    newQty: qtyG,
                  ),
                ),
                carb: Value(
                  scaleEntryNutrition(
                    value: existing.carb,
                    oldQty: existing.qtyG,
                    newQty: qtyG,
                  ),
                ),
                fat: Value(
                  scaleEntryNutrition(
                    value: existing.fat,
                    oldQty: existing.qtyG,
                    newQty: qtyG,
                  ),
                ),
                meal: Value(_meal),
                portionLabel: Value(portionLabel),
              ),
        );
      } else {
        final food = widget.food!;
        saved = await writer.addEntry(
          userId: widget.userId,
          name: food.name,
          kcal100g: food.kcal100g,
          protein100g: food.protein100g,
          carb100g: food.carb100g,
          fat100g: food.fat100g,
          qtyG: qtyG,
          meal: _meal,
          loggedDate: widget.loggedDate,
          foodType: food.foodType,
          foodId: food.foodId,
          portionLabel: portionLabel,
          source: widget.source,
        );
      }
      trigger();
      if (!mounted) return;
      Navigator.of(context).pop(PortionSheetResult.saved(saved));
    } catch (error) {
      debugPrint('PortionSheet: save failed: $error');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Gagal menyimpan. Coba lagi.';
      });
    }
  }

  Future<void> _delete() async {
    final entry = widget.entry;
    if (entry == null || _saving) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus catatan?'),
        content: Text(
          '${entry.nameSnapshot} akan dihapus dari catatan hari ini.',
        ),
        actions: [
          TextButton(
            key: const Key('portion-delete-cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            key: const Key('portion-delete-confirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: context.palette.danger,
            ),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    final writer = ref.read(syncWriterProvider);
    final trigger = ref.read(postWriteSyncTriggerProvider);
    try {
      await writer.softDeleteEntry(entry.id);
      trigger();
      if (!mounted) return;
      Navigator.of(context).pop(const PortionSheetResult.deleted());
    } catch (error) {
      debugPrint('PortionSheet: delete failed: $error');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Gagal menghapus. Coba lagi.';
      });
    }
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
              key: const Key('portion-sheet'),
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
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FoodThumbnail(
                        name: _name,
                        category: widget.food?.category,
                        imageUrl: widget.food?.imageUrl,
                        size: 56,
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _name,
                              key: const Key('portion-food-name'),
                              style: AppTypography.h1Style(palette.textPrimary),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              '${formatKcal(_kcalPer100)} / 100 g',
                              style: textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: const Key('portion-close'),
                        tooltip: 'Tutup',
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(context).pop(),
                        color: palette.textSecondary,
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text('Porsi', style: textTheme.titleMedium),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      for (var i = 0; i < _units.length; i++)
                        ChoiceChip(
                          key: Key('portion-unit-${_units[i].label}'),
                          label: Text(_units[i].label),
                          selected: _selectedUnit == i,
                          onSelected: _saving ? null : (_) => _selectUnit(i),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton.outlined(
                        key: const Key('portion-decrement'),
                        tooltip: 'Kurangi porsi',
                        onPressed: _saving ? null : () => _changeQuantity(-1),
                        style: IconButton.styleFrom(
                          backgroundColor: palette.surface,
                          foregroundColor: palette.textPrimary,
                          disabledForegroundColor: palette.textSecondary
                              .withValues(alpha: 0.4),
                          side: BorderSide(
                            color: _saving
                                ? palette.outline
                                : palette.borderStrong,
                            width: AppBorderWidth.regular,
                          ),
                        ),
                        icon: const Icon(Icons.remove),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            if (_editingGrams)
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Expanded(
                                    child: TextField(
                                      key: const Key('portion-quantity-input'),
                                      controller: _gramController,
                                      focusNode: _gramFocus,
                                      autofocus: true,
                                      enabled: !_saving,
                                      keyboardType: TextInputType.number,
                                      inputFormatters: [
                                        FilteringTextInputFormatter.digitsOnly,
                                      ],
                                      textInputAction: TextInputAction.done,
                                      textAlign: TextAlign.center,
                                      style: textTheme.headlineSmall?.copyWith(
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                      onChanged: _onGramChanged,
                                      onSubmitted: (_) => _confirmGramInput(),
                                      decoration: InputDecoration(
                                        isCollapsed: true,
                                        filled: false,
                                        hintText: '100',
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                              vertical: 6,
                                            ),
                                        border: UnderlineInputBorder(
                                          borderSide: BorderSide(
                                            color: palette.outline,
                                          ),
                                        ),
                                        enabledBorder: UnderlineInputBorder(
                                          borderSide: BorderSide(
                                            color: palette.outline,
                                          ),
                                        ),
                                        focusedBorder: UnderlineInputBorder(
                                          borderSide: BorderSide(
                                            color: palette.textPrimary,
                                            width: 2,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: AppSpacing.xs),
                                  Text(
                                    'g',
                                    style: textTheme.titleMedium?.copyWith(
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                  IconButton(
                                    key: const Key('portion-quantity-confirm'),
                                    tooltip: 'Selesai',
                                    onPressed: _saving
                                        ? null
                                        : _confirmGramInput,
                                    color: palette.textPrimary,
                                    icon: const Icon(Icons.check_rounded),
                                  ),
                                ],
                              )
                            else
                              Semantics(
                                button: _unit.isGram,
                                label: _unit.isGram ? 'Ubah jumlah gram' : null,
                                child: InkWell(
                                  key: const Key('portion-quantity-edit'),
                                  onTap: _unit.isGram && !_saving
                                      ? _startGramEdit
                                      : null,
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.sm,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.baseline,
                                      textBaseline: TextBaseline.alphabetic,
                                      children: [
                                        Text(
                                          formatQuantity(_quantity),
                                          key: const Key('portion-quantity'),
                                          style: textTheme.displaySmall
                                              ?.copyWith(
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                        ),
                                        const SizedBox(width: AppSpacing.xs),
                                        Text(
                                          _unit.unitSuffix,
                                          style: textTheme.titleMedium
                                              ?.copyWith(
                                                color: palette.textSecondary,
                                              ),
                                        ),
                                        if (_unit.isGram) ...[
                                          const SizedBox(width: 6),
                                          Icon(
                                            Icons.edit_outlined,
                                            size: 16,
                                            color: palette.textSecondary,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            if (!_unit.isGram)
                              Text(
                                '≈ ${formatGrams(_grams)}',
                                style: textTheme.bodySmall,
                              ),
                            if (_gramInputError != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                _gramInputError!,
                                key: const Key('portion-gram-error'),
                                textAlign: TextAlign.center,
                                style: textTheme.bodySmall?.copyWith(
                                  color: palette.danger,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      IconButton.outlined(
                        key: const Key('portion-increment'),
                        tooltip: 'Tambah porsi',
                        onPressed: _saving ? null : () => _changeQuantity(1),
                        style: IconButton.styleFrom(
                          backgroundColor: palette.surface,
                          foregroundColor: palette.textPrimary,
                          disabledForegroundColor: palette.textSecondary
                              .withValues(alpha: 0.4),
                          side: BorderSide(
                            color: _saving
                                ? palette.outline
                                : palette.borderStrong,
                            width: AppBorderWidth.regular,
                          ),
                        ),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    key: const Key('portion-presets'),
                    alignment: WrapAlignment.center,
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xs,
                    children: [
                      for (final preset in (_unit.isGram
                          ? const <double>[50, 100, 150, 200]
                          : const <double>[0.5, 1, 1.5, 2]))
                        ChoiceChip(
                          key: Key(
                            'portion-preset-${preset == preset.roundToDouble() ? preset.round() : preset}',
                          ),
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            _unit.isGram
                                ? '${preset.round()} g'
                                : formatQuantity(preset),
                          ),
                          selected: (_quantity - preset).abs() < 0.01,
                          onSelected: _saving
                              ? null
                              : (_) => _applyPreset(preset),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppCard(
                    backgroundColor: palette.primaryContainer,
                    borderColor: palette.borderStrong,
                    borderWidth: AppBorderWidth.regular,
                    shadowOffset: 3,
                    radius: AppRadius.md,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnimatedCountText(
                          value: _previewKcal,
                          format: (v) => 'Total: ${formatKcal(v)}',
                          textKey: const Key('portion-total'),
                          style: AppTypography.h1Style(palette.primaryText),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'P ${formatQuantity(_previewProtein)} g · '
                          'K ${formatQuantity(_previewCarb)} g · '
                          'L ${formatQuantity(_previewFat)} g',
                          key: const Key('portion-macros'),
                          style: textTheme.bodySmall,
                        ),
                        if (_previewFiber != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Serat ${formatQuantity(_previewFiber!)} g',
                            key: const Key('portion-fiber'),
                            style: textTheme.bodySmall?.copyWith(
                              color: palette.success,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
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
                          key: Key('portion-meal-${meal.name}'),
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
                      key: const Key('portion-error'),
                      style: textTheme.bodySmall?.copyWith(
                        color: palette.danger,
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  PrimaryButton(
                    key: const Key('portion-save'),
                    label: _saving ? 'Menyimpan…' : 'Simpan',
                    icon: _saving ? null : Icons.check,
                    onPressed: _saving ? null : _save,
                  ),
                  if (_isEdit) ...[
                    const SizedBox(height: AppSpacing.sm),
                    TextButton.icon(
                      key: const Key('portion-delete'),
                      onPressed: _saving ? null : _delete,
                      style: TextButton.styleFrom(
                        foregroundColor: palette.danger,
                        minimumSize: const Size(48, 48),
                      ),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Hapus catatan'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
