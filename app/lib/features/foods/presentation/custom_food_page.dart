import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/db_dates.dart';
import '../../../core/db/db_providers.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/primary_button.dart';
import '../../onboarding/onboarding_providers.dart';
import '../food_format.dart';
import '../food_models.dart';
import '../food_providers.dart';

/// Custom food form (`/catat/custom`).
///
/// Creates a `foods_user` row owned by the signed-in user with nutrition per
/// 100 g and optional household servings, saved through `SyncWriter` so the
/// outbox row is written in the same transaction. All fields are validated
/// locally with Indonesian inline messages.
///
/// Optional route query values prefill the create form (`name`, `barcode`,
/// `kcal`, `protein`, `carb`, `fat`, `fiber`). When `foodId` is present the
/// page edits that user food instead: fields load from the local row and
/// saving updates the same id (with a delete action that soft deletes it).
class CustomFoodPage extends ConsumerStatefulWidget {
  const CustomFoodPage({
    super.key,
    this.foodId,
    this.initialName,
    this.initialBarcode,
    this.initialKcal,
    this.initialProtein,
    this.initialCarb,
    this.initialFat,
    this.initialFiber,
  });

  /// Id of an existing user food to edit; `null` creates a new food.
  final String? foodId;

  final String? initialName;
  final String? initialBarcode;
  final String? initialKcal;
  final String? initialProtein;
  final String? initialCarb;
  final String? initialFat;
  final String? initialFiber;

  @override
  ConsumerState<CustomFoodPage> createState() => _CustomFoodPageState();
}

class _ServingRow {
  _ServingRow()
    : labelController = TextEditingController(),
      gramsController = TextEditingController();

  final TextEditingController labelController;
  final TextEditingController gramsController;
  String? labelError;
  String? gramsError;

  void dispose() {
    labelController.dispose();
    gramsController.dispose();
  }
}

class _CustomFoodPageState extends ConsumerState<CustomFoodPage> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _kcalController = TextEditingController();
  final TextEditingController _proteinController = TextEditingController();
  final TextEditingController _carbController = TextEditingController();
  final TextEditingController _fatController = TextEditingController();
  final TextEditingController _fiberController = TextEditingController();
  final List<_ServingRow> _servings = [];

  String? _nameError;
  String? _kcalError;
  String? _proteinError;
  String? _carbError;
  String? _fatError;
  String? _fiberError;
  String? _saveError;
  bool _saving = false;

  String? _barcode;
  FoodUser? _existing;
  bool _loadingExisting = false;

  bool get _isEditing => widget.foodId != null && widget.foodId!.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _barcode = widget.initialBarcode;
    _nameController.text = widget.initialName ?? '';
    _kcalController.text = widget.initialKcal ?? '';
    _proteinController.text = widget.initialProtein ?? '';
    _carbController.text = widget.initialCarb ?? '';
    _fatController.text = widget.initialFat ?? '';
    _fiberController.text = widget.initialFiber ?? '';

    if (_isEditing) {
      _loadingExisting = true;
      unawaited(_loadExisting(widget.foodId!));
    }
  }

  Future<void> _loadExisting(String id) async {
    try {
      final userId = ref.read(currentUserIdProvider);
      final row = await ref.read(appDatabaseProvider).foodDao.userFoodById(id);
      if (!mounted) return;
      if (row == null ||
          row.deletedAt != null ||
          (userId != null && row.userId != userId)) {
        setState(() {
          _loadingExisting = false;
          _saveError = 'Makanan tidak ditemukan.';
        });
        return;
      }
      setState(() {
        _existing = row;
        _barcode = row.barcode;
        _nameController.text = row.name;
        _kcalController.text = formatQuantity(row.kcal_100g);
        _proteinController.text = formatQuantity(row.protein_100g);
        _carbController.text = formatQuantity(row.carb_100g);
        _fatController.text = formatQuantity(row.fat_100g);
        final fiber = row.fiber_100g;
        _fiberController.text = fiber == null ? '' : formatQuantity(fiber);
        for (final serving in _servings) {
          serving.dispose();
        }
        _servings.clear();
        for (final serving in parseServings(row.servings)) {
          final servingRow = _ServingRow()
            ..labelController.text = serving.label
            ..gramsController.text = formatQuantity(serving.grams);
          _servings.add(servingRow);
        }
        _loadingExisting = false;
      });
    } catch (error) {
      debugPrint('CustomFood: load failed: $error');
      if (!mounted) return;
      setState(() {
        _loadingExisting = false;
        _saveError = 'Gagal memuat makanan. Coba lagi.';
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _kcalController.dispose();
    _proteinController.dispose();
    _carbController.dispose();
    _fatController.dispose();
    _fiberController.dispose();
    for (final row in _servings) {
      row.dispose();
    }
    super.dispose();
  }

  static double? _parseNumber(String raw) {
    final normalized = raw.trim().replaceAll(',', '.');
    if (normalized.isEmpty) return null;
    final value = double.tryParse(normalized);
    if (value == null || !value.isFinite) return null;
    return value;
  }

  static String? _optionalNumberError(String raw, String label) {
    if (raw.trim().isEmpty) return null;
    final value = _parseNumber(raw);
    if (value == null || value < 0) {
      return '$label harus berupa angka 0 atau lebih.';
    }
    return null;
  }

  void _addServing() {
    if (_saving) return;
    setState(() => _servings.add(_ServingRow()));
  }

  void _removeServing(int index) {
    if (_saving) return;
    setState(() {
      final removed = _servings.removeAt(index);
      removed.dispose();
    });
  }

  bool _validate() {
    final name = _nameController.text.trim();
    final kcalRaw = _kcalController.text;
    final kcal = _parseNumber(kcalRaw);

    final String? nameError;
    if (name.isEmpty) {
      nameError = 'Nama wajib diisi.';
    } else {
      nameError = null;
    }

    final String? kcalError;
    if (kcalRaw.trim().isEmpty) {
      kcalError = 'Kalori wajib diisi.';
    } else if (kcal == null || kcal < 0) {
      kcalError = 'Kalori harus berupa angka 0 atau lebih.';
    } else {
      kcalError = null;
    }

    final proteinError = _optionalNumberError(
      _proteinController.text,
      'Protein',
    );
    final carbError = _optionalNumberError(_carbController.text, 'Karbo');
    final fatError = _optionalNumberError(_fatController.text, 'Lemak');
    final fiberError = _optionalNumberError(_fiberController.text, 'Serat');

    // Every added serving row must have a label and grams > 0.
    var servingsValid = true;
    for (final row in _servings) {
      final label = row.labelController.text.trim();
      final gramsRaw = row.gramsController.text.trim();

      final String? labelError;
      if (label.isEmpty) {
        labelError = 'Label porsi wajib diisi.';
      } else {
        labelError = null;
      }

      final String? gramsError;
      final grams = _parseNumber(gramsRaw);
      if (gramsRaw.isEmpty) {
        gramsError = 'Gram porsi wajib diisi.';
      } else if (grams == null || grams <= 0) {
        gramsError = 'Gram porsi harus lebih dari 0.';
      } else {
        gramsError = null;
      }

      row.labelError = labelError;
      row.gramsError = gramsError;
      if (labelError != null || gramsError != null) servingsValid = false;
    }

    setState(() {
      _nameError = nameError;
      _kcalError = kcalError;
      _proteinError = proteinError;
      _carbError = carbError;
      _fatError = fatError;
      _fiberError = fiberError;
    });

    return nameError == null &&
        kcalError == null &&
        proteinError == null &&
        carbError == null &&
        fatError == null &&
        fiberError == null &&
        servingsValid;
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_validate()) return;

    final userId = ref.read(currentUserIdProvider);
    if (userId == null) {
      setState(() => _saveError = 'Sesi tidak ditemukan. Silakan masuk lagi.');
      return;
    }

    final name = _nameController.text.trim();
    final kcal = _parseNumber(_kcalController.text)!;
    final protein = _parseNumber(_proteinController.text) ?? 0;
    final carb = _parseNumber(_carbController.text) ?? 0;
    final fat = _parseNumber(_fatController.text) ?? 0;
    final fiber = _parseNumber(_fiberController.text);
    final servings = <Map<String, Object>>[
      for (final row in _servings)
        {
          'label': row.labelController.text.trim(),
          'grams': _parseNumber(row.gramsController.text)!,
        },
    ];

    setState(() {
      _saving = true;
      _saveError = null;
    });

    final now = nowUtc();
    final writer = ref.read(syncWriterProvider);
    final trigger = ref.read(postWriteSyncTriggerProvider);
    final existing = _existing;

    try {
      if (existing != null) {
        await writer.saveUserFood(
          FoodsUserCompanion(
            id: Value(existing.id),
            userId: Value(existing.userId),
            name: Value(name),
            barcode: Value(_barcode),
            kcal_100g: Value(kcal),
            protein_100g: Value(protein),
            carb_100g: Value(carb),
            fat_100g: Value(fat),
            fiber_100g: Value(fiber),
            servings: Value(jsonEncode(servings)),
            createdAt: Value(existing.createdAt),
            updatedAt: Value(now),
          ),
        );
      } else {
        await writer.saveUserFood(
          FoodsUserCompanion.insert(
            id: const Uuid().v7(),
            userId: userId,
            name: name,
            barcode: Value(_barcode),
            kcal_100g: kcal,
            protein_100g: Value(protein),
            carb_100g: Value(carb),
            fat_100g: Value(fat),
            fiber_100g: Value(fiber),
            servings: Value(jsonEncode(servings)),
            createdAt: Value(now),
            updatedAt: Value(now),
          ),
        );
      }
      trigger();
      if (!mounted) return;
      Navigator.of(context).pop(name);
    } catch (error) {
      debugPrint('CustomFood: save failed: $error');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = 'Gagal menyimpan makanan. Coba lagi.';
      });
    }
  }

  Future<void> _delete() async {
    final existing = _existing;
    if (existing == null || _saving) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus makanan?'),
        content: Text('${existing.name} akan dihapus dari daftar makananmu.'),
        actions: [
          TextButton(
            key: const Key('custom-food-delete-cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            key: const Key('custom-food-delete-confirm'),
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
      _saveError = null;
    });

    final writer = ref.read(syncWriterProvider);
    final trigger = ref.read(postWriteSyncTriggerProvider);
    try {
      await writer.softDeleteUserFood(existing.id);
      trigger();
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (error) {
      debugPrint('CustomFood: delete failed: $error');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = 'Gagal menghapus makanan. Coba lagi.';
      });
    }
  }

  InputDecoration _decoration({
    required String label,
    String? hint,
    String? errorText,
    String? suffixText,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      errorText: errorText,
      suffixText: suffixText,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
    );
  }

  Widget _numberField({
    required Key key,
    required TextEditingController controller,
    required String label,
    required String? errorText,
    String? hint,
    String? suffixText,
    ValueChanged<String>? onChanged,
  }) {
    return TextField(
      key: key,
      controller: controller,
      enabled: !_saving,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: TextInputAction.next,
      onChanged: onChanged,
      decoration: _decoration(
        label: label,
        hint: hint,
        errorText: errorText,
        suffixText: suffixText,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(currentUserIdProvider);
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      key: const Key('custom-food-page'),
      backgroundColor: palette.background,
      appBar: AppBar(
        leading: IconButton(
          key: const Key('custom-food-back'),
          tooltip: 'Kembali',
          icon: const Icon(Icons.arrow_back),
          onPressed: _saving ? null : () => Navigator.of(context).maybePop(),
        ),
        title: Text(_isEditing ? 'Ubah makanan' : 'Tambah makanan'),
      ),
      body: userId == null
          ? const EmptyState(
              icon: Icons.lock_outline,
              title: 'Sesi berakhir',
              message: 'Silakan masuk lagi untuk menambah makanan sendiri.',
            )
          : _loadingExisting
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: ListView(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  children: [
                    Text(
                      'Isi nilai gizi per 100 g. Makanan ini hanya terlihat '
                      'olehmu dan tersimpan di perangkat.',
                      style: textTheme.bodyMedium?.copyWith(
                        color: palette.textSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    TextField(
                      key: const Key('custom-food-name'),
                      controller: _nameController,
                      enabled: !_saving,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) {
                        if (_nameError != null) {
                          setState(() => _nameError = null);
                        }
                      },
                      decoration: _decoration(
                        label: 'Nama makanan',
                        hint: 'Contoh: Nasi uduk rumahan',
                        errorText: _nameError,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text('Nilai gizi per 100 g', style: textTheme.titleMedium),
                    const SizedBox(height: AppSpacing.sm),
                    _numberField(
                      key: const Key('custom-food-kcal'),
                      controller: _kcalController,
                      label: 'Kalori',
                      suffixText: 'kkal',
                      errorText: _kcalError,
                      onChanged: (_) {
                        if (_kcalError != null) {
                          setState(() => _kcalError = null);
                        }
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _numberField(
                      key: const Key('custom-food-protein'),
                      controller: _proteinController,
                      label: 'Protein (opsional)',
                      suffixText: 'g',
                      errorText: _proteinError,
                      onChanged: (_) {
                        if (_proteinError != null) {
                          setState(() => _proteinError = null);
                        }
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _numberField(
                      key: const Key('custom-food-carb'),
                      controller: _carbController,
                      label: 'Karbo (opsional)',
                      suffixText: 'g',
                      errorText: _carbError,
                      onChanged: (_) {
                        if (_carbError != null) {
                          setState(() => _carbError = null);
                        }
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _numberField(
                      key: const Key('custom-food-fat'),
                      controller: _fatController,
                      label: 'Lemak (opsional)',
                      suffixText: 'g',
                      errorText: _fatError,
                      onChanged: (_) {
                        if (_fatError != null) {
                          setState(() => _fatError = null);
                        }
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _numberField(
                      key: const Key('custom-food-fiber'),
                      controller: _fiberController,
                      label: 'Serat (opsional)',
                      suffixText: 'g',
                      errorText: _fiberError,
                      onChanged: (_) {
                        if (_fiberError != null) {
                          setState(() => _fiberError = null);
                        }
                      },
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    Text(
                      'Porsi rumah tangga (opsional)',
                      style: textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Contoh: centong = 100 g. Porsi ini muncul sebagai pilihan '
                      'di lembar porsi.',
                      style: textTheme.bodySmall,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    for (var i = 0; i < _servings.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: _ServingRowField(
                          index: i,
                          row: _servings[i],
                          enabled: !_saving,
                          onRemove: () => _removeServing(i),
                          onLabelChanged: () {
                            if (_servings[i].labelError != null) {
                              setState(() => _servings[i].labelError = null);
                            }
                          },
                          onGramsChanged: () {
                            if (_servings[i].gramsError != null) {
                              setState(() => _servings[i].gramsError = null);
                            }
                          },
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        key: const Key('custom-food-add-serving'),
                        onPressed: _saving ? null : _addServing,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        icon: const Icon(Icons.add),
                        label: const Text('Tambah porsi'),
                      ),
                    ),
                    if (_saveError != null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        _saveError!,
                        key: const Key('custom-food-error'),
                        style: textTheme.bodySmall?.copyWith(
                          color: palette.danger,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.lg),
                    PrimaryButton(
                      key: const Key('custom-food-save'),
                      label: _saving
                          ? 'Menyimpan…'
                          : _isEditing
                          ? 'Simpan perubahan'
                          : 'Simpan makanan',
                      icon: _saving ? null : Icons.check,
                      onPressed: _saving ? null : _save,
                    ),
                    if (_isEditing && _existing != null) ...[
                      const SizedBox(height: AppSpacing.sm),
                      TextButton.icon(
                        key: const Key('custom-food-delete'),
                        onPressed: _saving ? null : _delete,
                        style: TextButton.styleFrom(
                          foregroundColor: palette.danger,
                          minimumSize: const Size(48, 48),
                        ),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Hapus makanan'),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xl),
                  ],
                ),
              ),
            ),
    );
  }
}

class _ServingRowField extends StatelessWidget {
  const _ServingRowField({
    required this.index,
    required this.row,
    required this.enabled,
    required this.onRemove,
    required this.onLabelChanged,
    required this.onGramsChanged,
  });

  final int index;
  final _ServingRow row;
  final bool enabled;
  final VoidCallback onRemove;
  final VoidCallback onLabelChanged;
  final VoidCallback onGramsChanged;

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.sm),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: TextField(
            key: Key('custom-food-serving-label-$index'),
            controller: row.labelController,
            enabled: enabled,
            onChanged: (_) => onLabelChanged(),
            decoration: InputDecoration(
              labelText: 'Label porsi',
              hintText: 'centong',
              errorText: row.labelError,
              border: border,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          flex: 2,
          child: TextField(
            key: Key('custom-food-serving-grams-$index'),
            controller: row.gramsController,
            enabled: enabled,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => onGramsChanged(),
            decoration: InputDecoration(
              labelText: 'Gram',
              hintText: '100',
              errorText: row.gramsError,
              border: border,
            ),
          ),
        ),
        IconButton(
          key: Key('custom-food-serving-remove-$index'),
          tooltip: 'Hapus porsi',
          onPressed: enabled ? onRemove : null,
          icon: const Icon(Icons.delete_outline),
        ),
      ],
    );
  }
}
