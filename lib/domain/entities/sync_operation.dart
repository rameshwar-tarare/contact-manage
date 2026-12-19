import 'package:equatable/equatable.dart';

enum SyncOperationType {
  create,
  update,
  delete;

  String get storageValue => name;

  static SyncOperationType fromStorage(String raw) {
    return switch (raw) {
      'create' => SyncOperationType.create,
      'update' => SyncOperationType.update,
      'delete' => SyncOperationType.delete,
      _ => throw ArgumentError('Unknown SyncOperationType: $raw'),
    };
  }
}

enum SyncQueueStatus {
  pending,
  failed;

  String get storageValue => name;

  static SyncQueueStatus fromStorage(String? raw) {
    return switch (raw) {
      'failed' => SyncQueueStatus.failed,
      _ => SyncQueueStatus.pending,
    };
  }
}

/// Represents a queued offline/failed mutation awaiting synchronization.
class SyncOperation extends Equatable {
  const SyncOperation({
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

  bool isReadyForRetry(DateTime now) {
    if (nextRetryAt == null) return true;
    return !nextRetryAt!.isAfter(now);
  }

  SyncOperation copyWith({
    int? id,
    int? contactId,
    SyncOperationType? type,
    String? payloadJson,
    SyncQueueStatus? status,
    int? attemptCount,
    String? lastError,
    bool clearLastError = false,
    DateTime? nextRetryAt,
    bool clearNextRetryAt = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return SyncOperation(
      id: id ?? this.id,
      contactId: contactId ?? this.contactId,
      type: type ?? this.type,
      payloadJson: payloadJson ?? this.payloadJson,
      status: status ?? this.status,
      attemptCount: attemptCount ?? this.attemptCount,
      lastError: clearLastError ? null : (lastError ?? this.lastError),
      nextRetryAt: clearNextRetryAt ? null : (nextRetryAt ?? this.nextRetryAt),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  List<Object?> get props => [
    id,
    contactId,
    type,
    payloadJson,
    status,
    attemptCount,
    lastError,
    nextRetryAt,
    createdAt,
    updatedAt,
  ];
}

/// Summary returned after processing the sync queue.
class SyncFlushResult extends Equatable {
  const SyncFlushResult({
    this.succeeded = 0,
    this.failed = 0,
    this.remaining = 0,
    this.skippedOffline = false,
    this.nextRetryDelay,
  });

  final int succeeded;
  final int failed;
  final int remaining;
  final bool skippedOffline;
  final Duration? nextRetryDelay;

  @override
  List<Object?> get props => [
    succeeded,
    failed,
    remaining,
    skippedOffline,
    nextRetryDelay,
  ];
}

/// Snapshot of pending & failed sync operations surfaced in banners/UI.
class SyncSummary extends Equatable {
  const SyncSummary({
    this.pendingCount = 0,
    this.failedCount = 0,
  });

  final int pendingCount;
  final int failedCount;

  int get totalQueued => pendingCount + failedCount;
  bool get hasPending => pendingCount > 0;
  bool get hasFailed => failedCount > 0;

  @override
  List<Object?> get props => [pendingCount, failedCount];
}
