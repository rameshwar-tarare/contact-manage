import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/sync_operation.dart';
import '../providers/di_providers.dart';
import '../providers/navigation_provider.dart';
import '../widgets/state_views.dart';

class SyncQueueScreen extends ConsumerWidget {
  const SyncQueueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final opsAsync = ref.watch(syncOperationsStreamProvider);
    final isOnline = ref.watch(isOnlineProvider).valueOrNull ?? true;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => ref.read(navigationProvider.notifier).pop(),
        ),
        title: const Text('Sync Queue'),
        actions: [
          TextButton.icon(
            onPressed: isOnline
                ? () => unawaited(ref.read(syncEngineProvider).retryFailedNow())
                : null,
            icon: const Icon(Icons.sync),
            label: const Text('Sync now'),
          ),
        ],
      ),
      body: SafeArea(
        child: opsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => ErrorStateView(
            title: 'Could not read sync queue',
            message: '$err',
            onRetry: () => ref.invalidate(syncOperationsStreamProvider),
          ),
          data: (operations) {
            if (operations.isEmpty) {
              return const EmptyStateView(
                icon: Icons.cloud_done_outlined,
                title: 'All caught up',
                message: 'Every local change has been synced.',
              );
            }

            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: operations.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) =>
                  _SyncOperationCard(operation: operations[index]),
            );
          },
        ),
      ),
    );
  }
}

class _SyncOperationCard extends StatelessWidget {
  const _SyncOperationCard({required this.operation});

  final SyncOperation operation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isFailed = operation.status == SyncQueueStatus.failed;
    final opLabel = operation.type.name.toUpperCase();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Chip(
                  label: Text(opLabel),
                  visualDensity: VisualDensity.compact,
                  side: BorderSide.none,
                  backgroundColor: scheme.primaryContainer,
                  labelStyle: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Contact #${operation.contactId}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  isFailed ? 'Failed' : 'Pending',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isFailed ? scheme.error : scheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Attempts: ${operation.attemptCount}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (operation.nextRetryAt != null) ...[
              const SizedBox(height: 2),
              Text(
                'Next retry: ${_formatTime(operation.nextRetryAt!.toLocal())}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (operation.lastError != null &&
                operation.lastError!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.errorContainer.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  operation.lastError!,
                  style: TextStyle(
                    color: scheme.onErrorContainer,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}
