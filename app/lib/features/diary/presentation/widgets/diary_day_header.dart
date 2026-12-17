import 'package:material_ui/material_ui.dart';

import '../../../../core/db/db_dates.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/ui/neo_widgets.dart';

class DiaryDayNavigation extends StatelessWidget {
  const DiaryDayNavigation({
    super.key,
    required this.label,
    required this.contextLabel,
    required this.onPrevious,
    required this.onNext,
    this.isToday = true,
    this.onJumpToday,
    this.streak = 0,
  });

  final String label;
  final String contextLabel;
  final VoidCallback onPrevious;
  final VoidCallback? onNext;
  final bool isToday;
  final VoidCallback? onJumpToday;
  final int streak;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      children: [
        _DayArrowButton(
          buttonKey: const Key('diary-prev-day'),
          tooltip: 'Hari sebelumnya',
          icon: Icons.chevron_left_rounded,
          onPressed: onPrevious,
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
                  fontSize: 18,
                  height: 22 / 18,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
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
                  fontWeight: FontWeight.w600,
                  color: palette.textSecondary,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (streak >= 1 || (!isToday && onJumpToday != null)) ...[
                const SizedBox(height: 6),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (streak >= 1) DiaryStreakChip(streak: streak),
                    if (!isToday && onJumpToday != null)
                      DiaryJumpTodayPill(onTap: onJumpToday!),
                  ],
                ),
              ],
            ],
          ),
        ),
        _DayArrowButton(
          buttonKey: const Key('diary-next-day'),
          tooltip: 'Hari berikutnya',
          icon: Icons.chevron_right_rounded,
          onPressed: onNext,
        ),
      ],
    );
  }
}

class _DayArrowButton extends StatelessWidget {
  const _DayArrowButton({
    required this.buttonKey,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final Key buttonKey;
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final enabled = onPressed != null;
    return NeoPressable(
      enabled: enabled,
      pressDepth: 1.5,
      child: Container(
        decoration: BoxDecoration(
          color: enabled ? palette.surface : palette.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: enabled ? palette.border : palette.outline,
            width: AppBorderWidth.thin,
          ),
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: palette.shadow,
                    offset: const Offset(2, 2),
                    blurRadius: 0,
                  ),
                ]
              : null,
        ),
        child: IconButton(
          key: buttonKey,
          tooltip: tooltip,
          onPressed: onPressed,
          iconSize: 20,
          padding: const EdgeInsets.all(6),
          constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
          visualDensity: VisualDensity.compact,
          style: IconButton.styleFrom(
            foregroundColor: palette.textPrimary,
            disabledForegroundColor: palette.textSecondary.withValues(
              alpha: 0.35,
            ),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: Icon(icon),
        ),
      ),
    );
  }
}

class DiaryJumpTodayPill extends StatelessWidget {
  const DiaryJumpTodayPill({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return NeoPressable(
      pressDepth: 1.5,
      child: Container(
        decoration: BoxDecoration(
          color: palette.primary,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(
            color: palette.borderStrong,
            width: AppBorderWidth.thin,
          ),
          boxShadow: [
            BoxShadow(
              color: palette.shadow,
              offset: const Offset(2, 2),
              blurRadius: 0,
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: const Key('diary-jump-today'),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.undo_rounded,
                    size: 12,
                    color: palette.onPrimary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Hari ini',
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 11,
                      height: 14 / 11,
                      fontWeight: FontWeight.w700,
                      color: palette.onPrimary,
                    ),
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

/// Interactive 7-day calendar strip ending on [today] (or ending on [selectedDay]
/// if the user navigated more than 6 days back). Shows a subtle logged dot on
/// days that already have entries.
class DiaryWeekStrip extends StatelessWidget {
  const DiaryWeekStrip({
    super.key,
    required this.selectedDay,
    required this.today,
    required this.loggedDays,
    required this.onSelectDay,
  });

  final DateTime selectedDay;
  final DateTime today;
  final Set<String> loggedDays;
  final ValueChanged<DateTime> onSelectDay;

  static const List<String> _shortWeekdays = <String>[
    'Sen',
    'Sel',
    'Rab',
    'Kam',
    'Jum',
    'Sab',
    'Min',
  ];

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final todayUtc = DateTime.utc(today.year, today.month, today.day);
    final selectedUtc = DateTime.utc(
      selectedDay.year,
      selectedDay.month,
      selectedDay.day,
    );
    final diffFromToday = todayUtc.difference(selectedUtc).inDays;
    final windowEnd = diffFromToday >= 7 ? selectedDay : today;
    final days = [
      for (var i = 6; i >= 0; i--)
        DateTime(windowEnd.year, windowEnd.month, windowEnd.day - i),
    ];

    return Row(
      key: const Key('diary-week-strip'),
      children: [
        for (var i = 0; i < days.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: _WeekDayCell(
              day: days[i],
              weekdayLabel: _shortWeekdays[days[i].weekday - 1],
              selected: days[i] == selectedDay,
              isToday: days[i] == today,
              hasEntries: loggedDays.contains(dayKey(days[i])),
              palette: palette,
              onTap: () => onSelectDay(days[i]),
            ),
          ),
        ],
      ],
    );
  }
}

class _WeekDayCell extends StatelessWidget {
  const _WeekDayCell({
    required this.day,
    required this.weekdayLabel,
    required this.selected,
    required this.isToday,
    required this.hasEntries,
    required this.palette,
    required this.onTap,
  });

  final DateTime day;
  final String weekdayLabel;
  final bool selected;
  final bool isToday;
  final bool hasEntries;
  final AppPalette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = selected ? palette.primary : palette.surface;
    final fgPrimary = selected ? palette.onPrimary : palette.textPrimary;
    final fgSecondary = selected
        ? palette.onPrimary.withValues(alpha: 0.78)
        : palette.textSecondary;
    final borderColor = (selected || isToday)
        ? palette.borderStrong
        : palette.border;
    final dotColor = hasEntries
        ? (selected ? palette.onPrimary : palette.accent)
        : Colors.transparent;

    return Semantics(
      button: true,
      selected: selected,
      label: '$weekdayLabel ${day.day}',
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: borderColor,
            width: (selected || isToday)
                ? AppBorderWidth.regular
                : AppBorderWidth.thin,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: palette.shadow,
                    offset: const Offset(2, 2),
                    blurRadius: 0,
                  ),
                ]
              : null,
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: Key('diary-week-day-${dayKey(day)}'),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    weekdayLabel,
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: AppTypography.fontFamily,
                      fontSize: 10,
                      height: 13 / 10,
                      fontWeight: FontWeight.w700,
                      color: fgSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${day.day}',
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: AppTypography.displayFontFamily,
                      fontSize: 14,
                      height: 18 / 14,
                      fontWeight: FontWeight.w700,
                      color: fgPrimary,
                      fontFeatures: AppTypography.tabularFigures,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: dotColor,
                    ),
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

/// Directional fade+slide transition when switching diary days.
class DiaryDayContentSwitcher extends StatelessWidget {
  const DiaryDayContentSwitcher({
    super.key,
    required this.dayKeyValue,
    required this.direction,
    required this.child,
  });

  final String dayKeyValue;
  final int direction;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context) || direction == 0) {
      return child;
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) {
        return Stack(
          alignment: Alignment.topCenter,
          children: [
            ...previousChildren,
            ?currentChild,
          ],
        );
      },
      transitionBuilder: (widget, animation) {
        final isIncoming = widget.key == ValueKey<String>(dayKeyValue);
        final dx = isIncoming ? direction * 0.05 : -direction * 0.05;
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: Offset(dx, 0),
              end: Offset.zero,
            ).animate(animation),
            child: widget,
          ),
        );
      },
      child: child,
    );
  }
}

/// Small streak pill shown next to the day label: orange dot + "N hari beruntun".
class DiaryStreakChip extends StatelessWidget {
  const DiaryStreakChip({super.key, required this.streak});

  final int streak;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      container: true,
      label: 'Rangkaian $streak hari mencatat',
      child: Container(
        key: const Key('diary-streak'),
        child: NeoBadge(
          label: '$streak hari beruntun',
          uppercase: false,
          backgroundColor: palette.surface,
          foregroundColor: palette.textPrimary,
          borderColor: palette.border,
          dotColor: palette.accent,
        ),
      ),
    );
  }
}
