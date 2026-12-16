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
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/food_thumbnail.dart';
import '../../../core/ui/fuel_gauge.dart';
import '../../../core/ui/motion.dart';
import '../../../core/ui/primary_button.dart';
import '../../activity/activity_providers.dart';
import '../../foods/food_format.dart';
import '../../foods/food_models.dart';
import '../../foods/food_providers.dart';
import '../../foods/presentation/portion_sheet.dart';
import '../../onboarding/onboarding_providers.dart';
import '../diary_activity.dart';
import '../diary_providers.dart';
import '../diary_summary.dart';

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
          child: Text(
            'Belum ada catatan hari ini.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: palette.textSecondary),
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

  DateTime get _today => dayOnly(DateTime.now());

  bool get _isToday => _day == _today;

  void _shiftDay(int delta) {
    final next = DateTime(_day.year, _day.month, _day.day + delta);
    if (next.isAfter(_today)) return;
    setState(() => _day = next);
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
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: loading || entries == null
                ? const _DiarySkeleton()
                : _buildContent(
                    context,
                    profile: profile,
                    summary: DiarySummary.fromEntries(entries),
                    yesterdayEntries: yesterdayAsync.value ?? const <Entry>[],
                    activity: activityAsync.value,
                    caloriesOut: caloriesOutAsync.value,
                  ),
          ),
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SyncStatusHeader(),
              _DayNavigation(
                label: dayLabel,
                contextLabel: _dateContext(),
                streak: activity?.streak ?? 0,
                onPrevious: () => _shiftDay(-1),
                onNext: _isToday ? null : () => _shiftDay(1),
              ),
              const SizedBox(height: 4),
              // Perf note: scroll smoothness was not profiled with DevTools here.
              // Structural measures: RepaintBoundary around the hero, bento and
              // every meal section; const spacers; lazy search results elsewhere.
              RepaintBoundary(
                child: _HeroSection(
                  label: overTarget ? 'LEBIH HARI INI' : 'SISA HARI INI',
                  value: remaining.abs(),
                  consumed: consumed,
                  targetKcal: targetKcal,
                  remainingCopy: remainingCopy,
                ),
              ),
              const SizedBox(height: 12),
              FuelGauge(
                key: const Key('diary-fuel-gauge'),
                fraction: dayFraction,
                leftCaption: '$dayPct% dari target',
                leftValue: dayPct.toDouble(),
                leftFormatter: (v) => '${v.round()}% dari target',
                rightCaption: 'Target ${formatKcal(targetKcal)}',
              ),
              const SizedBox(height: 16),
              const _SectionLabel('MAKRO'),
              const SizedBox(height: 8),
              RepaintBoundary(
                child: _MacroBento(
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
              if (activity != null) ...[
                const SizedBox(height: 12),
                _WeeklySummaryStrip(summary: activity.weekly),
              ],
              if (caloriesOut != null) ...[
                const SizedBox(height: 12),
                _CaloriesOutCard(
                  summary: caloriesOut,
                  consumed: consumed,
                  onAddActivity: () => unawaited(_openActivities()),
                ),
              ],
              const SizedBox(height: 20),
              if (summary.isEmpty) ...[
                _EmptyDayCard(
                  onLogBreakfast: () => unawaited(_openSearch(Meal.breakfast)),
                ),
                if (copyableMeals.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  RepaintBoundary(
                    child: _YesterdayCopyList(
                      children: [
                        for (final meal in copyableMeals)
                          _CopyYesterdayRow(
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
                  if (i > 0) const SizedBox(height: 16),
                  RepaintBoundary(
                    child: FadeSlideIn(
                      delay: Duration(milliseconds: i * 40),
                      child: _MealSection(
                        meal: Meal.values[i],
                        entries: summary.entriesFor(Meal.values[i]),
                        subtotalKcal: summary.subtotalKcal(Meal.values[i]),
                        yesterdayCount: yesterdayByMeal[Meal.values[i]]!.length,
                        onCopyYesterday:
                            yesterdayByMeal[Meal.values[i]]!.isEmpty
                            ? null
                            : () => unawaited(
                                _copyYesterday(
                                  Meal.values[i],
                                  yesterdayByMeal[Meal.values[i]]!,
                                ),
                              ),
                        onAdd: () => unawaited(_openSearch(Meal.values[i])),
                        onTapEntry: (entry) => unawaited(_editEntry(entry)),
                        onDeleteEntry: _deleteEntryWithUndo,
                      ),
                    ),
                  ),
                ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTypography.sectionLabelStyle(
        color ?? context.palette.textSecondary,
      ),
    );
  }
}

class _DayNavigation extends StatelessWidget {
  const _DayNavigation({
    required this.label,
    required this.contextLabel,
    required this.onPrevious,
    required this.onNext,
    this.streak = 0,
  });

  final String label;
  final String contextLabel;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;
  final int streak;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      children: [
        IconButton(
          key: const Key('diary-prev-day'),
          tooltip: 'Hari sebelumnya',
          onPressed: onPrevious,
          iconSize: 22,
          padding: const EdgeInsets.all(6),
          constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
          visualDensity: VisualDensity.compact,
          style: IconButton.styleFrom(
            foregroundColor: palette.textPrimary,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                key: const Key('diary-day-label'),
                style: TextStyle(
                  fontFamily: AppTypography.displayFontFamily,
                  fontSize: 16,
                  height: 20 / 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                  color: palette.textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
              Text(
                contextLabel,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 12,
                  height: 16 / 12,
                  fontWeight: FontWeight.w500,
                  color: palette.textSecondary,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (streak >= 1) ...[
                const SizedBox(height: 4),
                _StreakChip(streak: streak),
              ],
            ],
          ),
        ),
        IconButton(
          key: const Key('diary-next-day'),
          tooltip: 'Hari berikutnya',
          onPressed: onNext,
          iconSize: 22,
          padding: const EdgeInsets.all(6),
          constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
          visualDensity: VisualDensity.compact,
          style: IconButton.styleFrom(
            foregroundColor: palette.textPrimary,
            disabledForegroundColor: palette.textSecondary.withValues(
              alpha: 0.35,
            ),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );
  }
}

/// Small streak pill shown next to the day label: orange dot + "N hari beruntun".
class _StreakChip extends StatelessWidget {
  const _StreakChip({required this.streak});

  final int streak;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      container: true,
      label: 'Rangkaian $streak hari mencatat',
      child: Container(
        key: const Key('diary-streak'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: palette.outline),
          color: palette.surface,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: palette.accent,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '$streak hari beruntun',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 11,
                height: 14 / 11,
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
                fontFeatures: AppTypography.tabularFigures,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact hairline surface under the macro bento with the rolling 7-day recap.
class _WeeklySummaryStrip extends StatelessWidget {
  const _WeeklySummaryStrip({required this.summary});

  final WeeklySummary summary;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final copy = summary.isEmpty
        ? 'Belum ada catatan minggu ini'
        : '7 hari terakhir · rata-rata ${formatKcal(summary.averageKcal)} · '
              '${summary.daysLogged} hari tercatat';
    return Container(
      key: const Key('diary-weekly-summary'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.outline),
      ),
      child: Text(
        copy,
        style: TextStyle(
          fontFamily: AppTypography.fontFamily,
          fontSize: 12,
          height: 16 / 12,
          fontWeight: FontWeight.w500,
          color: palette.textSecondary,
          fontFeatures: AppTypography.tabularFigures,
        ),
      ),
    );
  }
}

/// Compact hairline surface under the macro bento with today's estimated
/// calories out (TDEE + logged activities) and the energy balance.
class _CaloriesOutCard extends StatelessWidget {
  const _CaloriesOutCard({
    required this.summary,
    required this.consumed,
    required this.onAddActivity,
  });

  final CaloriesOutSummary summary;
  final double consumed;
  final VoidCallback onAddActivity;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final totalOut = summary.totalOutKcal;
    final hasOut = totalOut != null;

    final valueText = hasOut
        ? formatKcal(totalOut)
        : summary.activityKcal > 0
        ? formatKcal(summary.activityKcal)
        : '—';
    final breakdown = hasOut
        ? 'TDEE ${formatKcal(summary.tdee!)} + aktivitas '
              '${formatKcal(summary.activityKcal)}'
        : summary.activityKcal > 0
        ? 'Aktivitas ${formatKcal(summary.activityKcal)} · TDEE belum '
              'tersedia'
        : 'TDEE belum tersedia — catat berat badan';

    String? balance;
    if (hasOut) {
      if (consumed <= 0) {
        balance = 'Belum ada makanan tercatat';
      } else {
        final net = consumed - totalOut;
        if (net.abs() < 1) {
          balance = 'Energi masuk dan keluar seimbang';
        } else if (net < 0) {
          balance = 'Defisit ${formatKcal(net.abs())} hari ini';
        } else {
          balance = 'Surplus ${formatKcal(net)} hari ini';
        }
      }
    }

    final labelStyle = TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: 12,
      height: 16 / 12,
      fontWeight: FontWeight.w500,
      color: palette.textSecondary,
      fontFeatures: AppTypography.tabularFigures,
    );

    return Container(
      key: const Key('diary-calories-out'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'KALORI KELUAR',
                  style: AppTypography.sectionLabelStyle(palette.textSecondary),
                ),
              ),
              TextButton.icon(
                key: const Key('diary-activity-add'),
                onPressed: onAddActivity,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  foregroundColor: palette.textPrimary,
                ),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Catat aktivitas'),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            valueText,
            key: const Key('diary-calories-out-total'),
            style: TextStyle(
              fontFamily: AppTypography.displayFontFamily,
              fontSize: 22,
              height: 26 / 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: palette.textPrimary,
              fontFeatures: AppTypography.tabularFigures,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            breakdown,
            key: const Key('diary-calories-out-breakdown'),
            style: labelStyle,
          ),
          if (balance != null) ...[
            const SizedBox(height: 6),
            Text(
              balance,
              key: const Key('diary-energy-balance'),
              style: labelStyle.copyWith(
                fontWeight: FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HeroSection extends StatelessWidget {
  const _HeroSection({
    required this.label,
    required this.value,
    required this.consumed,
    required this.targetKcal,
    required this.remainingCopy,
  });

  final String label;
  final double value;
  final double consumed;
  final double targetKcal;
  final String remainingCopy;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final sublineStyle = TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: 14,
      height: 20 / 14,
      fontWeight: FontWeight.w600,
      color: palette.textSecondary,
      fontFeatures: AppTypography.tabularFigures,
    );
    final unitStyle = TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: 16,
      height: 20 / 16,
      fontWeight: FontWeight.w600,
      color: palette.textSecondary,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionLabel(label, color: palette.textSecondary),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              AnimatedCountText(
                value: value,
                format: (v) => formatKcalNumber(v),
                textKey: const Key('diary-remaining-value'),
                style: AppTypography.heroStyle(palette.textPrimary),
              ),
              const SizedBox(width: 8),
              Text('kkal', style: unitStyle),
            ],
          ),
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            Text(
              '${formatKcalNumber(consumed)} / ${formatKcalNumber(targetKcal)}',
              key: const Key('diary-consumed-target'),
              style: sublineStyle,
            ),
            const SizedBox(width: 4),
            Text(
              'kkal',
              style: sublineStyle.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          remainingCopy,
          key: const Key('diary-remaining-copy'),
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: 13,
            height: 18 / 13,
            fontWeight: FontWeight.w500,
            color: palette.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _MacroBento extends StatelessWidget {
  const _MacroBento({
    required this.protein,
    required this.proteinTarget,
    required this.carb,
    required this.carbTarget,
    required this.fat,
    required this.fatTarget,
    required this.targetKcal,
    required this.dayPct,
    required this.dayFraction,
  });

  final double protein;
  final double proteinTarget;
  final double carb;
  final double carbTarget;
  final double fat;
  final double fatTarget;
  final double targetKcal;
  final int dayPct;
  final double dayFraction;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    String macroValue(double value, double target) =>
        '${formatQuantity(value)} / ${formatQuantity(target)} g';

    String macroCaption(double value, double target) {
      if (target <= 0) return 'tanpa target';
      final left = target - value;
      if (left <= 0) return 'tercapai';
      return 'kurang ${formatQuantity(left)} g';
    }

    double fraction(double value, double target) {
      if (target <= 0 || !value.isFinite) return 0;
      return (value / target).clamp(0.0, 1.0).toDouble();
    }

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _StatTile(
                key: const Key('diary-stat-protein'),
                label: 'Protein',
                value: macroValue(protein, proteinTarget),
                caption: macroCaption(protein, proteinTarget),
                accent: palette.protein,
                fraction: fraction(protein, proteinTarget),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatTile(
                key: const Key('diary-stat-carb'),
                label: 'Karbo',
                value: macroValue(carb, carbTarget),
                caption: macroCaption(carb, carbTarget),
                accent: palette.carb,
                fraction: fraction(carb, carbTarget),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _StatTile(
                key: const Key('diary-stat-fat'),
                label: 'Lemak',
                value: macroValue(fat, fatTarget),
                caption: macroCaption(fat, fatTarget),
                accent: palette.fat,
                fraction: fraction(fat, fatTarget),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatTile(
                key: const Key('diary-stat-target'),
                label: 'Target',
                value: formatKcal(targetKcal),
                caption: '$dayPct% terpakai',
                accent: palette.primary,
                fraction: dayFraction,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Bento stat tile: the only surface layer on the dashboard. 1px outline,
/// radius 16, no shadow. Macro color appears as a small top bar and fill.
class _StatTile extends StatelessWidget {
  const _StatTile({
    super.key,
    required this.label,
    required this.value,
    required this.caption,
    required this.accent,
    required this.fraction,
  });

  final String label;
  final String value;
  final String caption;
  final Color accent;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fill = fraction.isFinite ? fraction.clamp(0.0, 1.0).toDouble() : 0.0;
    return Semantics(
      container: true,
      label: '$label $value, $caption',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: palette.outline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  width: 20,
                  height: 3,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 12,
                  height: 16 / 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: palette.textSecondary,
                ),
              ),
              const SizedBox(height: 2),
              SizedBox(
                height: 28,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: AppTypography.statValueStyle(palette.textPrimary),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 11,
                  height: 14 / 11,
                  fontWeight: FontWeight.w600,
                  color: palette.textSecondary,
                  fontFeatures: AppTypography.tabularFigures,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 4,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: ColoredBox(
                    color: palette.outline,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: fill,
                        heightFactor: 1,
                        child: ColoredBox(color: accent),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyDayCard extends StatelessWidget {
  const _EmptyDayCard({required this.onLogBreakfast});

  final VoidCallback onLogBreakfast;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      key: const Key('diary-empty-state'),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.outline),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: palette.primaryContainer,
            ),
            child: Icon(
              Icons.restaurant_outlined,
              size: 22,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Belum ada catatan',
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
          const SizedBox(height: 4),
          Text(
            'Mulai dari sarapan?',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 14,
              height: 20 / 14,
              fontWeight: FontWeight.w500,
              color: palette.textSecondary,
            ),
          ),
          const SizedBox(height: 14),
          PrimaryButton(
            key: const Key('diary-empty-cta'),
            label: 'Catat sarapan',
            icon: Icons.add_rounded,
            expand: false,
            onPressed: onLogBreakfast,
          ),
        ],
      ),
    );
  }
}

/// Compact list wrapper for "Sama seperti kemarin" rows shown below the empty
/// day card when the previous day had entries.
class _YesterdayCopyList extends StatelessWidget {
  const _YesterdayCopyList({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Container(height: 1, color: palette.outline),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: children[i],
            ),
          ],
        ],
      ),
    );
  }
}

/// One compact Fuel row: "Sama seperti kemarin · N item" + Salin action.
class _CopyYesterdayRow extends StatelessWidget {
  const _CopyYesterdayRow({
    required this.meal,
    required this.count,
    required this.onCopy,
    this.showMealLabel = false,
  });

  final Meal meal;
  final int count;
  final VoidCallback onCopy;
  final bool showMealLabel;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final row = Row(
      children: [
        Icon(Icons.replay_rounded, size: 16, color: palette.textSecondary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Sama seperti kemarin · $count item',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 13,
              height: 18 / 13,
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
            ),
          ),
        ),
        TextButton(
          key: Key('diary-copy-yesterday-${meal.name}'),
          onPressed: onCopy,
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 40),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: const Text('Salin'),
        ),
      ],
    );
    if (!showMealLabel) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: row,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 12),
        _SectionLabel(mealLabel(meal).toUpperCase()),
        const SizedBox(height: 2),
        row,
        const SizedBox(height: 4),
      ],
    );
  }
}

class _MealSection extends StatelessWidget {
  const _MealSection({
    required this.meal,
    required this.entries,
    required this.subtotalKcal,
    required this.onAdd,
    required this.onTapEntry,
    required this.onDeleteEntry,
    this.yesterdayCount = 0,
    this.onCopyYesterday,
  });

  final Meal meal;
  final List<Entry> entries;
  final double subtotalKcal;
  final VoidCallback onAdd;
  final ValueChanged<Entry> onTapEntry;
  final Future<void> Function(Entry entry) onDeleteEntry;
  final int yesterdayCount;
  final VoidCallback? onCopyYesterday;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isEmpty = entries.isEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: _SectionLabel(mealLabel(meal).toUpperCase())),
            const SizedBox(width: 12),
            Text(
              formatKcal(subtotalKcal),
              key: Key('diary-subtotal-${meal.name}'),
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 12,
                height: 16 / 12,
                fontWeight: FontWeight.w700,
                color: isEmpty ? palette.textSecondary : palette.textPrimary,
                fontFeatures: AppTypography.tabularFigures,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: palette.outline),
              bottom: BorderSide(color: palette.outline),
            ),
          ),
          child: isEmpty
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (yesterdayCount > 0 && onCopyYesterday != null) ...[
                      _CopyYesterdayRow(
                        meal: meal,
                        count: yesterdayCount,
                        onCopy: onCopyYesterday!,
                      ),
                      Container(height: 1, color: palette.outline),
                    ],
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Belum ada catatan.',
                        key: Key('diary-empty-${meal.name}'),
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: 13,
                          height: 18 / 13,
                          fontWeight: FontWeight.w500,
                          color: palette.textSecondary,
                        ),
                      ),
                    ),
                  ],
                )
              : Column(
                  children: [
                    for (var i = 0; i < entries.length; i++) ...[
                      if (i > 0) Container(height: 1, color: palette.outline),
                      Dismissible(
                        key: ValueKey('diary-dismiss-${entries[i].id}'),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          color: palette.danger.withValues(alpha: 0.12),
                          child: Icon(
                            Icons.delete_outline_rounded,
                            color: palette.danger,
                          ),
                        ),
                        confirmDismiss: (_) async {
                          await onDeleteEntry(entries[i]);
                          return false;
                        },
                        child: _FoodRow(
                          entry: entries[i],
                          onTap: () => onTapEntry(entries[i]),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            key: Key('diary-add-${meal.name}'),
            onPressed: onAdd,
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 44),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('+ Tambah'),
          ),
        ),
      ],
    );
  }
}

class _FoodRow extends StatelessWidget {
  const _FoodRow({required this.entry, required this.onTap});

  final Entry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return PressableScale(
      child: InkWell(
        key: Key('diary-entry-${entry.id}'),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 46),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                FoodThumbnail(name: entry.nameSnapshot, size: 40),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        entry.nameSnapshot,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: 15,
                          height: 20 / 15,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.1,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        entryPortionText(entry),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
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
                const SizedBox(width: 12),
                Text(
                  formatKcal(entry.kcal),
                  key: Key('diary-entry-kcal-${entry.id}'),
                  style: AppTypography.numberStyle(palette.textPrimary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DiarySkeleton extends StatelessWidget {
  const _DiarySkeleton();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final bone = palette.outline.withValues(alpha: 0.55);

    Widget bar({double height = 16, double? width, double radius = 8}) =>
        Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: bone,
            borderRadius: BorderRadius.circular(radius),
          ),
        );

    return ListView(
      key: const Key('diary-skeleton'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
      children: [
        Center(
          child: Column(
            children: [
              SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Memuat catatanmu…',
                key: const Key('diary-loading-label'),
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 13,
                  height: 18 / 13,
                  fontWeight: FontWeight.w600,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            bar(width: 48, height: 48, radius: 24),
            bar(width: 120, height: 18),
            bar(width: 48, height: 48, radius: 24),
          ],
        ),
        const SizedBox(height: 24),
        bar(width: 110, height: 12),
        const SizedBox(height: 10),
        bar(width: 180, height: 64, radius: 12),
        const SizedBox(height: 14),
        bar(width: 140, height: 14),
        const SizedBox(height: 20),
        bar(height: 10, radius: 999),
        const SizedBox(height: 28),
        Row(
          children: [
            Expanded(child: bar(height: 120, radius: 16)),
            const SizedBox(width: 12),
            Expanded(child: bar(height: 120, radius: 16)),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: bar(height: 120, radius: 16)),
            const SizedBox(width: 12),
            Expanded(child: bar(height: 120, radius: 16)),
          ],
        ),
      ],
    );
  }
}
