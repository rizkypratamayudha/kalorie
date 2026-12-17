import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/ui/app_card.dart';
import '../../../../core/ui/neo_widgets.dart';
import '../../../foods/food_format.dart';
import '../../diary_notes_providers.dart';

class DiarySkeleton extends StatelessWidget {
  const DiarySkeleton({super.key});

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
            border: Border.all(
              color: palette.border.withValues(alpha: 0.35),
              width: 1,
            ),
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
            bar(width: 44, height: 44, radius: 10),
            bar(width: 120, height: 18),
            bar(width: 44, height: 44, radius: 10),
          ],
        ),
        const SizedBox(height: 20),
        bar(height: 190, radius: 16),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(child: bar(height: 112, radius: 12)),
            const SizedBox(width: 10),
            Expanded(child: bar(height: 112, radius: 12)),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: bar(height: 112, radius: 12)),
            const SizedBox(width: 10),
            Expanded(child: bar(height: 112, radius: 12)),
          ],
        ),
      ],
    );
  }
}

class SaveMealPresetDialog extends StatefulWidget {
  const SaveMealPresetDialog({
    super.key,
    required this.initialName,
    required this.itemCount,
    required this.totalKcal,
  });

  final String initialName;
  final int itemCount;
  final double totalKcal;

  @override
  State<SaveMealPresetDialog> createState() => _SaveMealPresetDialogState();
}

class _SaveMealPresetDialogState extends State<SaveMealPresetDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _error = 'Nama paket wajib diisi.');
      return;
    }
    Navigator.of(context).pop(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AlertDialog(
      title: const Text('Simpan paket makan'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${widget.itemCount} item · ${formatKcal(widget.totalKcal)} akan bisa '
            'dicatat ulang dalam 1 ketukan dari halaman pencarian.',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 13,
              height: 18 / 13,
              color: palette.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            key: const Key('save-meal-name-input'),
            controller: _controller,
            autofocus: true,
            maxLength: 50,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Nama paket',
              hintText: 'Contoh: Sarapan rutin',
              counterText: '',
              errorText: _error,
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('save-meal-confirm'),
          onPressed: _submit,
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

class DiaryNoteCard extends StatelessWidget {
  const DiaryNoteCard({super.key, required this.note, required this.onEdit});

  final String? note;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final hasNote = note != null && note!.isNotEmpty;
    return AppCard(
      key: const Key('diary-note-card'),
      inkKey: const Key('diary-note-edit'),
      onTap: onEdit,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      borderWidth: AppBorderWidth.regular,
      shadowOffset: 3,
      radius: AppRadius.md,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: hasNote ? palette.primary : palette.background,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: palette.border,
                width: AppBorderWidth.thin,
              ),
            ),
            child: Icon(
              hasNote ? Icons.sticky_note_2_outlined : Icons.edit_note_rounded,
              size: 18,
              color: hasNote ? palette.onPrimary : palette.textSecondary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                NeoSectionHeader(
                  title: 'CATATAN HARI INI',
                  markerSize: 7,
                  textColor: palette.textSecondary,
                ),
                const SizedBox(height: 4),
                Text(
                  hasNote
                      ? note!
                      : 'Tulis catatan singkat (mis. cheat day, tidur, olahraga)…',
                  key: const Key('diary-note-text'),
                  style: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 13,
                    height: 18 / 13,
                    fontWeight: hasNote ? FontWeight.w500 : FontWeight.w400,
                    color: hasNote
                        ? palette.textPrimary
                        : palette.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: palette.textSecondary,
          ),
        ],
      ),
    );
  }
}

class DiaryNoteDialog extends StatefulWidget {
  const DiaryNoteDialog({super.key, this.initialText});

  final String? initialText;

  @override
  State<DiaryNoteDialog> createState() => _DiaryNoteDialogState();
}

class _DiaryNoteDialogState extends State<DiaryNoteDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AlertDialog(
      title: const Text('Catatan hari ini'),
      content: TextField(
        key: const Key('diary-note-input'),
        controller: _controller,
        autofocus: true,
        maxLines: 4,
        maxLength: maxDiaryNoteLength,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          hintText: 'Contoh: Latihan beban 45 menit, tidur 7 jam…',
        ),
      ),
      actions: [
        if (widget.initialText != null && widget.initialText!.isNotEmpty)
          TextButton(
            key: const Key('diary-note-clear'),
            onPressed: () => Navigator.of(context).pop(''),
            style: TextButton.styleFrom(foregroundColor: palette.danger),
            child: const Text('Hapus'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('diary-note-save'),
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
