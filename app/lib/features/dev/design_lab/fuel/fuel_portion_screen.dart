import 'package:material_ui/material_ui.dart';

import 'fuel_sample_data.dart';
import 'fuel_tokens.dart';
import 'fuel_widgets.dart';

/// Units offered by the portion prototype. Only the three units from the
/// brief are shown; gram is selected by default at 300 g.
enum _PortionUnit {
  gram('gram', 'g', 1, 10, 10, '1 centong = 100 g'),
  centong('centong', 'centong', 100, 0.5, 0.5, '1 centong = 100 g'),
  porsi('porsi', 'porsi', 200, 0.5, 0.5, '1 porsi = 200 g');

  const _PortionUnit(
    this.label,
    this.suffix,
    this.gramsPerUnit,
    this.step,
    this.minQty,
    this.hint,
  );

  final String label;
  final String suffix;
  final double gramsPerUnit;
  final double step;
  final double minQty;
  final String hint;
}

const List<String> _mealKeys = [
  'sarapan',
  'makan-siang',
  'makan-malam',
  'camilan',
];

/// Lab screen 3 — portion sheet for "Nasi goreng" in the Fuel direction.
///
/// Styled as a bottom sheet resting on the app background: 24px top radius,
/// drag handle, single surface layer, no shadow. The stepper, unit pills and
/// meal chips update the preview live; the final CTA and delete action are
/// prototype-only.
class FuelPortionScreen extends StatefulWidget {
  const FuelPortionScreen({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  State<FuelPortionScreen> createState() => _FuelPortionScreenState();
}

class _FuelPortionScreenState extends State<FuelPortionScreen> {
  _PortionUnit _unit = _PortionUnit.gram;
  double _quantity = FuelSampleData.portionInitialGrams;
  int _mealIndex = 1; // "Makan siang" is preselected.

  double get _grams => _quantity * _unit.gramsPerUnit;

  int get _kcal => (FuelSampleData.portionKcalPer100g * _grams / 100).round();

  double get _protein => FuelSampleData.portionProteinPer100g * _grams / 100;

  double get _carb => FuelSampleData.portionCarbPer100g * _grams / 100;

  double get _fat => FuelSampleData.portionFatPer100g * _grams / 100;

  bool get _canDecrement => _quantity > _unit.minQty;

  void _changeQuantity(int direction) {
    var next = _quantity + direction * _unit.step;
    if (next < _unit.minQty) next = _unit.minQty;
    next = (next * 100).round() / 100;
    if (next == _quantity) return;
    setState(() => _quantity = next);
  }

  void _selectUnit(_PortionUnit unit) {
    if (unit == _unit) return;
    final grams = _grams;
    var next = (grams / unit.gramsPerUnit / unit.step).round() * unit.step;
    if (next < unit.minQty) next = unit.minQty;
    setState(() {
      _unit = unit;
      _quantity = (next * 100).round() / 100;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final mealLabel = FuelSampleData.portionMeals[_mealIndex];
    final ctaLabel = 'Tambah ke $mealLabel · ${fuelKcal(_kcal)} kkal';

    return Column(
      children: [
        // A sliver of app background keeps the bottom-sheet metaphor readable.
        const SizedBox(height: 24),
        Expanded(
          child: Container(
            key: const Key('fuel-portion-sheet'),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
              border: Border.all(color: p.line),
            ),
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    key: const Key('fuel-portion-scroll'),
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: p.muted.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    FuelSampleData.portionFoodName,
                                    style: FuelType.h1(p.ink),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${FuelSampleData.portionKcalPer100g} kkal / 100 g',
                                    style: FuelType.caption(p.muted).copyWith(
                                      fontWeight: FontWeight.w600,
                                      fontFeatures: FuelType.tabular,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            FuelIconButton(
                              key: const Key('fuel-portion-close'),
                              icon: Icons.close_rounded,
                              semanticLabel: 'Tutup',
                              onTap: widget.onClose,
                              color: p.muted,
                              iconSize: 22,
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        const FuelSectionLabel('TOTAL PORSI'),
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              fuelKcal(_kcal),
                              key: const Key('fuel-portion-kcal'),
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
                        const SizedBox(height: 10),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            _MacroInline(
                              color: p.protein,
                              text: 'P ${fuelQty(_protein)} g',
                            ),
                            Text(
                              '·',
                              style: FuelType.pill(p.muted)
                                  .copyWith(fontWeight: FontWeight.w700),
                            ),
                            _MacroInline(
                              color: p.carb,
                              text: 'K ${fuelQty(_carb)} g',
                            ),
                            Text(
                              '·',
                              style: FuelType.pill(p.muted)
                                  .copyWith(fontWeight: FontWeight.w700),
                            ),
                            _MacroInline(
                              color: p.fat,
                              text: 'L ${fuelQty(_fat)} g',
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final unit in _PortionUnit.values)
                              FuelChoiceChip(
                                key: Key('fuel-unit-${unit.label}'),
                                label: unit.label,
                                selected: unit == _unit,
                                horizontalPadding: 18,
                                onTap: () => _selectUnit(unit),
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            _StepButton(
                              key: const Key('fuel-stepper-minus'),
                              icon: Icons.remove_rounded,
                              semanticLabel: 'Kurangi porsi',
                              onTap: _canDecrement
                                  ? () => _changeQuantity(-1)
                                  : null,
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.baseline,
                                        textBaseline: TextBaseline.alphabetic,
                                        children: [
                                          Text(
                                            fuelQty(_quantity),
                                            key: const Key('fuel-portion-qty'),
                                            style: FuelType.stepper(p.ink),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            _unit.suffix,
                                            style: TextStyle(
                                              fontFamily: FuelType.body,
                                              fontSize: 14,
                                              height: 18 / 14,
                                              fontWeight: FontWeight.w600,
                                              color: p.muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _unit.hint,
                                      textAlign: TextAlign.center,
                                      style: FuelType.micro(p.muted),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            _StepButton(
                              key: const Key('fuel-stepper-plus'),
                              icon: Icons.add_rounded,
                              semanticLabel: 'Tambah porsi',
                              onTap: () => _changeQuantity(1),
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        const FuelSectionLabel('WAKTU MAKAN'),
                        const SizedBox(height: 10),
                        // All four meals fit on one row at 430px; narrower screens
                        // wrap the last chip onto a second row.
                        Wrap(
                          spacing: 6,
                          runSpacing: 8,
                          children: [
                            for (
                              var i = 0;
                              i < FuelSampleData.portionMeals.length;
                              i++
                            )
                              FuelChoiceChip(
                                key: Key('fuel-meal-${_mealKeys[i]}'),
                                label: FuelSampleData.portionMeals[i],
                                selected: i == _mealIndex,
                                horizontalPadding: 10,
                                onTap: () => setState(() => _mealIndex = i),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                // Actions stay pinned to the bottom of the sheet (thumb zone)
                // and remain reachable while the details above scroll.
                DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: p.line)),
                  ),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(20, 12, 20, 12 + bottomInset),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _CtaButton(label: ctaLabel),
                        const SizedBox(height: 4),
                        const Center(child: _DeleteButton()),
                      ],
                    ),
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

class _MacroInline extends StatelessWidget {
  const _MacroInline({required this.color, required this.text});

  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 6),
        Text(
          text,
          style: TextStyle(
            fontFamily: FuelType.body,
            fontSize: 14,
            height: 20 / 14,
            fontWeight: FontWeight.w700,
            color: p.ink,
            fontFeatures: FuelType.tabular,
          ),
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    super.key,
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
  });

  final IconData icon;
  final String semanticLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    final enabled = onTap != null;
    return Tooltip(
      message: semanticLabel,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: semanticLabel,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: enabled ? p.ink : p.line, width: 1.5),
              ),
              child: Icon(
                icon,
                size: 24,
                color: enabled ? p.ink : p.muted.withValues(alpha: 0.5),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-width lime CTA with ink label and tabular kcal.
class _CtaButton extends StatelessWidget {
  const _CtaButton({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    return Semantics(
      button: true,
      child: Material(
        color: p.lime,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('fuel-portion-cta'),
          onTap: () => showFuelPrototypeSnack(context),
          overlayColor: WidgetStatePropertyAll(
            p.onLime.withValues(alpha: 0.12),
          ),
          child: SizedBox(
            height: 56,
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: FuelType.body,
                      fontSize: 16,
                      height: 20 / 16,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.1,
                      color: p.onLime,
                      fontFeatures: FuelType.tabular,
                    ),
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

/// Secondary destructive text action: orange, 48px tall, prototype-only.
class _DeleteButton extends StatelessWidget {
  const _DeleteButton();

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    return Semantics(
      button: true,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('fuel-portion-delete'),
          onTap: () => showFuelPrototypeSnack(context),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 48,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Hapus catatan',
              style: TextStyle(
                fontFamily: FuelType.body,
                fontSize: 14,
                height: 20 / 14,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.1,
                color: p.orangeText,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
