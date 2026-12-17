import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/primary_button.dart';
import '../../onboarding/onboarding_providers.dart';
import '../food_format.dart';
import '../food_models.dart';
import '../food_providers.dart';

/// One ingredient line in a multi-ingredient recipe.
class RecipeIngredient {
  const RecipeIngredient({required this.food, required this.grams});

  final FoodItem food;
  final double grams;

  double get kcal => food.kcal100g * grams / 100;
  double get protein => food.protein100g * grams / 100;
  double get carb => food.carb100g * grams / 100;
  double get fat => food.fat100g * grams / 100;
  double? get fiber =>
      food.fiber100g == null ? null : food.fiber100g! * grams / 100;
}

/// Aggregated recipe nutrition per batch, per serving, and normalized per 100 g
/// for saving directly into `foods_user`.
class RecipeNutrition {
  const RecipeNutrition({
    required this.totalGrams,
    required this.totalKcal,
    required this.totalProtein,
    required this.totalCarb,
    required this.totalFat,
    required this.totalFiber,
    required this.servings,
  });

  final double totalGrams;
  final double totalKcal;
  final double totalProtein;
  final double totalCarb;
  final double totalFat;
  final double? totalFiber;
  final int servings;

  double get servingGrams => servings <= 0 ? totalGrams : totalGrams / servings;
  double get servingKcal => servings <= 0 ? totalKcal : totalKcal / servings;
  double get servingProtein =>
      servings <= 0 ? totalProtein : totalProtein / servings;
  double get servingCarb => servings <= 0 ? totalCarb : totalCarb / servings;
  double get servingFat => servings <= 0 ? totalFat : totalFat / servings;
  double? get servingFiber =>
      totalFiber == null || servings <= 0 ? totalFiber : totalFiber! / servings;

  double get kcal100g => totalGrams <= 0 ? 0 : totalKcal * 100 / totalGrams;
  double get protein100g =>
      totalGrams <= 0 ? 0 : totalProtein * 100 / totalGrams;
  double get carb100g => totalGrams <= 0 ? 0 : totalCarb * 100 / totalGrams;
  double get fat100g => totalGrams <= 0 ? 0 : totalFat * 100 / totalGrams;
  double? get fiber100g =>
      totalFiber == null || totalGrams <= 0
          ? null
          : totalFiber! * 100 / totalGrams;
}

/// Pure calculation helper for [RecipeBuilderPage].
RecipeNutrition computeRecipeNutrition({
  required List<RecipeIngredient> ingredients,
  required int servings,
}) {
  var totalGrams = 0.0;
  var totalKcal = 0.0;
  var totalProtein = 0.0;
  var totalCarb = 0.0;
  var totalFat = 0.0;
  var totalFiber = 0.0;
  var hasFiber = false;

  for (final item in ingredients) {
    if (item.grams <= 0) continue;
    totalGrams += item.grams;
    totalKcal += item.kcal;
    totalProtein += item.protein;
    totalCarb += item.carb;
    totalFat += item.fat;
    final f = item.fiber;
    if (f != null) {
      hasFiber = true;
      totalFiber += f;
    }
  }

  return RecipeNutrition(
    totalGrams: totalGrams,
    totalKcal: totalKcal,
    totalProtein: totalProtein,
    totalCarb: totalCarb,
    totalFat: totalFat,
    totalFiber: hasFiber ? totalFiber : null,
    servings: servings < 1 ? 1 : servings,
  );
}

/// Multi-ingredient recipe builder (`/catat/resep`).
///
/// Lets the user combine foods from the local catalog into one custom food in
/// `foods_user` with a `porsi` serving equal to `totalGrams / servings`.
/// Because it saves via [SyncWriter.saveUserFood], the recipe syncs across
/// devices automatically with no extra schema or remote migration.
class RecipeBuilderPage extends ConsumerStatefulWidget {
  const RecipeBuilderPage({super.key});

  @override
  ConsumerState<RecipeBuilderPage> createState() => _RecipeBuilderPageState();
}

class _RecipeBuilderPageState extends ConsumerState<RecipeBuilderPage> {
  static const Uuid _uuid = Uuid();
  static const int _maxServings = 20;

  final _nameController = TextEditingController();
  final _searchController = TextEditingController();
  final List<RecipeIngredient> _ingredients = <RecipeIngredient>[];

  String _searchQuery = '';
  int _servings = 2;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _addIngredient(FoodItem food, double grams) {
    setState(() {
      _ingredients.add(RecipeIngredient(food: food, grams: grams));
      _searchController.clear();
      _searchQuery = '';
      _error = null;
    });
  }

  void _removeIngredient(int index) {
    setState(() {
      _ingredients.removeAt(index);
      _error = null;
    });
  }

  Future<void> _pickGramsAndAdd(FoodItem food) async {
    final defaultGrams = food.servings.isNotEmpty
        ? food.servings.first.grams
        : 100.0;
    final grams = await showDialog<double>(
      context: context,
      builder: (_) => _IngredientGramsDialog(
        foodName: food.name,
        initialGrams: defaultGrams,
      ),
    );
    if (grams == null || !mounted) return;
    _addIngredient(food, grams);
  }

  Future<void> _save() async {
    if (_saving) return;

    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;

    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Nama resep wajib diisi.');
      return;
    }
    if (_ingredients.isEmpty) {
      setState(() => _error = 'Tambahkan minimal 1 bahan resep.');
      return;
    }

    final nutrition = computeRecipeNutrition(
      ingredients: _ingredients,
      servings: _servings,
    );
    if (nutrition.totalGrams <= 0) {
      setState(() => _error = 'Total berat bahan harus lebih dari 0 g.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    final servingGrams = double.parse(
      nutrition.servingGrams.toStringAsFixed(1),
    );
    final servingsJson = jsonEncode([
      <String, dynamic>{'label': 'porsi', 'grams': servingGrams},
    ]);

    try {
      final writer = ref.read(syncWriterProvider);
      final trigger = ref.read(postWriteSyncTriggerProvider);
      await writer.saveUserFood(
        FoodsUserCompanion.insert(
          id: _uuid.v4(),
          userId: userId,
          name: name,
          kcal_100g: double.parse(nutrition.kcal100g.toStringAsFixed(2)),
          protein_100g: Value(
            double.parse(nutrition.protein100g.toStringAsFixed(2)),
          ),
          carb_100g: Value(double.parse(nutrition.carb100g.toStringAsFixed(2))),
          fat_100g: Value(double.parse(nutrition.fat100g.toStringAsFixed(2))),
          fiber_100g: Value(
            nutrition.fiber100g == null
                ? null
                : double.parse(nutrition.fiber100g!.toStringAsFixed(2)),
          ),
          servings: Value(servingsJson),
        ),
      );
      trigger();
      if (!mounted) return;
      Navigator.of(context).pop(name);
    } catch (error) {
      debugPrint('RecipeBuilder: save failed: $error');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Gagal menyimpan resep. Coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) {
      return Scaffold(
        key: const Key('recipe-builder-page'),
        backgroundColor: palette.background,
        appBar: AppBar(title: const Text('Buat resep')),
        body: const EmptyState(
          icon: Icons.lock_outline,
          title: 'Sesi berakhir',
          message: 'Silakan masuk lagi untuk membuat resep.',
        ),
      );
    }

    final nutrition = computeRecipeNutrition(
      ingredients: _ingredients,
      servings: _servings,
    );
    final searchResults = _searchQuery.trim().isEmpty
        ? const <FoodItem>[]
        : (ref
                  .watch(
                    foodSearchProvider(
                      FoodSearchQuery(query: _searchQuery.trim()),
                    ),
                  )
                  .value ??
              const <FoodItem>[]);

    return Scaffold(
      key: const Key('recipe-builder-page'),
      backgroundColor: palette.background,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 20, 4),
                  child: Row(
                    children: [
                      IconButton(
                        key: const Key('recipe-back'),
                        tooltip: 'Kembali',
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          'Buat resep',
                          style: AppTypography.h1Style(palette.textPrimary),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                    children: [
                      TextField(
                        key: const Key('recipe-name'),
                        controller: _nameController,
                        enabled: !_saving,
                        maxLength: 80,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Nama resep *',
                          hintText: 'Contoh: Overnight oats pisang',
                          counterText: '',
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: palette.outline),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'JUMLAH PORSI',
                                    style: AppTypography.sectionLabelStyle(
                                      palette.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Resep ini dibagi menjadi berapa porsi?',
                                    style: TextStyle(
                                      fontFamily: AppTypography.fontFamily,
                                      fontSize: 12,
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton.outlined(
                              key: const Key('recipe-servings-dec'),
                              onPressed: !_saving && _servings > 1
                                  ? () => setState(() => _servings--)
                                  : null,
                              icon: const Icon(Icons.remove, size: 18),
                              visualDensity: VisualDensity.compact,
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              child: Text(
                                '$_servings',
                                key: const Key('recipe-servings-value'),
                                style: TextStyle(
                                  fontFamily: AppTypography.displayFontFamily,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: palette.textPrimary,
                                  fontFeatures: AppTypography.tabularFigures,
                                ),
                              ),
                            ),
                            IconButton.outlined(
                              key: const Key('recipe-servings-inc'),
                              onPressed: !_saving && _servings < _maxServings
                                  ? () => setState(() => _servings++)
                                  : null,
                              icon: const Icon(Icons.add, size: 18),
                              visualDensity: VisualDensity.compact,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'TAMBAH BAHAN',
                        style: AppTypography.sectionLabelStyle(
                          palette.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      TextField(
                        key: const Key('recipe-ingredient-search'),
                        controller: _searchController,
                        enabled: !_saving,
                        onChanged: (value) =>
                            setState(() => _searchQuery = value),
                        decoration: InputDecoration(
                          hintText: 'Cari bahan (mis. nasi, telur, susu)…',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                  icon: const Icon(Icons.close, size: 18),
                                )
                              : null,
                        ),
                      ),
                      if (searchResults.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.sm),
                        Material(
                          color: palette.surface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: palette.outline),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              for (var i = 0;
                                  i < searchResults.take(5).length;
                                  i++) ...[
                                if (i > 0)
                                  Container(height: 1, color: palette.outline),
                                ListTile(
                                  key: Key(
                                    'recipe-result-${searchResults[i].foodId}',
                                  ),
                                  dense: true,
                                  title: Text(
                                    searchResults[i].name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(
                                    '${formatKcal(searchResults[i].kcal100g)} / 100 g',
                                  ),
                                  trailing: const Icon(Icons.add_circle_outline),
                                  onTap: () => unawaited(
                                    _pickGramsAndAdd(searchResults[i]),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        'BAHAN TERPILIH (${_ingredients.length})',
                        style: AppTypography.sectionLabelStyle(
                          palette.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (_ingredients.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: palette.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: palette.outline),
                          ),
                          child: Text(
                            'Belum ada bahan. Cari dan ketuk bahan di atas untuk menambahkannya.',
                            style: TextStyle(
                              fontFamily: AppTypography.fontFamily,
                              fontSize: 13,
                              color: palette.textSecondary,
                            ),
                          ),
                        )
                      else
                        Container(
                          decoration: BoxDecoration(
                            color: palette.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: palette.outline),
                          ),
                          child: Column(
                            children: [
                              for (var i = 0; i < _ingredients.length; i++) ...[
                                if (i > 0)
                                  Container(height: 1, color: palette.outline),
                                Padding(
                                  key: Key('recipe-ingredient-$i'),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              _ingredients[i].food.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontFamily:
                                                    AppTypography.fontFamily,
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color: palette.textPrimary,
                                              ),
                                            ),
                                            Text(
                                              '${formatGrams(_ingredients[i].grams)} · '
                                              '${formatKcal(_ingredients[i].kcal)}',
                                              style: TextStyle(
                                                fontFamily:
                                                    AppTypography.fontFamily,
                                                fontSize: 12,
                                                color: palette.textSecondary,
                                                fontFeatures:
                                                    AppTypography.tabularFigures,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        key: Key('recipe-ingredient-remove-$i'),
                                        tooltip: 'Hapus bahan',
                                        onPressed: _saving
                                            ? null
                                            : () => _removeIngredient(i),
                                        icon: Icon(
                                          Icons.delete_outline_rounded,
                                          size: 19,
                                          color: palette.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      if (_ingredients.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.lg),
                        Container(
                          key: const Key('recipe-preview-card'),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: palette.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: palette.outline),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'PER PORSI (${formatGrams(nutrition.servingGrams)})',
                                style: AppTypography.sectionLabelStyle(
                                  palette.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                formatKcal(nutrition.servingKcal),
                                key: const Key('recipe-per-serving-kcal'),
                                style: TextStyle(
                                  fontFamily: AppTypography.displayFontFamily,
                                  fontSize: 28,
                                  height: 32 / 28,
                                  fontWeight: FontWeight.w700,
                                  color: palette.textPrimary,
                                  fontFeatures: AppTypography.tabularFigures,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'P ${formatQuantity(nutrition.servingProtein)} g · '
                                'K ${formatQuantity(nutrition.servingCarb)} g · '
                                'L ${formatQuantity(nutrition.servingFat)} g'
                                '${nutrition.servingFiber != null ? ' · Serat ${formatQuantity(nutrition.servingFiber!)} g' : ''}',
                                key: const Key('recipe-per-serving-macros'),
                                style: TextStyle(
                                  fontFamily: AppTypography.fontFamily,
                                  fontSize: 13,
                                  color: palette.textSecondary,
                                  fontFeatures: AppTypography.tabularFigures,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          _error!,
                          key: const Key('recipe-error'),
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: palette.danger,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.lg),
                      PrimaryButton(
                        key: const Key('recipe-save'),
                        label: _saving ? 'Menyimpan…' : 'Simpan resep',
                        onPressed: _saving ? null : _save,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _IngredientGramsDialog extends StatefulWidget {
  const _IngredientGramsDialog({
    required this.foodName,
    required this.initialGrams,
  });

  final String foodName;
  final double initialGrams;

  @override
  State<_IngredientGramsDialog> createState() => _IngredientGramsDialogState();
}

class _IngredientGramsDialogState extends State<_IngredientGramsDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialGrams.round().toString(),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = double.tryParse(
      _controller.text.trim().replaceAll(',', '.'),
    );
    if (parsed == null || parsed <= 0 || parsed > 5000) {
      setState(() => _error = 'Masukkan berat antara 1 sampai 5.000 g.');
      return;
    }
    Navigator.of(context).pop(parsed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.foodName),
      content: TextField(
        key: const Key('recipe-grams-input'),
        controller: _controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        ],
        decoration: InputDecoration(
          labelText: 'Berat bahan (gram)',
          suffixText: 'g',
          errorText: _error,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('recipe-grams-confirm'),
          onPressed: _submit,
          child: const Text('Tambah'),
        ),
      ],
    );
  }
}
