import 'dart:convert';
import 'dart:math';

import '../../core/error/app_exception.dart';
import '../../core/error/failure.dart';
import '../../core/network/connectivity_service.dart';
import '../../core/utils/validators.dart';
import '../../domain/entities/contact.dart';
import '../../domain/entities/contact_results.dart';
import '../../domain/entities/sync_operation.dart';
import '../../domain/repositories/contact_repository.dart';
import '../datasources/contact_local_datasource.dart';
import '../datasources/contact_remote_datasource.dart';
import '../models/contact_model.dart';
import '../models/sync_operation_model.dart';

typedef Clock = DateTime Function();

/// Offline-first implementation of [ContactRepository].
///
/// The local SQLite database is always the single source of truth.
/// Mutations write locally first, coalesce queued operations per contact,
/// and flush automatically when connectivity returns using exponential backoff.
class ContactRepositoryImpl implements ContactRepository {
  ContactRepositoryImpl({
    required ContactLocalDataSource localDataSource,
    required ContactRemoteDataSource remoteDataSource,
    required ConnectivityService connectivityService,
    Clock? clock,
    this.baseBackoff = const Duration(seconds: 2),
    this.maxBackoff = const Duration(seconds: 60),
  }) : _local = localDataSource,
       _remote = remoteDataSource,
       _connectivity = connectivityService,
       _clock = clock ?? (() => DateTime.now().toUtc());

  final ContactLocalDataSource _local;
  final ContactRemoteDataSource _remote;
  final ConnectivityService _connectivity;
  final Clock _clock;

  final Duration baseBackoff;
  final Duration maxBackoff;

  Future<SyncFlushResult>? _activeFlush;

  @override
  Stream<List<Contact>> watchContacts({
    String query = '',
    ContactSortOption sort = ContactSortOption.defaultOrder,
  }) {
    return _local
        .watchContacts(query: query, sort: sort)
        .map((models) => models.map((m) => m.toEntity()).toList());
  }

  @override
  Stream<Contact?> watchContactById(int id) {
    return _local.watchContactById(id).map((m) => m?.toEntity());
  }

  @override
  Stream<List<SyncOperation>> watchSyncOperations() {
    return _local
        .watchSyncOperations()
        .map((models) => models.map((m) => m.toEntity()).toList());
  }

  @override
  Stream<SyncSummary> watchSyncSummary() => _local.watchSyncSummary();

  @override
  Future<Contact?> getLocalContactById(int id) async {
    final model = await _local.getContactById(id);
    return model?.toEntity();
  }

  @override
  Future<bool> hasCachedContacts() => _local.hasCachedContacts();

  @override
  Future<RemoteSyncResult> refreshContactDetail(int id) async {
    final local = await _local.getContactById(id);
    if (local == null || local.isLocalOnly || local.remoteId == null) {
      return const RemoteSyncResult(
        totalRemote: 0,
        fetchedCount: 0,
        hasMore: false,
        isFromCache: true,
      );
    }
    if (!await _connectivity.isConnected) {
      return const RemoteSyncResult(
        totalRemote: 0,
        fetchedCount: 0,
        hasMore: false,
        isFromCache: true,
        failure: NetworkFailure(),
      );
    }
    try {
      final remote = await _remote.fetchUserById(local.remoteId!);
      await _local.upsertRemoteContactDetail(remote);
      return const RemoteSyncResult(
        totalRemote: 1,
        fetchedCount: 1,
        hasMore: false,
      );
    } catch (e) {
      return RemoteSyncResult(
        totalRemote: 0,
        fetchedCount: 0,
        hasMore: false,
        isFromCache: true,
        failure: mapExceptionToFailure(e),
      );
    }
  }

  @override
  Future<RemoteSyncResult> refreshContacts({int limit = 20}) async {
    if (!await _connectivity.isConnected) {
      return const RemoteSyncResult(
        totalRemote: 0,
        fetchedCount: 0,
        hasMore: true,
        isFromCache: true,
        failure: NetworkFailure(),
      );
    }

    try {
      final page = await _remote.fetchUsers(limit: limit, skip: 0);
      await _local.upsertRemoteContacts(page.users);
      return RemoteSyncResult(
        totalRemote: page.total,
        fetchedCount: page.users.length,
        hasMore: page.hasMore,
      );
    } catch (e) {
      return RemoteSyncResult(
        totalRemote: 0,
        fetchedCount: 0,
        hasMore: true,
        isFromCache: true,
        failure: mapExceptionToFailure(e),
      );
    }
  }

  @override
  Future<RemoteSyncResult> fetchNextPage({
    required int skip,
    int limit = 20,
  }) async {
    if (!await _connectivity.isConnected) {
      return const RemoteSyncResult(
        totalRemote: 0,
        fetchedCount: 0,
        hasMore: true,
        isFromCache: true,
        failure: NetworkFailure(),
      );
    }

    try {
      final page = await _remote.fetchUsers(limit: limit, skip: skip);
      await _local.upsertRemoteContacts(page.users);
      return RemoteSyncResult(
        totalRemote: page.total,
        fetchedCount: page.users.length,
        hasMore: page.hasMore,
      );
    } catch (e) {
      return RemoteSyncResult(
        totalRemote: 0,
        fetchedCount: 0,
        hasMore: true,
        isFromCache: true,
        failure: mapExceptionToFailure(e),
      );
    }
  }

  @override
  Future<RemoteSyncResult> syncSearchResults({
    required String query,
    int limit = 20,
    int skip = 0,
    Object? cancelToken,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      return const RemoteSyncResult(
        totalRemote: 0,
        fetchedCount: 0,
        hasMore: false,
      );
    }
    if (!await _connectivity.isConnected) {
      return const RemoteSyncResult(
        totalRemote: 0,
        fetchedCount: 0,
        hasMore: false,
        isFromCache: true,
        failure: NetworkFailure('Offline — showing local search results.'),
      );
    }

    try {
      final page = await _remote.searchUsers(
        query: trimmed,
        limit: limit,
        skip: skip,
        cancelToken: cancelToken,
      );
      await _local.upsertRemoteContacts(page.users);
      return RemoteSyncResult(
        totalRemote: page.total,
        fetchedCount: page.users.length,
        hasMore: page.hasMore,
      );
    } on CancelledRequestException {
      // Stale search request was intentionally cancelled.
      return const RemoteSyncResult(
        totalRemote: 0,
        fetchedCount: 0,
        hasMore: false,
        isFromCache: true,
      );
    } catch (e) {
      return RemoteSyncResult(
        totalRemote: 0,
        fetchedCount: 0,
        hasMore: false,
        isFromCache: true,
        failure: mapExceptionToFailure(e),
      );
    }
  }

  @override
  Future<MutationResult> createContact(ContactInput input) async {
    final now = _clock();
    final split = ContactValidators.splitFullName(input.fullName);
    final template = ContactModel(
      id: 0,
      firstName: split.firstName,
      lastName: split.lastName,
      email: input.email.trim(),
      phone: input.phone.trim(),
      companyName: input.companyName.trim(),
      companyTitle: input.companyTitle.trim(),
      street: input.street.trim(),
      city: input.city.trim(),
      state: input.state.trim(),
      country: input.country.trim(),
      syncStatus: SyncStatus.pending,
      isLocalOnly: true,
      updatedAt: now,
    );
    final payloadJson = jsonEncode(template.toJson());

    final created = await _local.createLocalContactWithQueue(
      contactTemplate: template,
      payloadJson: payloadJson,
      now: now,
    );

    if (!await _connectivity.isConnected) {
      return MutationResult(
        contact: created.contact.toEntity(),
        queuedOffline: true,
      );
    }

    final flush = await processSyncQueue();
    final refreshed = await _local.getContactById(created.contact.id);
    return MutationResult(
      contact: (refreshed ?? created.contact).toEntity(),
      queuedOffline: flush.failed > 0 || flush.remaining > 0,
    );
  }

  @override
  Future<MutationResult> updateContact(int id, ContactInput input) async {
    final existing = await _local.getContactById(id);
    if (existing == null) {
      return const MutationResult(
        failure: CacheFailure('Contact no longer exists locally.'),
      );
    }

    final now = _clock();
    final split = ContactValidators.splitFullName(input.fullName);
    final updated = ContactModel(
      id: existing.id,
      remoteId: existing.remoteId,
      firstName: split.firstName,
      lastName: split.lastName,
      email: input.email.trim(),
      phone: input.phone.trim(),
      imageUrl: existing.imageUrl,
      username: existing.username,
      age: existing.age,
      gender: existing.gender,
      birthDate: existing.birthDate,
      companyName: input.companyName.trim(),
      companyTitle: input.companyTitle.trim(),
      department: existing.department,
      street: input.street.trim(),
      city: input.city.trim(),
      state: input.state.trim(),
      postalCode: existing.postalCode,
      country: input.country.trim(),
      university: existing.university,
      syncStatus: SyncStatus.pending,
      isDeleted: false,
      isLocalOnly: true,
      updatedAt: now,
    );

    final payloadMap = updated.toJson();
    if (existing.remoteId != null) {
      payloadMap['remoteId'] = existing.remoteId;
    }
    final payloadJson = jsonEncode(payloadMap);

    final result = await _local.updateLocalContactWithQueue(
      updatedContact: updated,
      payloadJson: payloadJson,
      now: now,
    );

    if (!await _connectivity.isConnected) {
      return MutationResult(
        contact: result.contact.toEntity(),
        queuedOffline: true,
      );
    }

    final flush = await processSyncQueue();
    final refreshed = await _local.getContactById(id);
    return MutationResult(
      contact: (refreshed ?? result.contact).toEntity(),
      queuedOffline: flush.failed > 0 || flush.remaining > 0,
    );
  }

  @override
  Future<MutationResult> deleteContact(int id) async {
    final existing = await _local.getContactById(id);
    if (existing == null) {
      return const MutationResult(
        failure: CacheFailure('Contact no longer exists locally.'),
      );
    }

    final now = _clock();
    final payloadJson = jsonEncode({
      if (existing.remoteId != null) 'remoteId': existing.remoteId,
    });

    final result = await _local.deleteLocalContactWithQueue(
      contactId: id,
      payloadJson: payloadJson,
      now: now,
    );

    if (result.droppedUnsyncedCreate) {
      // Unsynced local create was simply removed — nothing left to sync.
      return const MutationResult(queuedOffline: false);
    }

    if (!await _connectivity.isConnected) {
      return const MutationResult(queuedOffline: true);
    }

    final flush = await processSyncQueue();
    return MutationResult(
      queuedOffline: flush.failed > 0 || flush.remaining > 0,
    );
  }

  @override
  Future<SyncFlushResult> processSyncQueue({bool force = false}) {
    final active = _activeFlush;
    if (active != null) {
      return active;
    }
    final future = _runFlush(force: force);
    _activeFlush = future;
    future.whenComplete(() {
      if (identical(_activeFlush, future)) {
        _activeFlush = null;
      }
    });
    return future;
  }

  @override
  Future<SyncFlushResult> retryFailedSync() async {
    await _local.resetFailedOperations(_clock());
    return processSyncQueue(force: true);
  }

  Future<SyncFlushResult> _runFlush({required bool force}) async {
    if (!await _connectivity.isConnected) {
      final allOps = await _local.getSyncOperations();
      return SyncFlushResult(
        remaining: allOps.length,
        skippedOffline: true,
      );
    }

    final now = _clock();
    final operations = await _local.getReadySyncOperations(now, force: force);
    var succeeded = 0;
    var failed = 0;
    Duration? shortestRetryDelay;

    for (final op in operations) {
      // Re-check connectivity before each item in case connection dropped mid-sync.
      if (!await _connectivity.isConnected) {
        break;
      }
      try {
        await _executeOperation(op, _clock());
        succeeded++;
      } catch (e) {
        failed++;
        final failure = mapExceptionToFailure(e);
        final nextAttempt = op.attemptCount + 1;
        final delay = computeBackoffDelay(nextAttempt);
        final attemptNow = _clock();
        final nextRetryAt = attemptNow.add(delay);

        await _local.markOperationFailed(
          operationId: op.id,
          contactId: op.contactId,
          attemptCount: nextAttempt,
          errorMessage: failure.message,
          nextRetryAt: nextRetryAt,
          now: attemptNow,
        );

        if (shortestRetryDelay == null || delay < shortestRetryDelay) {
          shortestRetryDelay = delay;
        }
      }
    }

    final remainingOps = await _local.getSyncOperations();
    if (shortestRetryDelay == null && remainingOps.isNotEmpty) {
      final current = _clock();
      for (final op in remainingOps) {
        final retryAt = op.nextRetryAt;
        if (retryAt != null) {
          final remainingDelay = retryAt.difference(current);
          final clamped = remainingDelay.isNegative
              ? Duration.zero
              : remainingDelay;
          if (shortestRetryDelay == null || clamped < shortestRetryDelay) {
            shortestRetryDelay = clamped;
          }
        }
      }
    }

    return SyncFlushResult(
      succeeded: succeeded,
      failed: failed,
      remaining: remainingOps.length,
      nextRetryDelay: shortestRetryDelay,
    );
  }

  Future<void> _executeOperation(SyncOperationModel op, DateTime now) async {
    final decoded = _decodePayload(op.payloadJson);
    switch (op.type) {
      case SyncOperationType.create:
        final createdRemote = await _remote.createUser(decoded);
        await _local.markCreateSynced(
          localContactId: op.contactId,
          operationId: op.id,
          remoteId: createdRemote.id,
          now: now,
        );
      case SyncOperationType.update:
        // Locally created contacts (negative PK) are not persisted by
        // DummyJSON's simulated POST /users/add (which returns id 209), so
        // sending PUT /users/209 would always fail with 404.
        if (op.contactId < 0) {
          await _local.markUpdateSynced(
            localContactId: op.contactId,
            operationId: op.id,
            now: now,
          );
          return;
        }
        final targetRemoteId = await _resolveRemoteId(op, decoded);
        if (targetRemoteId == null) {
          await _local.markUpdateSynced(
            localContactId: op.contactId,
            operationId: op.id,
            now: now,
          );
          return;
        }
        final cleanPayload = Map<String, dynamic>.from(decoded)
          ..remove('remoteId');
        await _remote.updateUser(targetRemoteId, cleanPayload);
        await _local.markUpdateSynced(
          localContactId: op.contactId,
          operationId: op.id,
          now: now,
        );
      case SyncOperationType.delete:
        // Locally created contacts do not exist on DummyJSON's server (its
        // simulated id 209 returns 404 on DELETE), so finalize locally.
        if (op.contactId < 0) {
          await _local.markDeleteSynced(
            localContactId: op.contactId,
            operationId: op.id,
            now: now,
          );
          return;
        }
        final targetRemoteId = await _resolveRemoteId(op, decoded);
        if (targetRemoteId != null && targetRemoteId > 0) {
          try {
            await _remote.deleteUser(targetRemoteId);
          } on ServerException catch (e) {
            // Treat 404 on DELETE as idempotent success (already removed).
            if (e.statusCode != 404) rethrow;
          }
        }
        await _local.markDeleteSynced(
          localContactId: op.contactId,
          operationId: op.id,
          now: now,
        );
    }
  }

  Future<int?> _resolveRemoteId(
    SyncOperationModel op,
    Map<String, dynamic> payload,
  ) async {
    final fromPayload = payload['remoteId'];
    if (fromPayload is int && fromPayload > 0) {
      return fromPayload;
    }
    final local = await _local.getContactById(op.contactId);
    if (local?.remoteId != null && local!.remoteId! > 0) {
      return local.remoteId;
    }
    return op.contactId > 0 ? op.contactId : null;
  }

  Map<String, dynamic> _decodePayload(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    return <String, dynamic>{};
  }

  /// Computes capped exponential backoff: `baseBackoff * 2^(attempt - 1)`.
  Duration computeBackoffDelay(int attempt) {
    final clampedAttempt = max(1, min(attempt, 10));
    final multiplier = 1 << (clampedAttempt - 1);
    final millis = baseBackoff.inMilliseconds * multiplier;
    return Duration(milliseconds: min(millis, maxBackoff.inMilliseconds));
  }
}
