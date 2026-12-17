import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/ui/neo_widgets.dart';
import '../../foods/food_format.dart';
import '../../onboarding/onboarding_providers.dart';
import '../water_providers.dart';

final NumberFormat _mlFormat = NumberFormat.decimalPattern('id_ID');

String formatWaterMl(int ml) => '${_mlFormat.format(ml)} ml';

/// Neo-Brutalist Fuel card on the daily dashboard for logging water intake.
class WaterTrackerCard extends ConsumerWidget {
  const WaterTrackerCard({super.key, required this.day});

  /// Calendar day key (`yyyy-MM-dd`).
  final String day;

  Future<void> _adjust(WidgetRef ref, String userId, int deltaMl) async {
    unawaited(HapticFeedback.lightImpact());
    await ref
        .read(waterRepositoryProvider)
        .adjustIntake(userId: userId, day: day, deltaMl: deltaMl);
  }

  Future<void> _tapGlass(
    WidgetRef ref,
    String userId,
    WaterDayState state,
    int glassIndex,
  ) async {
    unawaited(HapticFeedback.lightImpact());
    final targetMl = glassIndex * waterGlassMl;
    // Tapping the exact top-most filled glass toggles it down by one glass.
    final nextMl = state.intakeMl == targetMl
        ? (glassIndex - 1) * waterGlassMl
        : targetMl;
    await ref
        .read(waterRepositoryProvider)
        .setIntakeMl(userId: userId, day: day, intakeMl: nextMl);
  }

  Future<void> _editTarget(
    BuildContext context,
    WidgetRef ref,
    String userId,
    int currentTarget,
  ) async {
    final updated = await showDialog<int>(
      context: context,
      builder: (_) => _WaterTargetDialog(initialMl: currentTarget),
    );
    if (updated == null) return;
    await ref
        .read(waterRepositoryProvider)
        .setTargetMl(userId: userId, targetMl: updated);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) return const SizedBox.shrink();

    final waterAsync = ref.watch(waterDayProvider(day));
    final state = waterAsync.value ?? WaterDayState.empty;
    final palette = context.palette;
    final accentColor = state.isGoalMet ? palette.success : palette.protein;

    return NeoSurface(
      key: const Key('diary-water-card'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      borderWidth: AppBorderWidth.regular,
      shadowOffset: AppElevation.md,
      radius: AppRadius.lg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.water_drop_rounded, size: 16, color: accentColor),
              const SizedBox(width: 6),
              Expanded(
                child: NeoSectionHeader(
                  title: 'AIR MINUM',
                  markerColor: accentColor,
                  textColor: palette.textSecondary,
                  markerSize: 8,
                ),
              ),
              TextButton(
                key: const Key('water-target-edit'),
                onPressed: () => unawaited(
                  _editTarget(context, ref, userId, state.targetMl),
                ),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  foregroundColor: palette.textPrimary,
                  textStyle: const TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text('Target ${formatWaterMl(state.targetMl)}'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                formatWaterMl(state.intakeMl),
                key: const Key('water-intake-value'),
                style: TextStyle(
                  fontFamily: AppTypography.displayFontFamily,
                  fontSize: 24,
                  height: 28 / 24,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                  color: palette.textPrimary,
                  fontFeatures: AppTypography.tabularFigures,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${formatQuantity(state.glasses)} / '
                  '${formatQuantity(state.targetGlasses)} gelas',
                  key: const Key('water-glasses-label'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 12,
                    height: 16 / 12,
                    fontWeight: FontWeight.w600,
                    color: palette.textSecondary,
                    fontFeatures: AppTypography.tabularFigures,
                  ),
                ),
              ),
              if (state.isGoalMet)
                NeoBadge(
                  key: const Key('water-goal-met'),
                  label: 'Tercapai',
                  uppercase: false,
                  backgroundColor: palette.success.withValues(alpha: 0.16),
                  foregroundColor: palette.success,
                  borderColor: palette.success,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            height: 8,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: palette.background,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: palette.border,
                width: AppBorderWidth.thin,
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final fillWidth = constraints.maxWidth * state.fraction;
                return Align(
                  alignment: Alignment.centerLeft,
                  child: AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : AppDuration.normal,
                    curve: Curves.easeOutCubic,
                    height: 8,
                    width: fillWidth,
                    color: accentColor,
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          _WaterGlassesRow(
            glassCount: math.max(1, math.min(state.targetGlasses.ceil(), 10)),
            intakeMl: state.intakeMl,
            accentColor: accentColor,
            onTapGlass: (glass) =>
                unawaited(_tapGlass(ref, userId, state, glass)),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _WaterActionButton(
                buttonKey: const Key('water-minus-250'),
                label: '-250',
                onTap: state.intakeMl > 0
                    ? () => unawaited(_adjust(ref, userId, -waterGlassMl))
                    : null,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _WaterActionButton(
                  buttonKey: const Key('water-add-250'),
                  label: '+1 gelas (250 ml)',
                  primary: true,
                  onTap: () => unawaited(_adjust(ref, userId, waterGlassMl)),
                ),
              ),
              const SizedBox(width: 8),
              _WaterActionButton(
                buttonKey: const Key('water-add-500'),
                label: '+500 ml',
                onTap: () => unawaited(_adjust(ref, userId, 500)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WaterActionButton extends StatelessWidget {
  const _WaterActionButton({
    required this.buttonKey,
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  final Key buttonKey;
  final String label;
  final VoidCallback? onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final disabled = onTap == null;
    final bg = primary ? palette.primary : palette.background;
    final fg = primary
        ? palette.onPrimary
        : (disabled
              ? palette.textSecondary.withValues(alpha: 0.4)
              : palette.textPrimary);
    final borderColor = primary
        ? palette.borderStrong
        : (disabled ? palette.outline : palette.border);

    return NeoPressable(
      enabled: !disabled,
      pressDepth: 1.5,
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(
            color: borderColor,
            width: primary ? AppBorderWidth.regular : AppBorderWidth.thin,
          ),
          boxShadow: primary && !disabled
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
            key: buttonKey,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Center(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 12,
                    height: 16 / 12,
                    fontWeight: FontWeight.w700,
                    color: fg,
                    fontFeatures: AppTypography.tabularFigures,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WaterTargetDialog extends StatefulWidget {
  const _WaterTargetDialog({required this.initialMl});

  final int initialMl;

  @override
  State<_WaterTargetDialog> createState() => _WaterTargetDialogState();
}

class _WaterTargetDialogState extends State<_WaterTargetDialog> {
  static const List<int> _presets = <int>[1500, 2000, 2500, 3000];

  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '${widget.initialMl}');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed == null ||
        parsed < minWaterTargetMl ||
        parsed > maxWaterTargetMl) {
      setState(() {
        _error = 'Masukkan target antara 500 sampai 6.000 ml.';
      });
      return;
    }
    Navigator.of(context).pop(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AlertDialog(
      title: const Text('Target air minum harian'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in _presets)
                ChoiceChip(
                  key: Key('water-target-preset-$preset'),
                  label: Text(formatWaterMl(preset)),
                  selected: _controller.text.trim() == '$preset',
                  onSelected: (_) => setState(() {
                    _controller.text = '$preset';
                    _error = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            key: const Key('water-target-input'),
            controller: _controller,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'Target harian (ml)',
              suffixText: 'ml',
              errorText: _error,
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 6),
          Text(
            '1 gelas standar = 250 ml.',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 12,
              color: palette.textSecondary,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('water-target-save'),
          onPressed: _submit,
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

/// Interactive row of water glasses: tap glass N to fill up to N glasses (or
/// tap the current top glass again to decrement by 1).
class _WaterGlassesRow extends StatelessWidget {
  const _WaterGlassesRow({
    required this.glassCount,
    required this.intakeMl,
    required this.accentColor,
    required this.onTapGlass,
  });

  final int glassCount;
  final int intakeMl;
  final Color accentColor;
  final ValueChanged<int> onTapGlass;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    return Row(
      key: const Key('water-glasses-row'),
      children: [
        for (var i = 1; i <= glassCount; i++) ...[
          if (i > 1) const SizedBox(width: 5),
          Expanded(
            child: Builder(
              builder: (context) {
                final glassStart = (i - 1) * waterGlassMl;
                final fill = ((intakeMl - glassStart) / waterGlassMl)
                    .clamp(0.0, 1.0)
                    .toDouble();
                final isFilled = fill >= 1.0;
                return Semantics(
                  button: true,
                  label: '$i gelas air (${i * waterGlassMl} ml)',
                  child: Container(
                    height: 32,
                    decoration: BoxDecoration(
                      color: palette.background,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isFilled ? palette.borderStrong : palette.border,
                        width: isFilled ? AppBorderWidth.thin : 1.0,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        key: Key('water-glass-$i'),
                        onTap: () => onTapGlass(i),
                        child: Stack(
                          alignment: Alignment.bottomCenter,
                          children: [
                            AnimatedFractionallySizedBox(
                              duration: disableAnim
                                  ? Duration.zero
                                  : AppDuration.fast,
                              curve: Curves.easeOutCubic,
                              widthFactor: 1,
                              heightFactor: fill,
                              child: ColoredBox(
                                color: accentColor.withValues(
                                  alpha: isFilled ? 0.9 : 0.45,
                                ),
                              ),
                            ),
                            Center(
                              child: Icon(
                                Icons.water_drop_rounded,
                                size: 13,
                                color: isFilled
                                    ? Colors.white
                                    : palette.textSecondary.withValues(
                                        alpha: 0.65,
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}
