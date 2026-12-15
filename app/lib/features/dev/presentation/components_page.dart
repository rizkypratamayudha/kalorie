import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/ui/app_card.dart';
import '../../../core/ui/calorie_ring.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/macro_bar.dart';
import '../../../core/ui/primary_button.dart';

class ComponentsPage extends StatelessWidget {
  const ComponentsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Komponen')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          Text('Ring kalori', style: textTheme.titleMedium),
          const SizedBox(height: AppSpacing.md),
          const Center(
            child: CalorieRing(consumed: 1480, target: 2100),
          ),
          const SizedBox(height: AppSpacing.xl),
          Text('Makro', style: textTheme.titleMedium),
          const SizedBox(height: AppSpacing.md),
          AppCard(
            child: Column(
              children: [
                MacroBar(
                  label: 'Protein',
                  value: 78,
                  target: 105,
                  color: palette.protein,
                ),
                const SizedBox(height: AppSpacing.md),
                MacroBar(
                  label: 'Karbo',
                  value: 160,
                  target: 230,
                  color: palette.carb,
                ),
                const SizedBox(height: AppSpacing.md),
                MacroBar(
                  label: 'Lemak',
                  value: 52,
                  target: 70,
                  color: palette.fat,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          Text('Tombol', style: textTheme.titleMedium),
          const SizedBox(height: AppSpacing.md),
          PrimaryButton(label: 'Simpan entri', onPressed: () {}),
          const SizedBox(height: AppSpacing.md),
          PrimaryButton(
            label: 'Tambah makanan',
            icon: Icons.add,
            onPressed: () {},
          ),
          const SizedBox(height: AppSpacing.xl),
          Text('Empty state', style: textTheme.titleMedium),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            height: 280,
            child: EmptyState(
              icon: Icons.restaurant_outlined,
              title: 'Belum ada catatan',
              message: 'Mulai dari sarapan? Hanya butuh tiga ketukan.',
              action: PrimaryButton(
                label: 'Catat sarapan',
                expand: false,
                onPressed: () {},
              ),
            ),
          ),
        ],
      ),
    );
  }
}
