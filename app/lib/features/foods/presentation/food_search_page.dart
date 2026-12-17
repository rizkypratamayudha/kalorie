import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/db_dates.dart';
import '../../../core/db/db_providers.dart';
import '../../../core/db/enums.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/app_card.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/food_thumbnail.dart';
import '../../../core/ui/motion.dart';
import '../../../core/ui/neo_widgets.dart';
import '../../../core/ui/primary_button.dart';
import '../../onboarding/onboarding_providers.dart';
import '../../saved_meals/saved_meals.dart';
import '../../saved_meals/saved_meals_providers.dart';
import '../food_format.dart';
import '../food_groups.dart';
import '../food_models.dart';
import '../food_providers.dart';
import 'custom_food_page.dart';
import 'portion_sheet.dart';
import 'quick_calorie_sheet.dart';

/// Full-screen food search (`/catat/cari?meal=<meal>&date=<yyyy-MM-dd>`).
///
/// Works entirely on the local Drift database. Typing is debounced (200 ms)
/// and searches `foods_global` + the current user's `foods_user`; an empty
/// query shows favorites, recently logged foods and the custom-food CTA.
class FoodSearchPage extends ConsumerStatefulWidget {
  const FoodSearchPage({
    super.key,
    this.initialMeal,
    this.initialDate,
    this.clock,
    this.showCatatChooser = false,
  });

  /// Preselected meal from the query string; defaults to the time of day.
  final Meal? initialMeal;

  /// Day the entries are logged to (defaults to today).
  final DateTime? initialDate;

  /// Injectable clock for deterministic default meal/day in tests.
  final DateTime Function()? clock;

  /// Shows the "Catat" method chooser sheet over the search page.
  ///
  /// The shell FAB uses this so the chooser stays a single tap away while the
  /// search route is already mounted underneath. Kept as an explicit flag so
  /// direct `/catat/cari` navigation never shows the sheet.
  final bool showCatatChooser;

  @override
  ConsumerState<FoodSearchPage> createState() => _FoodSearchPageState();
}

class _FoodSearchPageState extends ConsumerState<FoodSearchPage> {
  static const Duration _debounceDuration = Duration(milliseconds: 200);

  final TextEditingController _controller = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  Timer? _debounce;
  String _query = '';
  FoodGroup _group = FoodGroup.all;
  late Meal _meal;
  late DateTime _day;
  late bool _showChooser;
  final Set<String> _quickAdding = <String>{};
  final Map<String, double> _sessionEntries = <String, double>{};

  int get _sessionAddedCount => _sessionEntries.length;

  double get _sessionAddedKcal =>
      _sessionEntries.values.fold<double>(0, (sum, kcal) => sum + kcal);

  @override
  void initState() {
    super.initState();
    final now = (widget.clock ?? DateTime.now)();
    _meal = widget.initialMeal ?? defaultMealForTime(now);
    _day = dayOnly(widget.initialDate ?? now);
    _showChooser = widget.showCatatChooser;
    _controller.addListener(_onQueryChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.removeListener(_onQueryChanged);
    _controller.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  /// Builds the route with the current meal/date query when present.
  String _routeWithQuery(String path) {
    final params = <String, String>{};
    if (widget.initialMeal != null) {
      params['meal'] = widget.initialMeal!.name;
    }
    if (widget.initialDate != null) {
      params['date'] = dayKey(widget.initialDate!);
    }
    if (params.isEmpty) return path;
    return Uri(path: path, queryParameters: params).toString();
  }

  void _chooseCatatRoute(String path) {
    setState(() => _showChooser = false);
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    // Replace the search route opened by the FAB so back returns to the shell.
    router.pushReplacement(_routeWithQuery(path));
  }

  void _openFlow(String path) {
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    router.push(_routeWithQuery(path));
  }

  void _onQueryChanged() {
    _debounce?.cancel();
    _debounce = Timer(_debounceDuration, _applyQueryNow);
  }

  void _applyQueryNow() {
    _debounce?.cancel();
    final next = _controller.text;
    if (!mounted || next == _query) return;
    setState(() => _query = next);
  }

  void _clearQuery() {
    _debounce?.cancel();
    _controller.clear();
    if (mounted) setState(() => _query = '');
  }

  void _selectGroup(FoodGroup group) {
    if (_group == group) return;
    setState(() => _group = group);
  }

  Future<void> _openRecipeBuilder() async {
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    final name = await router.push<String>('/catat/resep');
    if (!mounted || name == null || name.trim().isEmpty) return;

    final trimmed = name.trim();
    _debounce?.cancel();
    _controller.value = TextEditingValue(
      text: trimmed,
      selection: TextSelection.collapsed(offset: trimmed.length),
    );
    setState(() => _query = trimmed);
  }

  Future<void> _openCustomFood() async {
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    final name = await router.push<String>('/catat/custom');
    if (!mounted || name == null || name.trim().isEmpty) return;

    final trimmed = name.trim();
    _debounce?.cancel();
    _controller.value = TextEditingValue(
      text: trimmed,
      selection: TextSelection.collapsed(offset: trimmed.length),
    );
    setState(() => _query = trimmed);
  }

  Future<void> _openQuickCalorie() async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;
    if (_showChooser) {
      setState(() => _showChooser = false);
    }

    final saved = await showQuickCalorieSheet(
      context,
      userId: userId,
      initialMeal: _meal,
      loggedDate: _day,
    );
    if (saved == null || !mounted) return;
    setState(() => _sessionEntries[saved.id] = saved.kcal);
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          '${saved.nameSnapshot} (${formatKcal(saved.kcal)}) ditambahkan',
        ),
        action: SnackBarAction(
          key: const Key('snackbar-undo'),
          label: 'Undo',
          onPressed: () => unawaited(_undoEntry(saved.id)),
        ),
      ),
    );
  }

  Future<void> _openPortion(FoodItem food) async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;

    final result = await showPortionSheet(
      context,
      userId: userId,
      food: food,
      initialMeal: _meal,
      loggedDate: _day,
    );
    if (result == null || result.deleted || !mounted) return;

    final entry = result.entry;
    if (entry == null) return;
    setState(() => _sessionEntries[entry.id] = entry.kcal);
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          '${entry.nameSnapshot} ${entryPortionText(entry)} ditambahkan',
        ),
      ),
    );
  }

  /// Last logged portion of [food] for [userId], or the first serving / 100 g
  /// when the food has never been logged.
  Future<({double qtyG, String? portionLabel})> _quickPortion(
    FoodItem food,
    String userId,
  ) async {
    try {
      final last = await ref
          .read(appDatabaseProvider)
          .entryDao
          .latestEntryForFood(
            userId: userId,
            foodType: food.foodType,
            foodId: food.foodId,
          );
      if (last != null && last.qtyG > 0) {
        return (qtyG: last.qtyG, portionLabel: last.portionLabel);
      }
    } catch (error) {
      debugPrint('FoodSearch: last portion lookup failed: $error');
    }
    if (food.servings.isNotEmpty) {
      final serving = food.servings.first;
      return (qtyG: serving.grams, portionLabel: '1 ${serving.label}');
    }
    return (qtyG: 100.0, portionLabel: '100 g');
  }

  /// One-tap re-log: logs [food] directly with its last portion, using the
  /// preselected meal and day, and offers an Undo snackbar.
  Future<void> _quickAdd(FoodItem food) async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;
    if (!_quickAdding.add(food.key)) return;

    final writer = ref.read(syncWriterProvider);
    final trigger = ref.read(postWriteSyncTriggerProvider);
    final messenger = ScaffoldMessenger.maybeOf(context);

    try {
      final portion = await _quickPortion(food, userId);
      if (!mounted) return;
      final saved = await writer.addEntry(
        userId: userId,
        name: food.name,
        kcal100g: food.kcal100g,
        protein100g: food.protein100g,
        carb100g: food.carb100g,
        fat100g: food.fat100g,
        qtyG: portion.qtyG,
        meal: _meal,
        loggedDate: _day,
        foodType: food.foodType,
        foodId: food.foodId,
        portionLabel: portion.portionLabel,
        source: EntrySource.manual,
      );
      trigger();
      if (!mounted) return;
      setState(() => _sessionEntries[saved.id] = saved.kcal);
      final portionText = portion.portionLabel ?? formatGrams(portion.qtyG);
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(
          content: Text('${food.name} $portionText ditambahkan'),
          action: SnackBarAction(
            key: const Key('snackbar-undo'),
            label: 'Undo',
            onPressed: () => unawaited(_undoEntry(saved.id)),
          ),
        ),
      );
    } catch (error) {
      debugPrint('FoodSearch: quick add failed: $error');
      if (mounted) {
        messenger?.showSnackBar(
          const SnackBar(content: Text('Gagal menyimpan. Coba lagi.')),
        );
      }
    } finally {
      _quickAdding.remove(food.key);
    }
  }

  Future<void> _undoEntry(String entryId) async {
    final writer = ref.read(syncWriterProvider);
    final trigger = ref.read(postWriteSyncTriggerProvider);
    try {
      await writer.softDeleteEntry(entryId);
      trigger();
      if (mounted && _sessionEntries.containsKey(entryId)) {
        setState(() => _sessionEntries.remove(entryId));
      }
    } catch (error) {
      debugPrint('FoodSearch: undo failed: $error');
    }
  }

  Future<void> _logSavedMeal(SavedMeal savedMeal) async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;
    if (!_quickAdding.add('saved:${savedMeal.id}')) return;

    final repo = ref.read(savedMealsRepositoryProvider);
    final trigger = ref.read(postWriteSyncTriggerProvider);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final created = await repo.logSavedMeal(
        userId: userId,
        savedMeal: savedMeal,
        meal: _meal,
        loggedDate: _day,
      );
      if (created.isEmpty) return;
      trigger();
      if (!mounted) return;
      setState(() {
        for (final entry in created) {
          _sessionEntries[entry.id] = entry.kcal;
        }
      });
      final ids = [for (final entry in created) entry.id];
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(
          content: Text(
            'Paket "${savedMeal.name}" (${created.length} item) ditambahkan',
          ),
          action: SnackBarAction(
            key: const Key('snackbar-undo'),
            label: 'Undo',
            onPressed: () => unawaited(_undoEntries(ids)),
          ),
        ),
      );
    } catch (error) {
      debugPrint('FoodSearch: log saved meal failed: $error');
      if (mounted) {
        messenger?.showSnackBar(
          const SnackBar(content: Text('Gagal mencatat paket. Coba lagi.')),
        );
      }
    } finally {
      _quickAdding.remove('saved:${savedMeal.id}');
    }
  }

  Future<void> _undoEntries(List<String> ids) async {
    final writer = ref.read(syncWriterProvider);
    final trigger = ref.read(postWriteSyncTriggerProvider);
    try {
      var changed = false;
      for (final id in ids) {
        final ok = await writer.softDeleteEntry(id);
        changed = changed || ok;
      }
      if (changed) trigger();
      if (mounted) {
        setState(() {
          for (final id in ids) {
            _sessionEntries.remove(id);
          }
        });
      }
    } catch (error) {
      debugPrint('FoodSearch: undo saved meal failed: $error');
    }
  }

  Future<void> _deleteSavedMeal(SavedMeal savedMeal) async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;
    await ref
        .read(savedMealsRepositoryProvider)
        .deleteMeal(userId: userId, mealId: savedMeal.id);
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text('Paket "${savedMeal.name}" dihapus')),
    );
  }

  Future<void> _openEditFood(FoodItem food) async {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      final uri = Uri(
        path: '/catat/custom',
        queryParameters: {'id': food.foodId},
      );
      await router.push<String>(uri.toString());
    } else {
      await Navigator.of(context).push<String>(
        MaterialPageRoute(builder: (_) => CustomFoodPage(foodId: food.foodId)),
      );
    }
    if (!mounted) return;
    ref.invalidate(foodSearchProvider);
    ref.invalidate(favoriteFoodsProvider);
    ref.invalidate(recentFoodsProvider);
  }

  Future<void> _toggleFavorite(FoodItem food) async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;

    final writer = ref.read(syncWriterProvider);
    final trigger = ref.read(postWriteSyncTriggerProvider);
    try {
      await writer.toggleFavorite(
        userId: userId,
        foodType: food.foodType,
        foodId: food.foodId,
      );
      trigger();
    } catch (error) {
      debugPrint('FoodSearch: favorite toggle failed: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final userId = ref.watch(currentUserIdProvider);

    if (userId == null) {
      return Scaffold(
        key: const Key('food-search-page'),
        backgroundColor: palette.background,
        appBar: AppBar(title: const Text('Cari makanan')),
        body: const EmptyState(
          icon: Icons.lock_outline,
          title: 'Sesi berakhir',
          message: 'Silakan masuk lagi untuk mencari makanan.',
        ),
      );
    }

    return KeyedSubtree(
      key: const Key('food-search-page'),
      child: Stack(
        children: [
          Scaffold(
            backgroundColor: palette.background,
            bottomNavigationBar: _sessionAddedCount > 0 && !_showChooser
                ? _SessionSummaryBar(
                    count: _sessionAddedCount,
                    totalKcal: _sessionAddedKcal,
                    onDone: () => Navigator.of(context).maybePop(),
                  )
                : null,
            body: SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 4, 20, 0),
                        child: _SearchHeader(
                          controller: _controller,
                          focusNode: _searchFocus,
                          autofocus: !widget.showCatatChooser,
                          query: _query,
                          onSubmitted: _applyQueryNow,
                          onClear: _clearQuery,
                          onBack: () => Navigator.of(context).maybePop(),
                          onScan: () => _openFlow('/catat/scan'),
                          onPhoto: () => _openFlow('/catat/foto'),
                          onQuickCalorie: () => unawaited(_openQuickCalorie()),
                          selectedGroup: _group,
                          onSelectGroup: _selectGroup,
                        ),
                      ),
                      Expanded(
                        child: _query.trim().isEmpty
                            ? _group.isAll
                                  ? _BrowseBody(
                                      onOpenFood: _openPortion,
                                      onQuickAdd: _quickAdd,
                                      onLogSavedMeal: _logSavedMeal,
                                      onDeleteSavedMeal: _deleteSavedMeal,
                                      onToggleFavorite: _toggleFavorite,
                                      onEditFood: _openEditFood,
                                      onAddCustom: _openCustomFood,
                                      onBuildRecipe: _openRecipeBuilder,
                                    )
                                  : _GroupBrowseBody(
                                      group: _group,
                                      onOpenFood: _openPortion,
                                      onQuickAdd: _quickAdd,
                                      onToggleFavorite: _toggleFavorite,
                                      onEditFood: _openEditFood,
                                      onAddCustom: _openCustomFood,
                                    )
                            : _ResultsBody(
                                query: _query.trim(),
                                group: _group,
                                onOpenFood: _openPortion,
                                onToggleFavorite: _toggleFavorite,
                                onEditFood: _openEditFood,
                                onAddCustom: _openCustomFood,
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_showChooser) ...[
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.32),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: GestureDetector(
                    onVerticalDragEnd: (details) {
                      if ((details.primaryVelocity ?? 0) > 250) {
                        setState(() => _showChooser = false);
                      }
                    },
                    child: Material(
                      color: palette.surface,
                      elevation: 0,
                      clipBehavior: Clip.antiAlias,
                      shape: RoundedRectangleBorder(
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(24),
                        ),
                        side: BorderSide(
                          color: palette.borderStrong,
                          width: AppBorderWidth.regular,
                        ),
                      ),
                      child: _CatatChooserSheet(
                        onDismiss: () => setState(() => _showChooser = false),
                        onSearch: () {
                          setState(() => _showChooser = false);
                          _searchFocus.requestFocus();
                        },
                        onScan: () => _chooseCatatRoute('/catat/scan'),
                        onPhoto: () => _chooseCatatRoute('/catat/foto'),
                        onQuickCalorie: () => unawaited(_openQuickCalorie()),
                        onActivity: () {
                          setState(() => _showChooser = false);
                          GoRouter.maybeOf(context)?.pushReplacement(
                            '/aktivitas',
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Fuel header: back arrow + H1, bold 2px search field and Scan/Foto actions.
class _SearchHeader extends StatelessWidget {
  const _SearchHeader({
    required this.controller,
    required this.focusNode,
    required this.autofocus,
    required this.query,
    required this.onSubmitted,
    required this.onClear,
    required this.onBack,
    required this.onScan,
    required this.onPhoto,
    required this.onQuickCalorie,
    required this.selectedGroup,
    required this.onSelectGroup,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool autofocus;
  final String query;
  final VoidCallback onSubmitted;
  final VoidCallback onClear;
  final VoidCallback onBack;
  final VoidCallback onScan;
  final VoidCallback onPhoto;
  final VoidCallback onQuickCalorie;
  final FoodGroup selectedGroup;
  final ValueChanged<FoodGroup> onSelectGroup;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              key: const Key('food-search-back'),
              tooltip: 'Kembali',
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back_rounded),
              color: palette.textPrimary,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                'Catat makan',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.h1Style(palette.textPrimary),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _SearchField(
          controller: controller,
          focusNode: focusNode,
          autofocus: autofocus,
          query: query,
          onSubmitted: onSubmitted,
          onClear: onClear,
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              OutlinedButton.icon(
                key: const Key('food-search-quick-kcal'),
                onPressed: onQuickCalorie,
                icon: const Icon(Icons.bolt_rounded, size: 20),
                label: const Text('Kalori cepat'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const Key('food-search-scan'),
                onPressed: onScan,
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
                label: const Text('Scan'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const Key('food-search-photo'),
                onPressed: onPhoto,
                icon: const Icon(Icons.photo_camera_outlined, size: 20),
                label: const Text('Foto'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          key: const Key('food-category-scroll'),
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < FoodGroup.values.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                ChoiceChip(
                  key: Key('food-category-${FoodGroup.values[i].key}'),
                  label: Text(FoodGroup.values[i].label),
                  selected: selectedGroup == FoodGroup.values[i],
                  onSelected: (_) => onSelectGroup(FoodGroup.values[i]),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Bold 2px ink-outlined search field (52px tall, radius 14).
class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.focusNode,
    required this.autofocus,
    required this.query,
    required this.onSubmitted,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool autofocus;
  final String query;
  final VoidCallback onSubmitted;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final inputStyle = TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: 15,
      height: 20 / 15,
      fontWeight: FontWeight.w600,
      color: palette.textPrimary,
      letterSpacing: -0.1,
    );
    final hintStyle = inputStyle.copyWith(
      color: palette.textSecondary,
      fontWeight: FontWeight.w500,
    );
    return NeoSurface(
      borderColor: palette.borderStrong,
      borderWidth: AppBorderWidth.regular,
      shadowOffset: 3,
      radius: AppRadius.md,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: SizedBox(
        height: 50,
        child: Row(
          children: [
            Icon(Icons.search_rounded, size: 20, color: palette.textPrimary),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                key: const Key('food-search-field'),
                controller: controller,
                focusNode: focusNode,
                autofocus: autofocus,
                cursorColor: palette.textPrimary,
                cursorWidth: 1.6,
                style: inputStyle,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => onSubmitted(),
                decoration: InputDecoration(
                  isCollapsed: true,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  errorBorder: InputBorder.none,
                  focusedErrorBorder: InputBorder.none,
                  hintText: 'Cari makanan…',
                  hintStyle: hintStyle,
                ),
              ),
            ),
            if (query.isNotEmpty)
              IconButton(
                key: const Key('food-search-clear'),
                tooltip: 'Hapus pencarian',
                onPressed: onClear,
                icon: const Icon(Icons.close, size: 20),
                color: palette.textPrimary,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
      ),
    );
  }
}

/// "Catat" method chooser shown over the search page from the shell FAB.
class _CatatChooserSheet extends StatelessWidget {
  const _CatatChooserSheet({
    required this.onDismiss,
    required this.onSearch,
    required this.onScan,
    required this.onPhoto,
    required this.onQuickCalorie,
    required this.onActivity,
  });

  final VoidCallback onDismiss;
  final VoidCallback onSearch;
  final VoidCallback onScan;
  final VoidCallback onPhoto;
  final VoidCallback onQuickCalorie;
  final VoidCallback onActivity;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 10),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: palette.textSecondary.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Catat',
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
                IconButton(
                  key: const Key('catat-chooser-close'),
                  tooltip: 'Tutup',
                  onPressed: onDismiss,
                  icon: const Icon(Icons.close_rounded, size: 20),
                  color: palette.textSecondary,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: _ChooserTile(
              key: const Key('catat-option-search'),
              icon: Icons.search_rounded,
              label: 'Cari makanan',
              subtitle: 'Cari dari katalog makanan Indonesia',
              onTap: onSearch,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: _ChooserTile(
              key: const Key('catat-option-photo'),
              icon: Icons.photo_camera_outlined,
              label: 'Foto AI',
              subtitle: 'Estimasi kalori otomatis dari foto makanan',
              highlight: true,
              onTap: onPhoto,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: _ChooserTile(
              key: const Key('catat-option-scan'),
              icon: Icons.qr_code_scanner_rounded,
              label: 'Scan barcode',
              subtitle: 'Pindai kemasan produk instan',
              onTap: onScan,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: _ChooserTile(
              key: const Key('catat-option-quick-kcal'),
              icon: Icons.bolt_rounded,
              label: 'Catat kalori cepat',
              subtitle: 'Langsung input angka kalori & makro',
              onTap: onQuickCalorie,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: _ChooserTile(
              key: const Key('catat-option-activity'),
              icon: Icons.directions_run_rounded,
              label: 'Catat aktivitas',
              subtitle: 'Hitung kalori terbakar dari olahraga',
              onTap: onActivity,
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}

class _ChooserTile extends StatelessWidget {
  const _ChooserTile({
    super.key,
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
    this.highlight = false,
  });

  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      backgroundColor: highlight ? palette.primaryContainer : palette.background,
      borderColor: highlight ? palette.borderStrong : palette.border,
      borderWidth: AppBorderWidth.regular,
      shadowOffset: 3,
      radius: AppRadius.md,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              color: highlight ? palette.primary : palette.surface,
              border: Border.all(
                color: palette.borderStrong,
                width: AppBorderWidth.thin,
              ),
            ),
            child: Icon(
              icon,
              size: 20,
              color: highlight ? palette.onPrimary : palette.textPrimary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 15,
                    height: 20 / 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.1,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 12,
                    height: 16 / 12,
                    fontWeight: FontWeight.w500,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: palette.textPrimary,
          ),
        ],
      ),
    );
  }
}

/// Compact summary bar shown at the bottom of FoodSearchPage after the user
/// logs one or more items in the current search session.
class _SessionSummaryBar extends StatelessWidget {
  const _SessionSummaryBar({
    required this.count,
    required this.totalKcal,
    required this.onDone,
  });

  final int count;
  final double totalKcal;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final barBg = isDark ? palette.surface : palette.textPrimary;
    final barFg = isDark ? palette.textPrimary : palette.surface;
    return DecoratedBox(
      key: const Key('food-search-session-bar'),
      decoration: BoxDecoration(
        color: barBg,
        border: Border(
          top: BorderSide(
            color: palette.borderStrong,
            width: AppBorderWidth.regular,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: palette.primary,
                      border: Border.all(
                        color: palette.borderStrong,
                        width: AppBorderWidth.thin,
                      ),
                    ),
                    child: Text(
                      '$count',
                      style: TextStyle(
                        fontFamily: AppTypography.displayFontFamily,
                        fontSize: 15,
                        height: 18 / 15,
                        fontWeight: FontWeight.w700,
                        color: palette.onPrimary,
                        fontFeatures: AppTypography.tabularFigures,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$count item dicatat',
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: 14,
                            height: 18 / 14,
                            fontWeight: FontWeight.w700,
                            color: barFg,
                          ),
                        ),
                        Text(
                          '+${formatKcal(totalKcal)}',
                          style: TextStyle(
                            fontFamily: AppTypography.displayFontFamily,
                            fontSize: 12,
                            height: 16 / 12,
                            fontWeight: FontWeight.w700,
                            color: palette.primary,
                            fontFeatures: AppTypography.tabularFigures,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    key: const Key('food-search-session-done'),
                    onPressed: onDone,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                    ),
                    child: const Text('Selesai'),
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

class _BrowseBody extends ConsumerWidget {
  const _BrowseBody({
    required this.onOpenFood,
    required this.onQuickAdd,
    required this.onLogSavedMeal,
    required this.onDeleteSavedMeal,
    required this.onToggleFavorite,
    required this.onEditFood,
    required this.onAddCustom,
    required this.onBuildRecipe,
  });

  final ValueChanged<FoodItem> onOpenFood;
  final ValueChanged<FoodItem> onQuickAdd;
  final ValueChanged<SavedMeal> onLogSavedMeal;
  final ValueChanged<SavedMeal> onDeleteSavedMeal;
  final ValueChanged<FoodItem> onToggleFavorite;
  final ValueChanged<FoodItem> onEditFood;
  final VoidCallback onAddCustom;
  final VoidCallback onBuildRecipe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final savedMeals = ref.watch(savedMealsProvider).value ?? const <SavedMeal>[];
    final favorites = ref.watch(favoriteFoodsProvider).value;
    final recents = ref.watch(recentFoodsProvider).value;
    final favoriteKeys =
        ref.watch(favoriteKeysProvider).value ?? const <String>{};
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    Widget favoriteList() {
      if (favorites == null) return const _LoadingHint();
      if (favorites.isEmpty) {
        return const _EmptyHint(
          key: Key('favorites-empty-hint'),
          text:
              'Belum ada favorit. Ketuk bintang pada makanan untuk '
              'menyimpannya di sini.',
        );
      }
      return _BorderedList(
        children: [
          for (var i = 0; i < favorites.length; i++)
            FadeSlideIn(
              delay: Duration(milliseconds: (i * 25).clamp(0, 200)),
              child: _FoodRow(
                food: favorites[i],
                isFavorite: favoriteKeys.contains(favorites[i].key),
                onTap: () => onOpenFood(favorites[i]),
                onQuickAdd: () => onQuickAdd(favorites[i]),
                onEdit: favorites[i].foodType == FoodType.user
                    ? () => onEditFood(favorites[i])
                    : null,
                onToggleFavorite: () => onToggleFavorite(favorites[i]),
              ),
            ),
        ],
      );
    }

    Widget recentList() {
      if (recents == null) return const _LoadingHint();
      if (recents.isEmpty) {
        return const _EmptyHint(
          key: Key('recents-empty-hint'),
          text:
              'Belum ada makanan terakhir. Makanan yang kamu catat akan '
              'muncul di sini.',
        );
      }
      return _BorderedList(
        children: [
          for (var i = 0; i < recents.length; i++)
            FadeSlideIn(
              delay: Duration(milliseconds: (i * 25).clamp(0, 200)),
              child: _FoodRow(
                food: recents[i],
                isFavorite: favoriteKeys.contains(recents[i].key),
                onTap: () => onOpenFood(recents[i]),
                onQuickAdd: () => onQuickAdd(recents[i]),
                onEdit: recents[i].foodType == FoodType.user
                    ? () => onEditFood(recents[i])
                    : null,
                onToggleFavorite: () => onToggleFavorite(recents[i]),
              ),
            ),
        ],
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        if (savedMeals.isNotEmpty) ...[
          _SectionTitle(title: 'Paket makan', count: savedMeals.length),
          const SizedBox(height: 8),
          _BorderedList(
            children: [
              for (final meal in savedMeals)
                _SavedMealRow(
                  meal: meal,
                  onLog: () => onLogSavedMeal(meal),
                  onDelete: () => onDeleteSavedMeal(meal),
                ),
            ],
          ),
          const SizedBox(height: 20),
        ],
        _SectionTitle(title: 'Favorit', count: favorites?.length),
        const SizedBox(height: 8),
        favoriteList(),
        const SizedBox(height: 20),
        _SectionTitle(title: 'Terakhir', count: recents?.length),
        const SizedBox(height: 8),
        recentList(),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          key: const Key('food-add-custom'),
          onPressed: onAddCustom,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Tambah makanan sendiri'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const Key('food-build-recipe'),
          onPressed: onBuildRecipe,
          icon: const Icon(Icons.menu_book_outlined),
          label: const Text('Buat resep multi-bahan'),
        ),
        const SizedBox(height: 16),
        Text(
          'Hasil pencarian memakai data lokal, tetap jalan saat offline.',
          style: textTheme.bodySmall?.copyWith(color: palette.textSecondary),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _SavedMealRow extends StatelessWidget {
  const _SavedMealRow({
    required this.meal,
    required this.onLog,
    required this.onDelete,
  });

  final SavedMeal meal;
  final VoidCallback onLog;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return ConstrainedBox(
      key: Key('saved-meal-row-${meal.id}'),
      constraints: const BoxConstraints(minHeight: 60),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: palette.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.bookmark_rounded,
                size: 20,
                color: palette.primaryText,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    meal.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 15,
                      height: 20 / 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.1,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${meal.items.length} item · ${formatKcal(meal.totalKcal)} · '
                    '${meal.itemsPreview}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
            IconButton(
              key: Key('saved-meal-delete-${meal.id}'),
              tooltip: 'Hapus paket ${meal.name}',
              onPressed: onDelete,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 36, minHeight: 40),
              visualDensity: VisualDensity.compact,
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 19,
                color: palette.textSecondary,
              ),
            ),
            const SizedBox(width: 4),
            NeoPressable(
              pressDepth: 1.5,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: palette.shadow,
                      offset: const Offset(2, 2),
                      blurRadius: 0,
                    ),
                  ],
                ),
                child: DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: palette.borderStrong,
                      width: AppBorderWidth.thin,
                    ),
                  ),
                  child: Semantics(
                    button: true,
                    label: 'Catat paket ${meal.name}',
                    child: Material(
                      color: palette.primary,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: Key('saved-meal-log-${meal.id}'),
                        onTap: onLog,
                        customBorder: const CircleBorder(),
                        overlayColor: WidgetStatePropertyAll(
                          palette.onPrimary.withValues(alpha: 0.12),
                        ),
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: Icon(
                            Icons.add_rounded,
                            size: 22,
                            color: palette.onPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ResultsBody extends ConsumerWidget {
  const _ResultsBody({
    required this.query,
    required this.group,
    required this.onOpenFood,
    required this.onToggleFavorite,
    required this.onEditFood,
    required this.onAddCustom,
  });

  final String query;
  final FoodGroup group;
  final ValueChanged<FoodItem> onOpenFood;
  final ValueChanged<FoodItem> onToggleFavorite;
  final ValueChanged<FoodItem> onEditFood;
  final VoidCallback onAddCustom;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final searchKey = FoodSearchQuery(query: query, group: group);
    final resultsAsync = ref.watch(foodSearchProvider(searchKey));
    final favoriteKeys =
        ref.watch(favoriteKeysProvider).value ?? const <String>{};
    final results = resultsAsync.value;
    final palette = context.palette;

    if (resultsAsync.isLoading && results == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (resultsAsync.hasError && results == null) {
      return EmptyState(
        icon: Icons.error_outline,
        title: 'Pencarian belum berhasil',
        message: 'Coba lagi sebentar lagi.',
        action: PrimaryButton(
          label: 'Coba lagi',
          expand: false,
          onPressed: () => ref.invalidate(foodSearchProvider(searchKey)),
        ),
      );
    }
    if (results == null || results.isEmpty) {
      final filtered = !group.isAll;
      return EmptyState(
        icon: Icons.search_off,
        title: filtered
            ? 'Belum ada makanan di kategori ini'
            : 'Makanan tidak ditemukan',
        message: filtered
            ? 'Coba kata lain, ganti kategori, atau tambahkan makanan sendiri.'
            : 'Coba kata lain atau tambahkan makanan sendiri.',
        action: PrimaryButton(
          key: const Key('food-empty-add-custom'),
          label: 'Tambah makanan sendiri',
          icon: Icons.add,
          expand: false,
          onPressed: onAddCustom,
        ),
      );
    }

    // Lazy list: header at index 0, then one row per result. Each row draws its
    // own hairlines (top on the first row, bottom on every row) so the list
    // keeps the bordered look without building all rows up front.
    return ListView.builder(
      key: const Key('food-results-list'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      itemCount: results.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'HASIL',
                    style: AppTypography.sectionLabelStyle(
                      palette.textSecondary,
                    ),
                  ),
                ),
                Text(
                  '${results.length} makanan',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 12,
                    height: 16 / 12,
                    fontWeight: FontWeight.w500,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          );
        }
        final rowIndex = index - 1;
        final food = results[rowIndex];
        return DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              top: rowIndex == 0
                  ? BorderSide(color: palette.outline)
                  : BorderSide.none,
              bottom: BorderSide(color: palette.outline),
            ),
          ),
          child: FadeSlideIn(
            delay: Duration(milliseconds: (rowIndex * 25).clamp(0, 200)),
            child: _FoodRow(
              food: food,
              isFavorite: favoriteKeys.contains(food.key),
              onTap: () => onOpenFood(food),
              onEdit: food.foodType == FoodType.user
                  ? () => onEditFood(food)
                  : null,
              onToggleFavorite: () => onToggleFavorite(food),
              showChevron: true,
            ),
          ),
        );
      },
    );
  }
}

/// Empty-query browse list for a selected category chip: all foods in the
/// group, alphabetical, with the same row actions as the results list.
class _GroupBrowseBody extends ConsumerWidget {
  const _GroupBrowseBody({
    required this.group,
    required this.onOpenFood,
    required this.onQuickAdd,
    required this.onToggleFavorite,
    required this.onEditFood,
    required this.onAddCustom,
  });

  final FoodGroup group;
  final ValueChanged<FoodItem> onOpenFood;
  final ValueChanged<FoodItem> onQuickAdd;
  final ValueChanged<FoodItem> onToggleFavorite;
  final ValueChanged<FoodItem> onEditFood;
  final VoidCallback onAddCustom;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final foodsAsync = ref.watch(foodGroupFoodsProvider(group));
    final favoriteKeys =
        ref.watch(favoriteKeysProvider).value ?? const <String>{};
    final foods = foodsAsync.value;
    final palette = context.palette;

    if (foodsAsync.isLoading && foods == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (foodsAsync.hasError && foods == null) {
      return EmptyState(
        icon: Icons.error_outline,
        title: 'Daftar makanan belum berhasil dimuat',
        message: 'Coba lagi sebentar lagi.',
        action: PrimaryButton(
          label: 'Coba lagi',
          expand: false,
          onPressed: () => ref.invalidate(foodGroupFoodsProvider(group)),
        ),
      );
    }
    if (foods == null || foods.isEmpty) {
      return EmptyState(
        key: const Key('food-category-empty'),
        icon: Icons.restaurant_menu_rounded,
        title: 'Belum ada makanan di kategori ini',
        message: 'Coba kategori lain atau tambahkan makanan sendiri.',
        action: PrimaryButton(
          key: const Key('food-category-empty-add-custom'),
          label: 'Tambah makanan sendiri',
          icon: Icons.add,
          expand: false,
          onPressed: onAddCustom,
        ),
      );
    }

    return ListView.builder(
      key: const Key('food-category-list'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      itemCount: foods.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    group.label.toUpperCase(),
                    style: AppTypography.sectionLabelStyle(
                      palette.textSecondary,
                    ),
                  ),
                ),
                Text(
                  '${foods.length} makanan',
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 12,
                    height: 16 / 12,
                    fontWeight: FontWeight.w500,
                    color: palette.textSecondary,
                  ),
                ),
              ],
            ),
          );
        }
        final rowIndex = index - 1;
        final food = foods[rowIndex];
        return DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              top: rowIndex == 0
                  ? BorderSide(color: palette.outline)
                  : BorderSide.none,
              bottom: BorderSide(color: palette.outline),
            ),
          ),
          child: FadeSlideIn(
            delay: Duration(milliseconds: (rowIndex * 25).clamp(0, 200)),
            child: _FoodRow(
              food: food,
              isFavorite: favoriteKeys.contains(food.key),
              onTap: () => onOpenFood(food),
              onQuickAdd: () => onQuickAdd(food),
              onEdit: food.foodType == FoodType.user
                  ? () => onEditFood(food)
                  : null,
              onToggleFavorite: () => onToggleFavorite(food),
            ),
          ),
        );
      },
    );
  }
}

/// Hairline-bounded list: 1px top/bottom lines and dividers between rows.
class _BorderedList extends StatelessWidget {
  const _BorderedList({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: palette.outline),
          bottom: BorderSide(color: palette.outline),
        ),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Container(height: 1, color: palette.outline),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.count});

  final String title;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      children: [
        Text(
          title,
          style: AppTypography.sectionLabelStyle(palette.textSecondary),
        ),
        if (count != null && count! > 0) ...[
          const SizedBox(width: 8),
          Text(
            '$count',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 12,
              height: 16 / 12,
              fontWeight: FontWeight.w600,
              color: palette.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: palette.outline),
          bottom: BorderSide(color: palette.outline),
        ),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: palette.textSecondary),
      ),
    );
  }
}

class _LoadingHint extends StatelessWidget {
  const _LoadingHint();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text('Memuat…', style: Theme.of(context).textTheme.bodySmall),
    );
  }
}

/// Hairline food row used in favorites, recents and search results.
///
/// Tap opens the portion sheet; the star toggles favorite; in the browse
/// sections the lime circular button logs the last portion in one tap. User
/// foods get a small edit button next to the star.
class _FoodRow extends StatelessWidget {
  const _FoodRow({
    required this.food,
    required this.isFavorite,
    required this.onTap,
    required this.onToggleFavorite,
    this.onQuickAdd,
    this.onEdit,
    this.showChevron = false,
  });

  final FoodItem food;
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback? onQuickAdd;
  final VoidCallback? onEdit;
  final VoidCallback onToggleFavorite;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isUserFood = food.foodType == FoodType.user;

    return PressableScale(
      child: InkWell(
        key: Key('food-tile-${food.foodType.name}-${food.foodId}'),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                FoodThumbnail(
                  name: food.name,
                  category: food.category,
                  imageUrl: food.imageUrl,
                  size: 44,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              food.name,
                              style: TextStyle(
                                fontFamily: AppTypography.fontFamily,
                                fontSize: 15,
                                height: 20 / 15,
                                fontWeight: FontWeight.w600,
                                letterSpacing: -0.1,
                                color: palette.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _SourceTag(
                            text: food.sourceBadge,
                            highlighted: isUserFood,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${formatKcal(food.kcal100g)} / 100 g',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: 13,
                          height: 18 / 13,
                          fontWeight: FontWeight.w500,
                          color: palette.textSecondary,
                          fontFeatures: AppTypography.tabularFigures,
                        ),
                      ),
                    ],
                  ),
                ),
                if (isUserFood && onEdit != null)
                  IconButton(
                    key: Key('food-edit-${food.foodId}'),
                    tooltip: 'Ubah makanan',
                    onPressed: onEdit,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 36,
                      minHeight: 40,
                    ),
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.edit_outlined,
                      size: 19,
                      color: palette.textSecondary,
                    ),
                  ),
                FavoriteStarButton(
                  buttonKey: Key(
                    'favorite-${food.foodType.name}-${food.foodId}',
                  ),
                  isFavorite: isFavorite,
                  onPressed: onToggleFavorite,
                ),
                if (showChevron)
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: palette.textSecondary,
                  )
                else ...[
                  const SizedBox(width: 4),
                  NeoPressable(
                    pressDepth: 1.5,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: palette.shadow,
                            offset: const Offset(2, 2),
                            blurRadius: 0,
                          ),
                        ],
                      ),
                      child: DecoratedBox(
                        position: DecorationPosition.foreground,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: palette.borderStrong,
                            width: AppBorderWidth.thin,
                          ),
                        ),
                        child: Semantics(
                          button: true,
                          label: 'Tambah cepat ${food.name}',
                          child: Material(
                            color: palette.primary,
                            shape: const CircleBorder(),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              key: Key(
                                'food-quick-add-${food.foodType.name}-${food.foodId}',
                              ),
                              onTap: onQuickAdd ?? onTap,
                              customBorder: const CircleBorder(),
                              overlayColor: WidgetStatePropertyAll(
                                palette.onPrimary.withValues(alpha: 0.12),
                              ),
                              child: SizedBox(
                                width: 44,
                                height: 44,
                                child: Icon(
                                  Icons.add_rounded,
                                  size: 22,
                                  color: palette.onPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Subtle data-source tag (e.g. TKPI / Buatan saya): 1px line, small caps.
class _SourceTag extends StatelessWidget {
  const _SourceTag({required this.text, this.highlighted = false});

  final String text;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: highlighted ? palette.primaryContainer : null,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: highlighted ? palette.accent : palette.border,
          width: 1,
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 10,
          height: 13 / 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: highlighted ? palette.textPrimary : palette.textSecondary,
        ),
      ),
    );
  }
}
