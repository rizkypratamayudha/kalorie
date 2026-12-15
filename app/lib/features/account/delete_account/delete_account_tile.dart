import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_providers.dart';
import '../../../core/sync/sync_providers.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/app_typography.dart';
import 'delete_account_service.dart';

/// Fuel-styled dangerous action card that starts the permanent account
/// deletion flow. Reusable from the account screen.
class DeleteAccountTile extends ConsumerWidget {
  const DeleteAccountTile({super.key});

  Future<void> _openDialog(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => const _DeleteAccountDialog(),
    );
    if (confirmed != true || !context.mounted) return;

    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go('/masuk');
    } else {
      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil('/masuk', (route) => false);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;

    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.danger.withValues(alpha: 0.5)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const Key('delete-account-button'),
          onTap: () => unawaited(_openDialog(context)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: <Widget>[
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: palette.danger.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.delete_forever_rounded,
                    size: 22,
                    color: palette.danger,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Hapus akun',
                        style: TextStyle(
                          fontFamily: AppTypography.fontFamily,
                          fontSize: 15,
                          height: 20 / 15,
                          fontWeight: FontWeight.w700,
                          color: palette.danger,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Hapus akun dan semua data secara permanen',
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
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 22,
                  color: palette.danger,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DeleteAccountDialog extends ConsumerStatefulWidget {
  const _DeleteAccountDialog();

  @override
  ConsumerState<_DeleteAccountDialog> createState() =>
      _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<_DeleteAccountDialog> {
  static const String _confirmWord = 'HAPUS';

  final TextEditingController _controller = TextEditingController();
  bool _deleting = false;
  String? _error;

  bool get _canConfirm =>
      !_deleting && _controller.text.trim() == _confirmWord;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (!_canConfirm) return;

    setState(() {
      _deleting = true;
      _error = null;
    });

    DeleteAccountResult result;
    try {
      result = await ref.read(deleteAccountServiceProvider).deleteAccount();
    } catch (error) {
      debugPrint('DeleteAccount: unexpected service error: $error');
      result = const DeleteAccountFailure();
    }
    if (!mounted) return;

    if (!result.isSuccess) {
      setState(() {
        _deleting = false;
        _error = result.errorMessage ?? DeleteAccountFailure.defaultMessage;
      });
      return;
    }

    // The server account is already gone. Clear local data and sign out as
    // best-effort cleanup, then return the user to the login screen.
    try {
      await ref.read(syncControllerProvider.notifier).clearUserData();
    } catch (error) {
      debugPrint('DeleteAccount: clearUserData failed: $error');
    }
    if (!mounted) return;
    try {
      await ref.read(authRepositoryProvider).signOut();
    } catch (error) {
      debugPrint('DeleteAccount: signOut failed: $error');
    }
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final textTheme = Theme.of(context).textTheme;
    final bodySmall = TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontSize: 13,
      height: 19 / 13,
      fontWeight: FontWeight.w500,
      color: palette.textSecondary,
    );
    final error = _error;

    return AlertDialog(
      key: const Key('delete-account-dialog'),
      backgroundColor: palette.surface,
      title: Text(
        'Hapus akun?',
        style: TextStyle(
          fontFamily: AppTypography.displayFontFamily,
          fontSize: 22,
          height: 26 / 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
          color: palette.textPrimary,
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Tindakan ini permanen dan tidak bisa dibatalkan. Semua data '
              'berikut akan dihapus dari server dan perangkat ini:',
              style: bodySmall,
            ),
            const SizedBox(height: 12),
            for (final item in const <String>[
              'Profil dan target kalori',
              'Catatan makanan dan riwayat harian',
              'Riwayat berat badan',
              'Makanan custom dan favorit',
              'Data akun dan sisa kuota',
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Icon(
                        Icons.circle,
                        size: 5,
                        color: palette.danger,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(item, style: bodySmall)),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            Text(
              'Ketik $_confirmWord untuk mengonfirmasi.',
              style: bodySmall.copyWith(
                color: palette.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('delete-account-input'),
              controller: _controller,
              enabled: !_deleting,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.characters,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => unawaited(_confirm()),
              decoration: const InputDecoration(
                hintText: _confirmWord,
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            if (error != null) ...<Widget>[
              const SizedBox(height: 12),
              Container(
                key: const Key('delete-account-error'),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: palette.danger.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: palette.danger.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  error,
                  style: textTheme.bodySmall?.copyWith(
                    color: palette.danger,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          key: const Key('delete-account-cancel'),
          onPressed: _deleting
              ? null
              : () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: const Key('delete-account-confirm'),
          onPressed: _canConfirm ? () => unawaited(_confirm()) : null,
          style: FilledButton.styleFrom(
            backgroundColor: palette.danger,
            foregroundColor: Theme.of(context).colorScheme.onError,
            disabledBackgroundColor: palette.outline,
            disabledForegroundColor: palette.textSecondary,
          ),
          child: _deleting
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: palette.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text('Menghapus…'),
                  ],
                )
              : const Text('Hapus akun'),
        ),
      ],
    );
  }
}
