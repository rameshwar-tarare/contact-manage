import 'package:flutter/material.dart';

import '../../domain/entities/contact.dart';

class SyncStatusBadge extends StatelessWidget {
  const SyncStatusBadge({
    super.key,
    required this.status,
    this.compact = false,
  });

  final SyncStatus status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (IconData icon, String label, Color bg, Color fg) = switch (status) {
      SyncStatus.synced => (
        Icons.cloud_done_outlined,
        'Synced',
        scheme.secondaryContainer.withValues(alpha: 0.7),
        scheme.onSecondaryContainer,
      ),
      SyncStatus.pending => (
        Icons.schedule,
        'Pending',
        Colors.amber.withValues(alpha: 0.2),
        Theme.of(context).brightness == Brightness.dark
            ? Colors.amber.shade200
            : Colors.amber.shade900,
      ),
      SyncStatus.failed => (
        Icons.error_outline,
        'Failed',
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
    };

    if (compact) {
      return Tooltip(
        message: 'Sync status: $label',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: fg),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: fg),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
