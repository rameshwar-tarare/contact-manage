import '../../domain/entities/sync_operation.dart';

/// SQLite row model for the `sync_queue` table.
class SyncOperationModel {
  const SyncOperationModel({
    required this.id,
    required this.contactId,
    required this.type,
    required this.payloadJson,
    required this.status,
    required this.attemptCount,
    this.lastError,
    this.nextRetryAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final int contactId;
  final SyncOperationType type;
  final String payloadJson;
  final SyncQueueStatus status;
  final int attemptCount;
  final String? lastError;
  final DateTime? nextRetryAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory SyncOperationModel.fromDbMap(Map<String, Object?> map) {
    final nextRetryMs = map['next_retry_at'] as int?;
    return SyncOperationModel(
      id: map['id'] as int,
      contactId: map['contact_id'] as int,
      type: SyncOperationType.fromStorage(map['operation_type'] as String),
      payloadJson: (map['payload_json'] as String?) ?? '{}',
      status: SyncQueueStatus.fromStorage(map['status'] as String?),
      attemptCount: (map['attempt_count'] as int?) ?? 0,
      lastError: map['last_error'] as String?,
      nextRetryAt: nextRetryMs != null
          ? DateTime.fromMillisecondsSinceEpoch(nextRetryMs, isUtc: true)
          : null,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        map['created_at'] as int? ?? 0,
        isUtc: true,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        map['updated_at'] as int? ?? 0,
        isUtc: true,
      ),
    );
  }

  SyncOperation toEntity() {
    return SyncOperation(
      id: id,
      contactId: contactId,
      type: type,
      payloadJson: payloadJson,
      status: status,
      attemptCount: attemptCount,
      lastError: lastError,
      nextRetryAt: nextRetryAt,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}
