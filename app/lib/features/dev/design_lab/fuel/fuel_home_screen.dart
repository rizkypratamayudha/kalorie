import 'package:material_ui/material_ui.dart';

import 'fuel_sample_data.dart';
import 'fuel_tokens.dart';
import 'fuel_widgets.dart';

/// Lab screen 1 — "Hari Ini" in the Fuel direction.
///
/// Editorial layout: no cards around meal rows, only the four bento stat tiles
/// sit on the single surface layer. All data is static sample data.
class FuelHomeScreen extends StatelessWidget {
  const FuelHomeScreen({super.key, required this.onOpenSearch});

  /// The lab shell routes the add affordances to the Search prototype.
  final VoidCallback onOpenSearch;

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const Key('fuel-home-scroll'),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
      children: [
        const _TopRow(),
        const SizedBox(height: 22),
        const _Hero(),
        const SizedBox(height: 22),
        FuelGauge(
          key: const Key('fuel-gauge'),
          fraction: FuelSampleData.targetFraction,
          leftCaption:
              '${(FuelSampleData.targetFraction * 100).round()}% dari target',
          rightCaption: 'Target ${fuelKcal(FuelSampleData.targetKcal)} kkal',
        ),
        const SizedBox(height: 28),
        const FuelSectionLabel('MAKRO'),
        const SizedBox(height: 12),
        const _MacroBento(),
        const SizedBox(height: 32),
        for (var i = 0; i < FuelSampleData.meals.length; i++) ...[
          if (i > 0) const SizedBox(height: 28),
          _MealSection(meal: FuelSampleData.meals[i], onAdd: onOpenSearch),
        ],
      ],
    );
  }
}

class _TopRow extends StatelessWidget {
  const _TopRow();

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    return Row(
      children: [
        Expanded(
          child: Text(
            FuelSampleData.dateLabel,
            style: TextStyle(
              fontFamily: FuelType.body,
              fontSize: 14,
              height: 20 / 14,
              fontWeight: FontWeight.w600,
              color: p.muted,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Semantics(
          container: true,
          label: 'Rangkaian ${FuelSampleData.streakLabel} mencatat',
          child: Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: p.line),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: p.orange,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  FuelSampleData.streakLabel,
                  style: TextStyle(
                    fontFamily: FuelType.body,
                    fontSize: 13,
                    height: 18 / 13,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                    fontFeatures: FuelType.tabular,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    final subline =
        '${fuelKcal(FuelSampleData.consumedKcal)} dari '
        '${fuelKcal(FuelSampleData.targetKcal)} kkal';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const FuelSectionLabel('SISA HARI INI'),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              '${FuelSampleData.remainingKcal}',
              key: const Key('fuel-hero-remaining'),
              style: FuelType.hero(p.ink),
            ),
            const SizedBox(width: 8),
            Text(
              'kkal',
              style: TextStyle(
                fontFamily: FuelType.body,
                fontSize: 16,
                height: 20 / 16,
                fontWeight: FontWeight.w600,
                color: p.muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          subline,
          style: TextStyle(
            fontFamily: FuelType.body,
            fontSize: 14,
            height: 20 / 14,
            fontWeight: FontWeight.w600,
            color: p.muted,
            fontFeatures: FuelType.tabular,
          ),
        ),
      ],
    );
  }
}

class _MacroBento extends StatelessWidget {
  const _MacroBento();

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    final waterFilled =
        (FuelSampleData.waterL /
                FuelSampleData.waterTargetL *
                FuelSampleData.waterDotCount)
            .round();
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _StatTile(
                label: 'PROTEIN',
                value: '${FuelSampleData.proteinG}',
                target: '/ ${FuelSampleData.proteinTargetG} g',
                accent: p.protein,
                fraction:
                    FuelSampleData.proteinG / FuelSampleData.proteinTargetG,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _StatTile(
                label: 'KARBO',
                value: '${FuelSampleData.carbG}',
                target: '/ ${FuelSampleData.carbTargetG} g',
                accent: p.carb,
                fraction: FuelSampleData.carbG / FuelSampleData.carbTargetG,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _StatTile(
                label: 'LEMAK',
                value: '${FuelSampleData.fatG}',
                target: '/ ${FuelSampleData.fatTargetG} g',
                accent: p.fat,
                fraction: FuelSampleData.fatG / FuelSampleData.fatTargetG,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _StatTile(
                label: 'AIR',
                value: fuelQty(FuelSampleData.waterL),
                target: '/ ${fuelQty(FuelSampleData.waterTargetL)} L',
                accent: p.ink,
                fraction: FuelSampleData.waterL / FuelSampleData.waterTargetL,
                dots: _WaterDots(
                  count: FuelSampleData.waterDotCount,
                  filled: waterFilled,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Bento stat tile: the only surface layer in the lab. 1px line, radius 16,
/// no shadow. Macro color appears as a small top bar and progress fill.
class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.target,
    required this.accent,
    required this.fraction,
    this.dots,
  });

  final String label;
  final String value;
  final String target;
  final Color accent;
  final double fraction;
  final Widget? dots;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    final spokenTarget = target.startsWith('/ ')
        ? 'dari ${target.substring(2)}'
        : target;
    return Semantics(
      container: true,
      label: '$label $value $spokenTarget',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 24,
                height: 4,
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: FuelType.body,
                  fontSize: 12,
                  height: 16 / 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: p.muted,
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(value, style: FuelType.statValue(p.ink)),
                    const SizedBox(width: 5),
                    Text(
                      target,
                      style: TextStyle(
                        fontFamily: FuelType.body,
                        fontSize: 12,
                        height: 16 / 12,
                        fontWeight: FontWeight.w600,
                        color: p.muted,
                        fontFeatures: FuelType.tabular,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 8,
                child:
                    dots ??
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        height: 4,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: p.line,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: fraction.clamp(0.0, 1.0),
                            heightFactor: 1,
                            child: DecoratedBox(
                              decoration: BoxDecoration(color: accent),
                            ),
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

class _WaterDots extends StatelessWidget {
  const _WaterDots({required this.count, required this.filled});

  final int count;
  final int filled;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    return Align(
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < count; i++)
            Container(
              width: 6,
              height: 6,
              margin: EdgeInsets.only(right: i == count - 1 ? 0 : 5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < filled ? p.ink : p.line,
              ),
            ),
        ],
      ),
    );
  }
}

class _MealSection extends StatelessWidget {
  const _MealSection({required this.meal, required this.onAdd});

  final FuelMealLog meal;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    final isEmpty = meal.items.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: FuelSectionLabel(meal.label.toUpperCase())),
            const SizedBox(width: 12),
            Text(
              '${fuelKcal(meal.subtotalKcal)} kkal',
              key: Key('fuel-subtotal-${meal.label}'),
              style: TextStyle(
                fontFamily: FuelType.body,
                fontSize: 12,
                height: 16 / 12,
                fontWeight: FontWeight.w700,
                color: isEmpty ? p.muted : p.ink,
                fontFeatures: FuelType.tabular,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: p.line),
              bottom: BorderSide(color: p.line),
            ),
          ),
          child: isEmpty
              ? _AddRow(mealLabel: meal.label, onTap: onAdd)
              : Column(
                  children: [
                    for (var i = 0; i < meal.items.length; i++) ...[
                      if (i > 0) const FuelHairline(),
                      _FoodRow(item: meal.items[i]),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _FoodRow extends StatelessWidget {
  const _FoodRow({required this.item});

  final FuelMealItem item;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    return InkWell(
      onTap: () => showFuelPrototypeSnack(context),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: FuelType.title(p.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.portion,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: FuelType.caption(p.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text('${item.kcal}', style: FuelType.number(p.ink)),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddRow extends StatelessWidget {
  const _AddRow({required this.mealLabel, required this.onTap});

  final String mealLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    return Semantics(
      button: true,
      label: 'Tambah $mealLabel',
      child: InkWell(
        key: Key('fuel-add-$mealLabel'),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: p.ink, width: 1.5),
                  ),
                  child: Icon(Icons.add_rounded, size: 16, color: p.ink),
                ),
                const SizedBox(width: 12),
                Text(
                  'Tambah',
                  style: TextStyle(
                    fontFamily: FuelType.body,
                    fontSize: 15,
                    height: 20 / 15,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                    letterSpacing: -0.1,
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
