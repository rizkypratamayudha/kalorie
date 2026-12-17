import 'package:material_ui/material_ui.dart';

import '../../../../core/db/app_database.dart';
import '../../../../core/db/enums.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/ui/food_thumbnail.dart';
import '../../../../core/ui/neo_widgets.dart';
import '../../../../core/ui/primary_button.dart';
import '../../../foods/food_format.dart';

class DiaryEmptyDayCard extends StatelessWidget {
  const DiaryEmptyDayCard({super.key, required this.onLogBreakfast});

  final VoidCallback onLogBreakfast;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return NeoSurface(
      key: const Key('diary-empty-state'),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
      borderColor: palette.borderStrong,
      borderWidth: AppBorderWidth.regular,
      shadowOffset: AppElevation.md,
      radius: AppRadius.lg,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          NeoSurface(
            backgroundColor: palette.primary,
            borderColor: palette.borderStrong,
            shadowOffset: 3,
            radius: AppRadius.md,
            padding: const EdgeInsets.all(11),
            child: Icon(
              Icons.restaurant_outlined,
              size: 22,
              color: palette.onPrimary,
            ),
          ),
          const SizedBox(height: 14),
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
          const SizedBox(height: 16),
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
class DiaryYesterdayCopyList extends StatelessWidget {
  const DiaryYesterdayCopyList({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return NeoSurface(
      borderWidth: AppBorderWidth.regular,
      shadowOffset: 3,
      radius: AppRadius.lg,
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
class DiaryCopyYesterdayRow extends StatelessWidget {
  const DiaryCopyYesterdayRow({
    super.key,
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
        NeoSectionHeader(
          title: mealLabel(meal).toUpperCase(),
          markerSize: 8,
          textColor: palette.textSecondary,
        ),
        const SizedBox(height: 2),
        row,
        const SizedBox(height: 4),
      ],
    );
  }
}

class DiaryMealSection extends StatelessWidget {
  const DiaryMealSection({
    super.key,
    required this.meal,
    required this.entries,
    required this.subtotalKcal,
    required this.onAdd,
    required this.onTapEntry,
    required this.onDeleteEntry,
    this.yesterdayCount = 0,
    this.onCopyYesterday,
    this.onSavePreset,
  });

  final Meal meal;
  final List<Entry> entries;
  final double subtotalKcal;
  final VoidCallback onAdd;
  final ValueChanged<Entry> onTapEntry;
  final Future<void> Function(Entry entry) onDeleteEntry;
  final int yesterdayCount;
  final VoidCallback? onCopyYesterday;
  final VoidCallback? onSavePreset;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isEmpty = entries.isEmpty;

    return NeoSurface(
      borderWidth: AppBorderWidth.regular,
      shadowOffset: 3,
      radius: AppRadius.lg,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: BoxDecoration(
              color: palette.background,
              border: Border(
                bottom: BorderSide(
                  color: palette.border,
                  width: AppBorderWidth.thin,
                ),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: NeoSectionHeader(
                    title: mealLabel(meal).toUpperCase(),
                    markerColor: isEmpty ? palette.surface : palette.primary,
                    markerSize: 8,
                    textColor: palette.textPrimary,
                  ),
                ),
                if (!isEmpty && onSavePreset != null) ...[
                  IconButton(
                    key: Key('diary-save-meal-${meal.name}'),
                    tooltip: 'Simpan sebagai paket makan',
                    onPressed: onSavePreset,
                    iconSize: 18,
                    padding: const EdgeInsets.all(4),
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    visualDensity: VisualDensity.compact,
                    style: IconButton.styleFrom(
                      foregroundColor: palette.textPrimary,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.bookmark_add_outlined),
                  ),
                  const SizedBox(width: 4),
                ],
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: isEmpty ? palette.surface : palette.primary,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(
                      color: palette.border,
                      width: 1,
                    ),
                  ),
                  child: Text(
                    formatKcal(subtotalKcal),
                    key: Key('diary-subtotal-${meal.name}'),
                    style: TextStyle(
                      fontFamily: AppTypography.displayFontFamily,
                      fontSize: 12,
                      height: 16 / 12,
                      fontWeight: FontWeight.w700,
                      color: isEmpty
                          ? palette.textSecondary
                          : palette.onPrimary,
                      fontFeatures: AppTypography.tabularFigures,
                    ),
                  ),
                ),
              ],
            ),
          ),
          isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (yesterdayCount > 0 && onCopyYesterday != null) ...[
                        DiaryCopyYesterdayRow(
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
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < entries.length; i++) ...[
                      if (i > 0)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Container(height: 1, color: palette.outline),
                        ),
                      Dismissible(
                        key: ValueKey('diary-dismiss-${entries[i].id}'),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          color: palette.danger.withValues(alpha: 0.14),
                          child: Icon(
                            Icons.delete_outline_rounded,
                            color: palette.danger,
                          ),
                        ),
                        confirmDismiss: (_) async {
                          await onDeleteEntry(entries[i]);
                          return false;
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: DiaryFoodRow(
                            entry: entries[i],
                            onTap: () => onTapEntry(entries[i]),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
          DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: palette.outline)),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                key: Key('diary-add-${meal.name}'),
                onTap: onAdd,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.add_rounded,
                        size: 16,
                        color: palette.textPrimary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '+ Tambah',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: 13,
                          height: 18 / 13,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class DiaryFoodRow extends StatelessWidget {
  const DiaryFoodRow({super.key, required this.entry, required this.onTap});

  final Entry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return NeoPressable(
      pressDepth: 1,
      child: InkWell(
        key: Key('diary-entry-${entry.id}'),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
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
