import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_providers.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/db_dates.dart';
import '../../../core/db/enums.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/sync/sync_status_header.dart';
import '../../../core/sync/sync_ui_providers.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/motion.dart';
import '../../../core/ui/neo_widgets.dart';
import '../../activity/activity_providers.dart';
import '../../foods/food_format.dart';
import '../../foods/food_models.dart';
import '../../foods/food_providers.dart';
import '../../foods/presentation/portion_sheet.dart';
import '../../onboarding/onboarding_providers.dart';
import '../../saved_meals/saved_meals_providers.dart';
import '../../water/presentation/water_card.dart';
import '../../water/water_providers.dart';
import '../diary_activity.dart';
import '../diary_notes_providers.dart';
import '../diary_providers.dart';
import '../diary_summary.dart';
import 'daily_share_sheet.dart';
import 'widgets/diary_day_header.dart';
import 'widgets/diary_meals_panel.dart';
import 'widgets/diary_summary_panel.dart';
import 'widgets/diary_support_widgets.dart';

/// Daily dashboard (`/`, "Hari Ini").
///
/// Reads the local Drift database reactively (entries + profile) and writes
/// only through the portion sheet / `SyncWriter`. When there is no signed-in
/// user — or the auth guard is disabled, which is the widget-test seam where no
/// database is available — it renders a minimal placeholder without touching
/// the database.
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(currentUserIdProvider);
    final guardEnabled = ref.watch(authGuardEnabledProvider);
    if (userId == null || !guardEnabled) {
      return const _HomePlaceholder();
    }
    return _DiaryView(userId: userId);
  }
}

class _HomePlaceholder extends StatelessWidget {
  const _HomePlaceholder();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Scaffold(
      key: const Key('home-page'),
      appBar: AppBar(title: const Text('Hari ini')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: NeoSurface(
            padding: const EdgeInsets.all(AppSpacing.xl),
            radius: AppRadius.lg,
            child: Text(
              'Belum ada catatan hari ini.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: palette.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DiaryView extends ConsumerStatefulWidget {
  const _DiaryView({required this.userId});

  final String userId;

  @override
  ConsumerState<_DiaryView> createState() => _DiaryViewState();
}

class _DiaryViewState extends ConsumerState<_DiaryView> {
  DateTime _day = dayOnly(DateTime.now());
  double _horizontalDragDx = 0;
  int _daySlideDirection = 0;

  DateTime get _today => dayOnly(DateTime.now());

  bool get _isToday => _day == _today;

  void _selectDay(DateTime target) {
    final next = dayOnly(target);
    if (next.isAfter(_today) || next == _day) return;
    setState(() {
      _daySlideDirection = next.isAfter(_day) ? 1 : -1;
      _day = next;
    });
  }

  void _shiftDay(int delta) {
    _selectDay(DateTime(_day.year, _day.month, _day.day + delta));
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    final dx = _horizontalDragDx;
    final velocity = details.primaryVelocity ?? 0;
    _horizontalDragDx = 0;
    final goNext = dx <= -48 || velocity <= -300;
    final goPrevious = dx >= 48 || velocity >= 300;
    if (goNext) {
      _shiftDay(1);
    } else if (goPrevious) {
      _shiftDay(-1);
    }
  }

  String _dateContext() {
    final formatted = formatDiaryDate(_day);
    if (_isToday) return formatted;
    final todayUtc = DateTime.utc(_today.year, _today.month, _today.day);
    final dayUtc = DateTime.utc(_day.year, _day.month, _day.day);
    final diff = todayUtc.difference(dayUtc).inDays;
    if (diff == 1) return 'Kemarin';
    if (diff > 1) return '$diff hari lalu';
    return formatted;
  }

  Future<void> _openSearch(Meal meal) async {
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    await router.push('/catat/cari?meal=${meal.name}&date=${dayKey(_day)}');
  }

  Future<void> _openActivities() async {
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    await router.push('/aktivitas');
  }

  Future<void> _handleRefresh() async {
    final trigger = ref.read(manualSyncTriggerProvider);
    try {
      await Future<void>.sync(trigger).timeout(const Duration(seconds: 12));
    } catch (error) {
      debugPrint('Diary: manual refresh failed: $error');
    }
  }

  Future<void> _editEntry(Entry entry) async {
    final userId = widget.userId;

    FoodItem? food;
    try {
      food = await ref
          .read(foodRepositoryProvider)
          .foodById(entry.foodType, entry.foodId);
    } catch (error) {
      debugPrint('Diary: food lookup failed: $error');
    }
    if (!mounted) return;

    final result = await showPortionSheet(
      context,
      userId: userId,
      food: food,
      entry: entry,
      initialMeal: entry.meal,
      loggedDate: parseDayKey(entry.loggedDate),
      servings: food?.servings ?? const [],
    );
    if (result == null || !mounted) return;

    final messenger = ScaffoldMessenger.maybeOf(context);
    if (result.deleted) {
      messenger?.showSnackBar(const SnackBar(content: Text('Catatan dihapus')));
    } else {
      messenger?.showSnackBar(
        const SnackBar(content: Text('Perubahan tersimpan')),
      );
    }
  }

  Future<void> _deleteEntryWithUndo(Entry entry) async {
    final writer = ref.read(syncWriterProvider);
    final trigger = ref.read(postWriteSyncTriggerProvider);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final changed = await writer.softDeleteEntry(entry.id);
      if (!changed) return;
      trigger();
      if (!mounted) return;
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(
          content: Text('${entry.nameSnapshot} dihapus'),
          action: SnackBarAction(
            key: const Key('snackbar-undo'),
            label: 'Undo',
            onPressed: () => unawaited(_restoreEntry(entry.id)),
          ),
        ),
      );
    } catch (error) {
      debugPrint('Diary: swipe delete failed: $error');
      messenger?.showSnackBar(
        const SnackBar(content: Text('Gagal menghapus catatan. Coba lagi.')),
      );
    }
  }

  Future<void> _restoreEntry(String id) async {
    try {
      final writer = ref.read(syncWriterProvider);
      final trigger = ref.read(postWriteSyncTriggerProvider);
      final restored = await writer.restoreEntry(id);
      if (restored != null) trigger();
    } catch (error) {
      debugPrint('Diary: restore entry failed: $error');
    }
  }

  /// Copies every live previous-day entry of [meal] to the selected day as new
  /// entries (fresh UUIDs, same portions and snapshot ratios), then offers an
  /// Undo snackbar that soft deletes the copies.
  Future<void> _copyYesterday(Meal meal, List<Entry> previous) async {
    if (previous.isEmpty) return;

    final userId = widget.userId;
    final writer = ref.read(syncWriterProvider);
    final trigger = ref.read(postWriteSyncTriggerProvider);
    final messenger = ScaffoldMessenger.maybeOf(context);
    final copiedIds = <String>[];

    try {
      for (final entry in previous) {
        if (entry.qtyG <= 0) continue;
        final factor = 100 / entry.qtyG;
        final saved = await writer.addEntry(
          userId: userId,
          name: entry.nameSnapshot,
          kcal100g: entry.kcal * factor,
          protein100g: entry.protein * factor,
          carb100g: entry.carb * factor,
          fat100g: entry.fat * factor,
          qtyG: entry.qtyG,
          meal: meal,
          loggedDate: _day,
          foodType: entry.foodType,
          foodId: entry.foodId,
          portionLabel: entry.portionLabel,
          source: EntrySource.manual,
        );
        copiedIds.add(saved.id);
      }
      if (copiedIds.isEmpty) return;
      trigger();
      if (!mounted) return;
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(
          content: Text('${copiedIds.length} item disalin dari kemarin'),
          action: SnackBarAction(
            key: const Key('snackbar-undo'),
            label: 'Undo',
            onPressed: () => unawaited(_undoCopied(copiedIds)),
          ),
        ),
      );
    } catch (error) {
      debugPrint('Diary: copy yesterday failed: $error');
    }
  }

  Future<void> _undoCopied(List<String> ids) async {
    final writer = ref.read(syncWriterProvider);
    final trigger = ref.read(postWriteSyncTriggerProvider);
    try {
      var changed = false;
      for (final id in ids) {
        final ok = await writer.softDeleteEntry(id);
        changed = changed || ok;
      }
      if (changed) trigger();
    } catch (error) {
      debugPrint('Diary: undo copy failed: $error');
    }
  }

  Future<void> _saveMealPreset(Meal meal, List<Entry> entries) async {
    if (entries.isEmpty) return;
    final totalKcal = entries.fold<double>(0, (sum, e) => sum + e.kcal);
    final name = await showDialog<String>(
      context: context,
      builder: (_) => SaveMealPresetDialog(
        initialName: '${mealLabel(meal)} rutin',
        itemCount: entries.length,
        totalKcal: totalKcal,
      ),
    );
    if (name == null || !mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final saved = await ref
          .read(savedMealsRepositoryProvider)
          .saveFromEntries(
            userId: widget.userId,
            name: name,
            entries: entries,
          );
      if (!mounted) return;
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(content: Text('Paket "${saved.name}" tersimpan')),
      );
    } catch (error) {
      debugPrint('Diary: save meal preset failed: $error');
      if (!mounted) return;
      messenger?.showSnackBar(
        const SnackBar(content: Text('Gagal menyimpan paket. Coba lagi.')),
      );
    }
  }

  Future<void> _editDailyNote(String? currentNote) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => DiaryNoteDialog(initialText: currentNote),
    );
    if (result == null || !mounted) return;
    await ref
        .read(diaryNoteRepositoryProvider)
        .saveNote(userId: widget.userId, day: dayKey(_day), text: result);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final profileAsync = ref.watch(profileProvider);
    final entriesAsync = ref.watch(dayEntriesProvider(dayKey(_day)));
    final previousDay = DateTime(_day.year, _day.month, _day.day - 1);
    final yesterdayAsync = ref.watch(dayEntriesProvider(dayKey(previousDay)));
    final activityAsync = ref.watch(
      diaryActivityProvider(dayOnly(DateTime.now())),
    );
    final caloriesOutAsync = ref.watch(caloriesOutProvider(dayKey(_day)));
    final fiberAsync = ref.watch(dayFiberProvider(dayKey(_day)));
    final waterAsync = ref.watch(waterDayProvider(dayKey(_day)));
    final noteAsync = ref.watch(diaryNoteProvider(dayKey(_day)));
    final profile = profileAsync.value;
    final entries = entriesAsync.value;

    final loading =
        (profileAsync.isLoading && !profileAsync.hasValue) ||
        (entriesAsync.isLoading && !entriesAsync.hasValue);

    return Scaffold(
      key: const Key('home-page'),
      backgroundColor: palette.background,
      body: SafeArea(
        bottom: false,
        child: loading || entries == null
            ? Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: const DiarySkeleton(),
                ),
              )
            : _buildContent(
                context,
                profile: profile,
                summary: DiarySummary.fromEntries(entries),
                yesterdayEntries: yesterdayAsync.value ?? const <Entry>[],
                activity: activityAsync.value,
                caloriesOut: caloriesOutAsync.value,
                fiberG: fiberAsync.value ?? 0,
                water: waterAsync.value ?? WaterDayState.empty,
                note: noteAsync.value,
              ),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context, {
    required Profile? profile,
    required DiarySummary summary,
    required List<Entry> yesterdayEntries,
    DiaryActivity? activity,
    CaloriesOutSummary? caloriesOut,
    double fiberG = 0,
    WaterDayState water = WaterDayState.empty,
    String? note,
  }) {
    final palette = context.palette;
    final targetKcal = (profile?.targetKcal ?? 0).toDouble();
    final consumed = summary.totals.kcal;
    final remaining = targetKcal - consumed;
    final dayLabel = _isToday ? 'Hari ini' : formatDiaryDate(_day);

    final String remainingCopy;
    if (remaining >= 0) {
      remainingCopy = 'Sisa ${formatKcal(remaining)} hari ini';
    } else {
      remainingCopy =
          'Hari ini ${formatKcal(consumed)}. '
          'Besok kita mulai lagi.';
    }

    final overTarget = remaining < 0;
    final dayPct = targetKcal <= 0
        ? 0
        : ((consumed / targetKcal) * 100).round();
    final dayFraction = targetKcal <= 0
        ? 0.0
        : (consumed / targetKcal).clamp(0.0, 1.0).toDouble();

    final protein = summary.totals.protein;
    final carb = summary.totals.carb;
    final fat = summary.totals.fat;
    final proteinTarget = (profile?.proteinG ?? 0).toDouble();
    final carbTarget = (profile?.carbG ?? 0).toDouble();
    final fatTarget = (profile?.fatG ?? 0).toDouble();
    final yesterdayByMeal = <Meal, List<Entry>>{
      for (final meal in Meal.values)
        meal: [
          for (final entry in yesterdayEntries)
            if (entry.meal == meal) entry,
        ],
    };
    final copyableMeals = [
      for (final meal in Meal.values)
        if (yesterdayByMeal[meal]!.isNotEmpty) meal,
    ];

    final heroCard = RepaintBoundary(
      child: DiaryHeroCard(
        label: overTarget ? 'LEBIH HARI INI' : 'SISA HARI INI',
        value: remaining.abs(),
        consumed: consumed,
        targetKcal: targetKcal,
        remainingCopy: remainingCopy,
        dayPct: dayPct,
        dayFraction: dayFraction,
        overTarget: overTarget,
        onShare: () => unawaited(
          showDailyShareSheet(
            context,
            dateLabel: formatDiaryDate(_day),
            consumedKcal: consumed,
            targetKcal: targetKcal,
            proteinG: protein,
            carbG: carb,
            fatG: fat,
            fiberG: fiberG,
            water: water,
            activityKcal: caloriesOut?.activityKcal.round() ?? 0,
            streak: activity?.streak ?? 0,
          ),
        ),
      ),
    );

    final macroSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NeoSectionHeader(
          title: 'MAKRO',
          markerColor: palette.primary,
          textColor: palette.textSecondary,
        ),
        const SizedBox(height: 8),
        RepaintBoundary(
          child: DiaryMacroBento(
            protein: protein,
            proteinTarget: proteinTarget,
            carb: carb,
            carbTarget: carbTarget,
            fat: fat,
            fatTarget: fatTarget,
            targetKcal: targetKcal,
            dayPct: dayPct,
            dayFraction: dayFraction,
          ),
        ),
      ],
    );

    final mealsWidgets = <Widget>[
      if (summary.isEmpty) ...[
        DiaryEmptyDayCard(
          onLogBreakfast: () => unawaited(_openSearch(Meal.breakfast)),
        ),
        if (copyableMeals.isNotEmpty) ...[
          const SizedBox(height: 14),
          RepaintBoundary(
            child: DiaryYesterdayCopyList(
              children: [
                for (final meal in copyableMeals)
                  DiaryCopyYesterdayRow(
                    meal: meal,
                    count: yesterdayByMeal[meal]!.length,
                    showMealLabel: true,
                    onCopy: () => unawaited(
                      _copyYesterday(meal, yesterdayByMeal[meal]!),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ] else
        for (var i = 0; i < Meal.values.length; i++) ...[
          if (i > 0) const SizedBox(height: 14),
          RepaintBoundary(
            child: FadeSlideIn(
              delay: Duration(milliseconds: i * 40),
              child: DiaryMealSection(
                meal: Meal.values[i],
                entries: summary.entriesFor(Meal.values[i]),
                subtotalKcal: summary.subtotalKcal(Meal.values[i]),
                yesterdayCount: yesterdayByMeal[Meal.values[i]]!.length,
                onCopyYesterday: yesterdayByMeal[Meal.values[i]]!.isEmpty
                    ? null
                    : () => unawaited(
                        _copyYesterday(
                          Meal.values[i],
                          yesterdayByMeal[Meal.values[i]]!,
                        ),
                      ),
                onAdd: () => unawaited(_openSearch(Meal.values[i])),
                onSavePreset: summary.entriesFor(Meal.values[i]).isEmpty
                    ? null
                    : () => unawaited(
                        _saveMealPreset(
                          Meal.values[i],
                          summary.entriesFor(Meal.values[i]),
                        ),
                      ),
                onTapEntry: (entry) => unawaited(_editEntry(entry)),
                onDeleteEntry: _deleteEntryWithUndo,
              ),
            ),
          ),
        ],
    ];

    final waterCard = WaterTrackerCard(day: dayKey(_day));
    final noteCard = DiaryNoteCard(
      note: note,
      onEdit: () => unawaited(_editDailyNote(note)),
    );

    return GestureDetector(
      key: const Key('diary-swipe-area'),
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => _horizontalDragDx = 0,
      onHorizontalDragUpdate: (details) =>
          _horizontalDragDx += details.delta.dx,
      onHorizontalDragEnd: _onHorizontalDragEnd,
      child: RefreshIndicator(
        key: const Key('diary-home-refresh'),
        onRefresh: _handleRefresh,
        color: palette.textPrimary,
        backgroundColor: palette.surface,
        child: SingleChildScrollView(
          key: const Key('diary-home-scroll'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 820;
              return Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: isWide ? 1120 : 480),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SyncStatusHeader(),
                      DiaryDayNavigation(
                        label: dayLabel,
                        contextLabel: _dateContext(),
                        streak: activity?.streak ?? 0,
                        isToday: _isToday,
                        onPrevious: () => _shiftDay(-1),
                        onNext: _isToday ? null : () => _shiftDay(1),
                        onJumpToday:
                            _isToday ? null : () => _selectDay(_today),
                      ),
                      const SizedBox(height: 10),
                      DiaryWeekStrip(
                        selectedDay: _day,
                        today: _today,
                        loggedDays: activity?.loggedDays ?? const <String>{},
                        onSelectDay: _selectDay,
                      ),
                      const SizedBox(height: 16),
                      DiaryDayContentSwitcher(
                        dayKeyValue: dayKey(_day),
                        direction: _daySlideDirection,
                        child: KeyedSubtree(
                          key: ValueKey<String>(dayKey(_day)),
                          child: NeoAdaptiveTwoColumn(
                            maxMobileWidth: 480,
                            leftFlex: 5,
                            rightFlex: 6,
                            left: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                heroCard,
                                const SizedBox(height: 16),
                                macroSection,
                                if (!summary.isEmpty) ...[
                                  const SizedBox(height: 12),
                                  DiaryFiberStrip(fiberG: fiberG),
                                ],
                                const SizedBox(height: 14),
                                waterCard,
                                if (caloriesOut != null) ...[
                                  const SizedBox(height: 12),
                                  DiaryCaloriesOutCard(
                                    summary: caloriesOut,
                                    consumed: consumed,
                                    onAddActivity: () =>
                                        unawaited(_openActivities()),
                                  ),
                                ],
                                if (activity != null) ...[
                                  const SizedBox(height: 12),
                                  DiaryWeeklySummaryStrip(
                                    summary: activity.weekly,
                                  ),
                                ],
                                const SizedBox(height: 14),
                                noteCard,
                              ],
                            ),
                            right: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: mealsWidgets,
                            ),
                            mobileChildren: [
                              heroCard,
                              const SizedBox(height: 16),
                              macroSection,
                              if (!summary.isEmpty) ...[
                                const SizedBox(height: 12),
                                DiaryFiberStrip(fiberG: fiberG),
                              ],
                              const SizedBox(height: 18),
                              ...mealsWidgets,
                              const SizedBox(height: 18),
                              waterCard,
                              if (caloriesOut != null) ...[
                                const SizedBox(height: 12),
                                DiaryCaloriesOutCard(
                                  summary: caloriesOut,
                                  consumed: consumed,
                                  onAddActivity: () =>
                                      unawaited(_openActivities()),
                                ),
                              ],
                              if (activity != null) ...[
                                const SizedBox(height: 12),
                                DiaryWeeklySummaryStrip(
                                  summary: activity.weekly,
                                ),
                              ],
                              const SizedBox(height: 14),
                              noteCard,
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
