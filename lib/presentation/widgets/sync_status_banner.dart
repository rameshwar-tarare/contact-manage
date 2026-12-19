import 'package:flutter/material.dart';

import '../../domain/entities/sync_operation.dart';

class SyncStatusBanner extends StatelessWidget {
  const SyncStatusBanner({
    super.key,
    required this.isOnline,
    required this.summary,
    required this.onViewQueue,
    required this.onRetry,
  });

  final bool isOnline;
  final SyncSummary summary;
  final VoidCallback onViewQueue;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final showOffline = !isOnline;
    final showQueue = summary.totalQueued > 0;
    if (!showOffline && !showQueue) {
      return const SizedBox.shrink();
    }

    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final Color background;
    final Color foreground;
    final IconData icon;
    final String message;

    if (summary.hasFailed) {
      background = scheme.errorContainer;
      foreground = scheme.onErrorContainer;
      icon = Icons.sync_problem_outlined;
      message =
          '${summary.failedCount} change${summary.failedCount == 1 ? '' : 's'} failed to sync'
          '${summary.hasPending ? ' (${summary.pendingCount} pending)' : ''}.';
    } else if (showOffline) {
      background = Colors.amber.withValues(alpha: isDark ? 0.22 : 0.18);
      foreground = isDark ? Colors.amber.shade100 : Colors.amber.shade900;
      icon = Icons.cloud_off_outlined;
      message = summary.hasPending
          ? 'Offline · ${summary.pendingCount} pending change${summary.pendingCount == 1 ? '' : 's'} queued'
          : 'Offline · Showing saved local contacts';
    } else {
      background = scheme.primaryContainer;
      foreground = scheme.onPrimaryContainer;
      icon = Icons.sync;
      message =
          '${summary.pendingCount} change${summary.pendingCount == 1 ? '' : 's'} waiting to sync';
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onViewQueue,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(icon, color: foreground, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    message,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (summary.hasFailed && isOnline)
                  TextButton(
                    onPressed: onRetry,
                    style: TextButton.styleFrom(
                      foregroundColor: foreground,
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('Retry'),
                  )
                else if (showQueue)
                  TextButton(
                    onPressed: onViewQueue,
                    style: TextButton.styleFrom(
                      foregroundColor: foreground,
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('View'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
