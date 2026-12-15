import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/app_typography.dart';
import 'sync_state.dart';
import 'sync_ui_providers.dart';

/// Compact Fuel-styled sync indicator for the dashboard header.
///
/// Hidden when [syncStatusViewProvider] is `null` (test default) or when the
/// state is idle with nothing queued. Shows:
/// * an error chip with neutral copy and a retry action;
/// * a subtle "Menyinkronkan…" spinner while a run is in flight;
/// * an ink-outline pill with the pending outbox count.
class SyncStatusHeader extends ConsumerWidget {
  const SyncStatusHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(syncStatusViewProvider);
    if (state == null) return const SizedBox.shrink();

    if (state.status == SyncStatus.error) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: _ErrorChip(
          onRetry: () {
            final trigger = ref.read(manualSyncTriggerProvider);
            unawaited(
              Future<void>.sync(trigger).catchError((Object error) {
                debugPrint('SyncStatusHeader: retry failed: $error');
              }),
            );
          },
        ),
      );
    }

    if (state.status == SyncStatus.syncing) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Align(
          alignment: Alignment.centerLeft,
          child: const _SyncingIndicator(),
        ),
      );
    }

    if (state.pendingCount > 0) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Align(
          alignment: Alignment.centerLeft,
          child: _PendingPill(pendingCount: state.pendingCount),
        ),
      );
    }

    return const SizedBox.shrink();
  }
}

class _ErrorChip extends StatelessWidget {
  const _ErrorChip({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      key: const Key('sync-error-banner'),
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.outline),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off_rounded, size: 16, color: palette.textSecondary),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Sebagian data belum tersinkron. Coba lagi.',
              style: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 12,
                height: 16 / 12,
                fontWeight: FontWeight.w500,
                color: palette.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          TextButton(
            key: const Key('sync-retry-button'),
            onPressed: onRetry,
            style: TextButton.styleFrom(
              foregroundColor: palette.textPrimary,
              minimumSize: const Size(48, 36),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: TextStyle(
                fontFamily: AppTypography.fontFamily,
                fontSize: 12,
                height: 16 / 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: const Text('Coba lagi'),
          ),
        ],
      ),
    );
  }
}

class _SyncingIndicator extends StatelessWidget {
  const _SyncingIndicator();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      key: const Key('sync-syncing-indicator'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: palette.primary,
            border: Border.all(
              color: palette.textPrimary.withValues(alpha: 0.35),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          'Menyinkronkan…',
          style: TextStyle(
            fontFamily: AppTypography.fontFamily,
            fontSize: 12,
            height: 16 / 12,
            fontWeight: FontWeight.w500,
            color: palette.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _PendingPill extends StatelessWidget {
  const _PendingPill({required this.pendingCount});

  final int pendingCount;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      key: const Key('sync-pending-badge'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: palette.textPrimary.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.cloud_upload_outlined,
            size: 14,
            color: palette.textPrimary,
          ),
          const SizedBox(width: 5),
          Text(
            '$pendingCount belum tersinkron',
            style: TextStyle(
              fontFamily: AppTypography.fontFamily,
              fontSize: 12,
              height: 16 / 12,
              fontWeight: FontWeight.w600,
              color: palette.textPrimary,
              fontFeatures: AppTypography.tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}
