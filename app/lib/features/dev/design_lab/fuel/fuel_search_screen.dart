import 'package:material_ui/material_ui.dart';

import 'fuel_sample_data.dart';
import 'fuel_tokens.dart';
import 'fuel_widgets.dart';

/// Lab screen 2 — "Catat makan" food search in the Fuel direction.
///
/// Full-screen flow: no bottom navigation, back arrow visible. Typing,
/// filtering and navigating to a portion are visual-only in the lab.
class FuelSearchScreen extends StatefulWidget {
  const FuelSearchScreen({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  State<FuelSearchScreen> createState() => _FuelSearchScreenState();
}

class _FuelSearchScreenState extends State<FuelSearchScreen> {
  final TextEditingController _controller = TextEditingController();
  int _categoryIndex = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return SingleChildScrollView(
      key: const Key('fuel-search-scroll'),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 32 + bottomInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              FuelIconButton(
                key: const Key('fuel-search-back'),
                icon: Icons.arrow_back_rounded,
                semanticLabel: 'Kembali',
                onTap: widget.onBack,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text('Catat makan', style: FuelType.h1(p.ink))),
            ],
          ),
          const SizedBox(height: 16),
          _SearchField(controller: _controller),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              _ActionButton(
                key: const Key('fuel-action-scan'),
                icon: Icons.qr_code_scanner_rounded,
                label: 'Scan',
              ),
              const SizedBox(width: 8),
              _ActionButton(
                key: const Key('fuel-action-photo'),
                icon: Icons.photo_camera_outlined,
                label: 'Foto',
              ),
            ],
          ),
          const SizedBox(height: 28),
          const FuelSectionLabel('SERING DICATAT'),
          const SizedBox(height: 10),
          _BorderedList(
            children: [
              for (final food in FuelSampleData.quickFoods)
                _QuickRow(food: food),
            ],
          ),
          const SizedBox(height: 28),
          // Tight padding/gap so all six categories sit on one row at 430px
          // and wrap gracefully on narrower phones.
          Wrap(
            spacing: 5,
            runSpacing: 8,
            children: [
              for (var i = 0; i < FuelSampleData.categories.length; i++)
                FuelChoiceChip(
                  key: Key('fuel-category-${FuelSampleData.categories[i]}'),
                  label: FuelSampleData.categories[i],
                  selected: i == _categoryIndex,
                  horizontalPadding: 10,
                  onTap: () => setState(() => _categoryIndex = i),
                ),
            ],
          ),
          const SizedBox(height: 26),
          Row(
            children: [
              const FuelSectionLabel('HASIL'),
              const Spacer(),
              Text(
                '${FuelSampleData.searchResults.length} makanan',
                style: FuelType.micro(p.muted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _BorderedList(
            children: [
              for (final food in FuelSampleData.searchResults)
                _ResultRow(food: food),
            ],
          ),
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    final inputStyle = TextStyle(
      fontFamily: FuelType.body,
      fontSize: 15,
      height: 20 / 15,
      fontWeight: FontWeight.w600,
      color: p.ink,
      letterSpacing: -0.1,
    );
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        border: Border.all(color: p.ink, width: 2),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 20, color: p.ink),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              key: const Key('fuel-search-field'),
              controller: controller,
              cursorColor: p.ink,
              cursorWidth: 1.6,
              style: inputStyle,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => showFuelPrototypeSnack(context),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: 'Cari makanan…',
                hintStyle: inputStyle.copyWith(
                  color: p.muted,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Outlined square-ish action button (Scan / Foto), 48px tall.
class _ActionButton extends StatelessWidget {
  const _ActionButton({super.key, required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: p.ink, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showFuelPrototypeSnack(context),
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 20, color: p.ink),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: FuelType.body,
                    fontSize: 13,
                    height: 18 / 13,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                    letterSpacing: 0.1,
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

/// Hairline-bounded list: top/bottom 1px lines and dividers between rows.
class _BorderedList extends StatelessWidget {
  const _BorderedList({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: p.line),
          bottom: BorderSide(color: p.line),
        ),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const FuelHairline(),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _QuickRow extends StatelessWidget {
  const _QuickRow({required this.food});

  final FuelQuickFood food;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              key: Key('fuel-quick-${food.name}'),
              onTap: () => showFuelPrototypeSnack(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      food.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: FuelType.title(p.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Terakhir ${food.lastPortion}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: FuelType.caption(p.muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text('${food.kcal}', style: FuelType.number(p.ink)),
          const SizedBox(width: 8),
          Semantics(
            button: true,
            label: 'Tambah cepat ${food.name}',
            child: Material(
              color: p.lime,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: Key('fuel-quick-add-${food.name}'),
                onTap: () => showFuelPrototypeSnack(context),
                customBorder: const CircleBorder(),
                overlayColor: WidgetStatePropertyAll(
                  p.onLime.withValues(alpha: 0.12),
                ),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Icon(Icons.add_rounded, size: 22, color: p.onLime),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.food});

  final FuelFoodResult food;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    return InkWell(
      key: Key('fuel-result-${food.name}'),
      onTap: () => showFuelPrototypeSnack(context),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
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
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: FuelType.title(p.ink),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _SourceTag(text: food.sourceTag),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${food.kcalPer100g} kkal / 100 g',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: FuelType.caption(p.muted)
                          .copyWith(fontFeatures: FuelType.tabular),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Icon(Icons.chevron_right_rounded, size: 20, color: p.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Subtle data-source tag (e.g. TKPI): 1px line, small caps.
class _SourceTag extends StatelessWidget {
  const _SourceTag({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final p = context.fuel;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: p.line),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: FuelType.body,
          fontSize: 10,
          height: 13 / 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: p.muted,
        ),
      ),
    );
  }
}
