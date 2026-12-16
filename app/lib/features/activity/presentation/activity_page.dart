import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/db_dates.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/motion.dart';
import '../../../core/ui/primary_button.dart';
import '../../foods/food_format.dart';
import '../../foods/food_providers.dart';
import '../../onboarding/onboarding_providers.dart';
import '../activity_providers.dart';
import 'activity_log_sheet.dart';

/// Activity log (`/aktivitas`): today's MET-based activities, their burned
/// calories, the estimated daily calories out (TDEE + activities) and actions
/// to add/delete activities.
class ActivityPage extends ConsumerWidget {
  const ActivityPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) {
      return const _ActivityPlaceholder();
    }
    return _ActivityView(userId: userId);
  }
}

class _ActivityPlaceholder extends StatelessWidget {
  const _ActivityPlaceholder();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Scaffold(
      key: const Key('activity-page'),
      backgroundColor: palette.background,
      body: SafeArea(
        child: Center(
          child: Text(
            'Belum ada aktivitas.',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: palette.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _openAddSheet(
  BuildContext context,
  WidgetRef ref, {
  required String userId,
  required double? latestWeightKg,
}) async {
  final saved = await showActivityLogSheet(
    context,
    userId: userId,
    day: dayOnly(DateTime.now()),
    latestWeightKg: latestWeightKg,
  );
  if (saved != true || !context.mounted) return;
  ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(const SnackBar(content: Text('Aktivitas tersimpan')));
}

Future<void> _swipeDeleteActivity(
  BuildContext context,
  WidgetRef ref,
  Activity activity,
) async {
  final writer = ref.read(syncWriterProvider);
  final trigger = ref.read(postWriteSyncTriggerProvider);
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    final changed = await writer.softDeleteActivity(activity.id);
    if (!changed) return;
    trigger();
    if (!context.mounted) return;
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        content: Text('${activity.activityName} dihapus'),
        action: SnackBarAction(
          key: const Key('snackbar-undo'),
          label: 'Undo',
          onPressed: () => unawaited(() async {
            try {
              final restored = await writer.restoreActivity(activity.id);
              if (restored != null) trigger();
            } catch (error) {
              debugPrint('ActivityPage: restore failed: $error');
            }
          }()),
        ),
      ),
    );
  } catch (error) {
    debugPrint('ActivityPage: swipe delete failed: $error');
    if (context.mounted) {
      messenger?.showSnackBar(
        const SnackBar(content: Text('Gagal menghapus aktivitas. Coba lagi.')),
      );
    }
  }
}

Future<void> _deleteActivity(
  BuildContext context,
  WidgetRef ref,
  Activity activity,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Hapus aktivitas?'),
      content: Text(
        'Hapus ${activity.activityName} (${activity.durationMin} menit) dari '
        'catatan hari ini?',
      ),
      actions: [
        TextButton(
          key: const Key('activity-delete-cancel'),
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('activity-delete-confirm'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Hapus'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;

  try {
    final changed = await ref
        .read(syncWriterProvider)
        .softDeleteActivity(activity.id);
    if (changed) {
      ref.read(postWriteSyncTriggerProvider)();
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(const SnackBar(content: Text('Aktivitas dihapus')));
      }
    }
  } catch (error) {
    debugPrint('ActivityPage: delete failed: $error');
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Gagal menghapus aktivitas. Coba lagi.')),
      );
    }
  }
}

void _goBack(BuildContext context) {
  final router = GoRouter.maybeOf(context);
  if (router != null && router.canPop()) {
    router.pop();
    return;
  }
  if (Navigator.of(context).canPop()) {
    Navigator.of(context).pop();
  }
}

class _ActivityView extends ConsumerWidget {
  const _ActivityView({required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final today = dayOnly(DateTime.now());
    final day = dayKey(today);
    final activitiesAsync = ref.watch(dayActivitiesProvider(day));
    final summaryAsync = ref.watch(caloriesOutProvider(day));
    final latestWeightAsync = ref.watch(latestWeightKgProvider);

    final activities = activitiesAsync.value;
    final summary = summaryAsync.value ?? CaloriesOutSummary.empty;
    final latestWeight = latestWeightAsync.value;

    return Scaffold(
      key: const Key('activity-page'),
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
                  padding: const EdgeInsets.fromLTRB(12, 8, 20, 4),
                  child: Row(
                    children: [
                      IconButton(
                        key: const Key('activity-back'),
                        tooltip: 'Kembali',
                        onPressed: () => _goBack(context),
                        icon: const Icon(Icons.arrow_back_rounded),
                        color: palette.textPrimary,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Aktivitas',
                              style: AppTypography.h1Style(palette.textPrimary),
                            ),
                            Text(
                              formatDiaryDate(today),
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
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 64),
                    children: [
                      _ActivitySummaryCard(summary: summary),
                      const SizedBox(height: AppSpacing.lg),
                      PrimaryButton(
                        key: const Key('activity-add'),
                        label: 'Catat aktivitas',
                        icon: Icons.add_rounded,
                        onPressed: () => unawaited(
                          _openAddSheet(
                            context,
                            ref,
                            userId: userId,
                            latestWeightKg: latestWeight,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'AKTIVITAS HARI INI',
                        style: AppTypography.sectionLabelStyle(
                          palette.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (activities == null)
                        const _ActivitySkeleton()
                      else if (activities.isEmpty)
                        const _ActivityEmpty()
                      else
                        Container(
                          decoration: BoxDecoration(
                            color: palette.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: palette.outline),
                          ),
                          child: Column(
                            children: [
                              for (var i = 0; i < activities.length; i++) ...[
                                if (i > 0)
                                  Container(height: 1, color: palette.outline),
                                FadeSlideIn(
                                  delay: Duration(
                                    milliseconds: (i * 35).clamp(0, 175),
                                  ),
                                  child: Dismissible(
                                    key: ValueKey(
                                      'activity-dismiss-${activities[i].id}',
                                    ),
                                    direction: DismissDirection.endToStart,
                                    background: Container(
                                      alignment: Alignment.centerRight,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 20,
                                      ),
                                      color: palette.danger.withValues(
                                        alpha: 0.12,
                                      ),
                                      child: Icon(
                                        Icons.delete_outline_rounded,
                                        color: palette.danger,
                                      ),
                                    ),
                                    confirmDismiss: (_) async {
                                      await _swipeDeleteActivity(
                                        context,
                                        ref,
                                        activities[i],
                                      );
                                      return false;
                                    },
                                    child: _ActivityRow(
                                      activity: activities[i],
                                      onDelete: () => unawaited(
                                        _deleteActivity(
                                          context,
                                          ref,
                                          activities[i],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Kalori keluar adalah perkiraan dari TDEE profil dan '
                        'aktivitas yang kamu catat. Target kalori harian tidak '
                        'berubah otomatis.',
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActivitySummaryCard extends StatelessWidget {
  const _ActivitySummaryCard({required this.summary});

  final CaloriesOutSummary summary;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final totalOut = summary.totalOutKcal;
    final String valueText;
    if (totalOut != null) {
      valueText = formatKcal(totalOut);
    } else if (summary.activityKcal > 0) {
      valueText = formatKcal(summary.activityKcal);
    } else {
      valueText = '—';
    }

    final String breakdown;
    if (totalOut != null) {
      breakdown =
          'TDEE ${formatKcal(summary.tdee!)} + aktivitas '
          '${formatKcal(summary.activityKcal)}';
    } else if (summary.activityKcal > 0) {
      breakdown =
          'Aktivitas ${formatKcal(summary.activityKcal)} · TDEE belum '
          'tersedia (catat berat badan untuk menghitungnya)';
    } else {
      breakdown =
          'TDEE belum tersedia — catat berat badan agar kalori keluar '
          'dihitung lengkap.';
    }

    return Container(
      key: const Key('activity-summary'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'PERKIRAAN KALORI KELUAR HARI INI',
            style: AppTypography.sectionLabelStyle(palette.textSecondary),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            valueText,
            key: const Key('activity-summary-total'),
            style: TextStyle(
              fontFamily: AppTypography.displayFontFamily,
              fontSize: 34,
              height: 38 / 34,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.8,
              color: palette.textPrimary,
              fontFeatures: AppTypography.tabularFigures,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            breakdown,
            key: const Key('activity-summary-breakdown'),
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
    );
  }
}

class _ActivityEmpty extends StatelessWidget {
  const _ActivityEmpty();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      key: const Key('activity-empty-state'),
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.outline),
      ),
      child: Column(
        children: [
          Icon(
            Icons.directions_run_rounded,
            size: 28,
            color: palette.textSecondary,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Belum ada aktivitas hari ini',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTypography.displayFontFamily,
              fontSize: 17,
              height: 22 / 17,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Catat olahraga atau aktivitas fisik untuk melihat tambahan '
            'kalori keluar.',
            textAlign: TextAlign.center,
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
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.activity, required this.onDelete});

  final Activity activity;
  final VoidCallback onDelete;

  IconData _icon() {
    if (activity.met < 3) return Icons.self_improvement_rounded;
    if (activity.met < 4.5) return Icons.directions_walk_rounded;
    if (activity.met < 7) return Icons.directions_bike_rounded;
    if (activity.met <= 8.5) return Icons.directions_run_rounded;
    return Icons.fitness_center_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      key: Key('activity-item-${activity.id}'),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: palette.primary.withValues(alpha: 0.22),
            ),
            child: Icon(_icon(), size: 20, color: palette.textPrimary),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  activity.activityName,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 15,
                    height: 20 / 15,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${activity.durationMin} menit · '
                  '${formatQuantity(activity.weightKg)} kg · '
                  '${formatQuantity(activity.met)} MET',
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
          const SizedBox(width: AppSpacing.xs),
          Text(
            '${formatKcalNumber(activity.kcalBurned)} kkal',
            key: Key('activity-kcal-${activity.id}'),
            style: TextStyle(
              fontFamily: AppTypography.displayFontFamily,
              fontSize: 15,
              height: 20 / 15,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
              fontFeatures: AppTypography.tabularFigures,
            ),
          ),
          IconButton(
            key: Key('activity-delete-${activity.id}'),
            tooltip: 'Hapus aktivitas',
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline_rounded, size: 20),
            color: palette.textSecondary,
          ),
        ],
      ),
    );
  }
}

class _ActivitySkeleton extends StatelessWidget {
  const _ActivitySkeleton();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      key: const Key('activity-skeleton'),
      height: 88,
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.outline),
      ),
    );
  }
}
