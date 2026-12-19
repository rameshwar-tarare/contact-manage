import 'dart:async';

import 'package:sqflite/sqflite.dart';

import '../../core/error/app_exception.dart';
import '../../domain/entities/contact.dart';
import '../../domain/entities/sync_operation.dart';
import '../models/contact_model.dart';
import '../models/sync_operation_model.dart';
import 'app_database.dart';

/// Local persistence contract backed by SQLite.
abstract interface class ContactLocalDataSource {
  Stream<List<ContactModel>> watchContacts({
    String query = '',
    ContactSortOption sort = ContactSortOption.defaultOrder,
  });

  Stream<ContactModel?> watchContactById(int id);

  Stream<List<SyncOperationModel>> watchSyncOperations();

  Stream<SyncSummary> watchSyncSummary();

  Future<List<ContactModel>> getContacts({
    String query = '',
    ContactSortOption sort = ContactSortOption.defaultOrder,
  });

  Future<ContactModel?> getContactById(int id);

  Future<bool> hasCachedContacts();

  /// Merges remote contacts into local DB without overwriting dirty
  /// (`pending`/`failed`), soft-deleted (tombstone), or local-only contacts.
  Future<void> upsertRemoteContacts(List<ContactModel> remoteContacts);

  /// Merges a single remote contact detail while preserving local dirty state.
  Future<void> upsertRemoteContactDetail(ContactModel remoteContact);

  /// Transactionally creates a local-only contact with a negative temp ID
  /// and appends a `create` operation to `sync_queue`.
  Future<({ContactModel contact, SyncOperationModel operation})>
  createLocalContactWithQueue({
    required ContactModel contactTemplate,
    required String payloadJson,
    required DateTime now,
  });

  /// Transactionally updates a local contact and coalesces queue operations:
  /// - pending/failed `create` -> updates its payload in-place
  /// - pending/failed `update` -> updates its payload in-place
  /// - otherwise -> enqueues a new `update`
  Future<({ContactModel contact, SyncOperationModel? operation})>
  updateLocalContactWithQueue({
    required ContactModel updatedContact,
    required String payloadJson,
    required DateTime now,
  });

  /// Transactionally deletes a local contact and reconciles `sync_queue`:
  /// - unsynced offline `create` -> hard-deletes contact & drops queue item
  /// - otherwise -> soft-deletes (tombstone) & replaces queued edits with `delete`
  Future<({bool droppedUnsyncedCreate, SyncOperationModel? operation})>
  deleteLocalContactWithQueue({
    required int contactId,
    required String payloadJson,
    required DateTime now,
  });

  Future<List<SyncOperationModel>> getSyncOperations();

  Future<List<SyncOperationModel>> getReadySyncOperations(
    DateTime now, {
    bool force = false,
  });

  Future<void> markCreateSynced({
    required int localContactId,
    required int operationId,
    required int remoteId,
    required DateTime now,
  });

  Future<void> markUpdateSynced({
    required int localContactId,
    required int operationId,
    required DateTime now,
  });

  /// Marks a delete synced by removing the queue row and retaining a synced
  /// soft-delete tombstone so simulated DummyJSON deletes aren't resurrected.
  Future<void> markDeleteSynced({
    required int localContactId,
    required int operationId,
    required DateTime now,
  });

  Future<void> markOperationFailed({
    required int operationId,
    required int contactId,
    required int attemptCount,
    required String errorMessage,
    required DateTime nextRetryAt,
    required DateTime now,
  });

  Future<void> resetFailedOperations(DateTime now);
}

class SqfliteContactLocalDataSource implements ContactLocalDataSource {
  SqfliteContactLocalDataSource(this._appDatabase);

  final AppDatabase _appDatabase;

  @override
  Stream<List<ContactModel>> watchContacts({
    String query = '',
    ContactSortOption sort = ContactSortOption.defaultOrder,
  }) async* {
    yield await getContacts(query: query, sort: sort);
    await for (final _ in _appDatabase.onContactsChanged) {
      yield await getContacts(query: query, sort: sort);
    }
  }

  @override
  Stream<ContactModel?> watchContactById(int id) async* {
    yield await getContactById(id);
    await for (final _ in _appDatabase.onContactsChanged) {
      yield await getContactById(id);
    }
  }

  @override
  Stream<List<SyncOperationModel>> watchSyncOperations() async* {
    yield await getSyncOperations();
    await for (final _ in _appDatabase.onSyncQueueChanged) {
      yield await getSyncOperations();
    }
  }

  @override
  Stream<SyncSummary> watchSyncSummary() async* {
    yield await _getSyncSummary();
    await for (final _ in _appDatabase.onSyncQueueChanged) {
      yield await _getSyncSummary();
    }
  }

  Future<SyncSummary> _getSyncSummary() async {
    try {
      final db = await _appDatabase.database;
      final rows = await db.rawQuery('''
        SELECT status, COUNT(*) as cnt
        FROM ${AppDatabase.syncQueueTable}
        GROUP BY status
      ''');
      var pending = 0;
      var failed = 0;
      for (final row in rows) {
        final count = (row['cnt'] as int?) ?? 0;
        if (row['status'] == SyncQueueStatus.failed.storageValue) {
          failed = count;
        } else {
          pending += count;
        }
      }
      return SyncSummary(pendingCount: pending, failedCount: failed);
    } catch (e) {
      throw CacheException('Failed to query sync summary.', cause: e);
    }
  }

  @override
  Future<List<ContactModel>> getContacts({
    String query = '',
    ContactSortOption sort = ContactSortOption.defaultOrder,
  }) async {
    try {
      final db = await _appDatabase.database;
      final trimmed = query.trim().toLowerCase();
      final orderBy = switch (sort) {
        ContactSortOption.defaultOrder =>
          'CASE WHEN id < 0 THEN 0 ELSE 1 END ASC, id ASC',
        ContactSortOption.nameAsc => 'full_name_lower ASC, id ASC',
        ContactSortOption.nameDesc => 'full_name_lower DESC, id ASC',
        ContactSortOption.cityAsc =>
          "CASE WHEN city = '' THEN 1 ELSE 0 END ASC, LOWER(city) ASC, full_name_lower ASC",
      };

      final List<Map<String, Object?>> rows;
      if (trimmed.isEmpty) {
        rows = await db.query(
          AppDatabase.contactsTable,
          where: 'is_deleted = 0',
          orderBy: orderBy,
        );
      } else {
        final pattern = '%$trimmed%';
        rows = await db.query(
          AppDatabase.contactsTable,
          where:
              'is_deleted = 0 AND (full_name_lower LIKE ? OR email_lower LIKE ? OR phone LIKE ?)',
          whereArgs: [pattern, pattern, pattern],
          orderBy: orderBy,
        );
      }
      return rows.map(ContactModel.fromDbMap).toList();
    } catch (e) {
      throw CacheException('Failed to load contacts from local storage.', cause: e);
    }
  }

  @override
  Future<ContactModel?> getContactById(int id) async {
    try {
      final db = await _appDatabase.database;
      final rows = await db.query(
        AppDatabase.contactsTable,
        where: 'id = ? AND is_deleted = 0',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      return ContactModel.fromDbMap(rows.first);
    } catch (e) {
      throw CacheException('Failed to read contact $id locally.', cause: e);
    }
  }

  @override
  Future<bool> hasCachedContacts() async {
    try {
      final db = await _appDatabase.database;
      final result = await db.rawQuery('''
        SELECT COUNT(*) as cnt
        FROM ${AppDatabase.contactsTable}
        WHERE is_deleted = 0
      ''');
      final count = Sqflite.firstIntValue(result) ?? 0;
      return count > 0;
    } catch (e) {
      throw CacheException('Failed to check cached contacts.', cause: e);
    }
  }

  @override
  Future<void> upsertRemoteContacts(List<ContactModel> remoteContacts) async {
    if (remoteContacts.isEmpty) return;
    try {
      final db = await _appDatabase.database;
      var changed = false;
      await db.transaction((txn) async {
        for (final remote in remoteContacts) {
          final existing = await txn.query(
            AppDatabase.contactsTable,
            columns: ['sync_status', 'is_deleted', 'is_local_only'],
            where: 'id = ?',
            whereArgs: [remote.id],
            limit: 1,
          );
          if (existing.isEmpty) {
            await txn.insert(
              AppDatabase.contactsTable,
              remote.toDbMap(),
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
            changed = true;
            continue;
          }
          final row = existing.first;
          final syncStatus = SyncStatus.fromStorage(
            row['sync_status'] as String?,
          );
          final isDeleted = (row['is_deleted'] as int? ?? 0) == 1;
          final isLocalOnly = (row['is_local_only'] as int? ?? 0) == 1;

          // Never overwrite local pending/failed mutations, tombstones, or
          // locally created contacts with stale server state.
          if (syncStatus != SyncStatus.synced || isDeleted || isLocalOnly) {
            continue;
          }
          await txn.update(
            AppDatabase.contactsTable,
            remote.toDbMap(),
            where: 'id = ?',
            whereArgs: [remote.id],
          );
          changed = true;
        }
      });
      if (changed) {
        _appDatabase.notifyContactsChanged();
      }
    } catch (e) {
      throw CacheException('Failed to save contacts locally.', cause: e);
    }
  }

  @override
  Future<void> upsertRemoteContactDetail(ContactModel remoteContact) {
    return upsertRemoteContacts([remoteContact]);
  }

  @override
  Future<({ContactModel contact, SyncOperationModel operation})>
  createLocalContactWithQueue({
    required ContactModel contactTemplate,
    required String payloadJson,
    required DateTime now,
  }) async {
    try {
      final db = await _appDatabase.database;
      final nowMs = now.toUtc().millisecondsSinceEpoch;
      final result = await db.transaction((txn) async {
        final minResult = await txn.rawQuery(
          'SELECT MIN(id) as min_id FROM ${AppDatabase.contactsTable}',
        );
        final minId = Sqflite.firstIntValue(minResult) ?? 0;
        final tempLocalId = minId < 0 ? minId - 1 : -1;

        final contact = ContactModel(
          id: tempLocalId,
          remoteId: null,
          firstName: contactTemplate.firstName,
          lastName: contactTemplate.lastName,
          email: contactTemplate.email,
          phone: contactTemplate.phone,
          imageUrl: contactTemplate.imageUrl,
          username: contactTemplate.username,
          age: contactTemplate.age,
          gender: contactTemplate.gender,
          birthDate: contactTemplate.birthDate,
          companyName: contactTemplate.companyName,
          companyTitle: contactTemplate.companyTitle,
          department: contactTemplate.department,
          street: contactTemplate.street,
          city: contactTemplate.city,
          state: contactTemplate.state,
          postalCode: contactTemplate.postalCode,
          country: contactTemplate.country,
          university: contactTemplate.university,
          syncStatus: SyncStatus.pending,
          isDeleted: false,
          isLocalOnly: true,
          updatedAt: now.toUtc(),
        );

        await txn.insert(AppDatabase.contactsTable, contact.toDbMap());

        final opId = await txn.insert(AppDatabase.syncQueueTable, {
          'contact_id': tempLocalId,
          'operation_type': SyncOperationType.create.storageValue,
          'payload_json': payloadJson,
          'status': SyncQueueStatus.pending.storageValue,
          'attempt_count': 0,
          'last_error': null,
          'next_retry_at': null,
          'created_at': nowMs,
          'updated_at': nowMs,
        });

        final operation = SyncOperationModel(
          id: opId,
          contactId: tempLocalId,
          type: SyncOperationType.create,
          payloadJson: payloadJson,
          status: SyncQueueStatus.pending,
          attemptCount: 0,
          createdAt: now.toUtc(),
          updatedAt: now.toUtc(),
        );

        return (contact: contact, operation: operation);
      });

      _appDatabase.notifyContactsChanged();
      _appDatabase.notifySyncQueueChanged();
      return result;
    } catch (e) {
      throw CacheException('Failed to create contact locally.', cause: e);
    }
  }

  @override
  Future<({ContactModel contact, SyncOperationModel? operation})>
  updateLocalContactWithQueue({
    required ContactModel updatedContact,
    required String payloadJson,
    required DateTime now,
  }) async {
    try {
      final db = await _appDatabase.database;
      final nowMs = now.toUtc().millisecondsSinceEpoch;
      final result = await db.transaction((txn) async {
        final pendingContact = ContactModel(
          id: updatedContact.id,
          remoteId: updatedContact.remoteId,
          firstName: updatedContact.firstName,
          lastName: updatedContact.lastName,
          email: updatedContact.email,
          phone: updatedContact.phone,
          imageUrl: updatedContact.imageUrl,
          username: updatedContact.username,
          age: updatedContact.age,
          gender: updatedContact.gender,
          birthDate: updatedContact.birthDate,
          companyName: updatedContact.companyName,
          companyTitle: updatedContact.companyTitle,
          department: updatedContact.department,
          street: updatedContact.street,
          city: updatedContact.city,
          state: updatedContact.state,
          postalCode: updatedContact.postalCode,
          country: updatedContact.country,
          university: updatedContact.university,
          syncStatus: SyncStatus.pending,
          isDeleted: false,
          // Keep local edits protected from simulated DummyJSON GET responses
          // that do not persist server-side PUT updates.
          isLocalOnly: true,
          updatedAt: now.toUtc(),
        );

        await txn.update(
          AppDatabase.contactsTable,
          pendingContact.toDbMap(),
          where: 'id = ?',
          whereArgs: [updatedContact.id],
        );

        final existingOps = await txn.query(
          AppDatabase.syncQueueTable,
          where: 'contact_id = ?',
          whereArgs: [updatedContact.id],
          orderBy: 'id ASC',
        );

        SyncOperationModel? activeOp;
        final existingCreate = existingOps.where(
          (row) =>
              row['operation_type'] == SyncOperationType.create.storageValue,
        );
        final existingUpdate = existingOps.where(
          (row) =>
              row['operation_type'] == SyncOperationType.update.storageValue,
        );

        if (existingCreate.isNotEmpty) {
          // Conflict/ordering rule: Create -> Edit coalesces into Create.
          final target = existingCreate.first;
          final targetId = target['id'] as int;
          await txn.update(
            AppDatabase.syncQueueTable,
            {
              'payload_json': payloadJson,
              'status': SyncQueueStatus.pending.storageValue,
              'attempt_count': 0,
              'last_error': null,
              'next_retry_at': null,
              'updated_at': nowMs,
            },
            where: 'id = ?',
            whereArgs: [targetId],
          );
          activeOp = SyncOperationModel(
            id: targetId,
            contactId: updatedContact.id,
            type: SyncOperationType.create,
            payloadJson: payloadJson,
            status: SyncQueueStatus.pending,
            attemptCount: 0,
            createdAt: DateTime.fromMillisecondsSinceEpoch(
              target['created_at'] as int? ?? nowMs,
              isUtc: true,
            ),
            updatedAt: now.toUtc(),
          );
        } else if (existingUpdate.isNotEmpty) {
          // Edit -> Edit coalesces into a single Update with the newest payload.
          final target = existingUpdate.first;
          final targetId = target['id'] as int;
          await txn.update(
            AppDatabase.syncQueueTable,
            {
              'payload_json': payloadJson,
              'status': SyncQueueStatus.pending.storageValue,
              'attempt_count': 0,
              'last_error': null,
              'next_retry_at': null,
              'updated_at': nowMs,
            },
            where: 'id = ?',
            whereArgs: [targetId],
          );
          activeOp = SyncOperationModel(
            id: targetId,
            contactId: updatedContact.id,
            type: SyncOperationType.update,
            payloadJson: payloadJson,
            status: SyncQueueStatus.pending,
            attemptCount: 0,
            createdAt: DateTime.fromMillisecondsSinceEpoch(
              target['created_at'] as int? ?? nowMs,
              isUtc: true,
            ),
            updatedAt: now.toUtc(),
          );
        } else {
          final opId = await txn.insert(AppDatabase.syncQueueTable, {
            'contact_id': updatedContact.id,
            'operation_type': SyncOperationType.update.storageValue,
            'payload_json': payloadJson,
            'status': SyncQueueStatus.pending.storageValue,
            'attempt_count': 0,
            'last_error': null,
            'next_retry_at': null,
            'created_at': nowMs,
            'updated_at': nowMs,
          });
          activeOp = SyncOperationModel(
            id: opId,
            contactId: updatedContact.id,
            type: SyncOperationType.update,
            payloadJson: payloadJson,
            status: SyncQueueStatus.pending,
            attemptCount: 0,
            createdAt: now.toUtc(),
            updatedAt: now.toUtc(),
          );
        }

        return (contact: pendingContact, operation: activeOp);
      });

      _appDatabase.notifyContactsChanged();
      _appDatabase.notifySyncQueueChanged();
      return result;
    } catch (e) {
      throw CacheException('Failed to update contact locally.', cause: e);
    }
  }

  @override
  Future<({bool droppedUnsyncedCreate, SyncOperationModel? operation})>
  deleteLocalContactWithQueue({
    required int contactId,
    required String payloadJson,
    required DateTime now,
  }) async {
    try {
      final db = await _appDatabase.database;
      final nowMs = now.toUtc().millisecondsSinceEpoch;
      final result = await db.transaction((txn) async {
        final existingOps = await txn.query(
          AppDatabase.syncQueueTable,
          where: 'contact_id = ?',
          whereArgs: [contactId],
          orderBy: 'id ASC',
        );

        final hasUnsyncedCreate = existingOps.any(
          (row) =>
              row['operation_type'] == SyncOperationType.create.storageValue,
        );

        if (hasUnsyncedCreate) {
          // Conflict/ordering rule: Create -> Delete cancels out entirely.
          await txn.delete(
            AppDatabase.syncQueueTable,
            where: 'contact_id = ?',
            whereArgs: [contactId],
          );
          await txn.delete(
            AppDatabase.contactsTable,
            where: 'id = ?',
            whereArgs: [contactId],
          );
          return (droppedUnsyncedCreate: true, operation: null);
        }

        // Soft-delete immediately so UI removes the row optimistically.
        await txn.update(
          AppDatabase.contactsTable,
          {
            'is_deleted': 1,
            'sync_status': SyncStatus.pending.storageValue,
            'updated_at': nowMs,
          },
          where: 'id = ?',
          whereArgs: [contactId],
        );

        // Edit -> Delete rule: drop any pending/failed updates and keep a single delete.
        await txn.delete(
          AppDatabase.syncQueueTable,
          where: 'contact_id = ? AND operation_type = ?',
          whereArgs: [contactId, SyncOperationType.update.storageValue],
        );

        final existingDelete = existingOps.where(
          (row) =>
              row['operation_type'] == SyncOperationType.delete.storageValue,
        );

        SyncOperationModel op;
        if (existingDelete.isNotEmpty) {
          final target = existingDelete.first;
          final targetId = target['id'] as int;
          await txn.update(
            AppDatabase.syncQueueTable,
            {
              'payload_json': payloadJson,
              'status': SyncQueueStatus.pending.storageValue,
              'attempt_count': 0,
              'last_error': null,
              'next_retry_at': null,
              'updated_at': nowMs,
            },
            where: 'id = ?',
            whereArgs: [targetId],
          );
          op = SyncOperationModel(
            id: targetId,
            contactId: contactId,
            type: SyncOperationType.delete,
            payloadJson: payloadJson,
            status: SyncQueueStatus.pending,
            attemptCount: 0,
            createdAt: DateTime.fromMillisecondsSinceEpoch(
              target['created_at'] as int? ?? nowMs,
              isUtc: true,
            ),
            updatedAt: now.toUtc(),
          );
        } else {
          final opId = await txn.insert(AppDatabase.syncQueueTable, {
            'contact_id': contactId,
            'operation_type': SyncOperationType.delete.storageValue,
            'payload_json': payloadJson,
            'status': SyncQueueStatus.pending.storageValue,
            'attempt_count': 0,
            'last_error': null,
            'next_retry_at': null,
            'created_at': nowMs,
            'updated_at': nowMs,
          });
          op = SyncOperationModel(
            id: opId,
            contactId: contactId,
            type: SyncOperationType.delete,
            payloadJson: payloadJson,
            status: SyncQueueStatus.pending,
            attemptCount: 0,
            createdAt: now.toUtc(),
            updatedAt: now.toUtc(),
          );
        }

        return (droppedUnsyncedCreate: false, operation: op);
      });

      _appDatabase.notifyContactsChanged();
      _appDatabase.notifySyncQueueChanged();
      return result;
    } catch (e) {
      throw CacheException('Failed to delete contact locally.', cause: e);
    }
  }

  @override
  Future<List<SyncOperationModel>> getSyncOperations() async {
    try {
      final db = await _appDatabase.database;
      final rows = await db.query(
        AppDatabase.syncQueueTable,
        orderBy: 'created_at ASC, id ASC',
      );
      return rows.map(SyncOperationModel.fromDbMap).toList();
    } catch (e) {
      throw CacheException('Failed to read sync queue.', cause: e);
    }
  }

  @override
  Future<List<SyncOperationModel>> getReadySyncOperations(
    DateTime now, {
    bool force = false,
  }) async {
    try {
      final db = await _appDatabase.database;
      final nowMs = now.toUtc().millisecondsSinceEpoch;
      final rows = force
          ? await db.query(
              AppDatabase.syncQueueTable,
              orderBy: 'created_at ASC, id ASC',
            )
          : await db.query(
              AppDatabase.syncQueueTable,
              where: 'next_retry_at IS NULL OR next_retry_at <= ?',
              whereArgs: [nowMs],
              orderBy: 'created_at ASC, id ASC',
            );
      return rows.map(SyncOperationModel.fromDbMap).toList();
    } catch (e) {
      throw CacheException('Failed to query pending sync operations.', cause: e);
    }
  }

  @override
  Future<void> markCreateSynced({
    required int localContactId,
    required int operationId,
    required int remoteId,
    required DateTime now,
  }) async {
    try {
      final db = await _appDatabase.database;
      final nowMs = now.toUtc().millisecondsSinceEpoch;
      await db.transaction((txn) async {
        await txn.delete(
          AppDatabase.syncQueueTable,
          where: 'id = ?',
          whereArgs: [operationId],
        );
        final remaining = await txn.query(
          AppDatabase.syncQueueTable,
          columns: ['id'],
          where: 'contact_id = ?',
          whereArgs: [localContactId],
          limit: 1,
        );
        await txn.update(
          AppDatabase.contactsTable,
          {
            'remote_id': remoteId,
            if (remaining.isEmpty) 'sync_status': SyncStatus.synced.storageValue,
            'updated_at': nowMs,
          },
          where: 'id = ?',
          whereArgs: [localContactId],
        );
      });
      _appDatabase.notifyContactsChanged();
      _appDatabase.notifySyncQueueChanged();
    } catch (e) {
      throw CacheException('Failed to finalize synced create.', cause: e);
    }
  }

  @override
  Future<void> markUpdateSynced({
    required int localContactId,
    required int operationId,
    required DateTime now,
  }) async {
    try {
      final db = await _appDatabase.database;
      final nowMs = now.toUtc().millisecondsSinceEpoch;
      await db.transaction((txn) async {
        await txn.delete(
          AppDatabase.syncQueueTable,
          where: 'id = ?',
          whereArgs: [operationId],
        );
        final remaining = await txn.query(
          AppDatabase.syncQueueTable,
          columns: ['id'],
          where: 'contact_id = ?',
          whereArgs: [localContactId],
          limit: 1,
        );
        if (remaining.isEmpty) {
          await txn.update(
            AppDatabase.contactsTable,
            {
              'sync_status': SyncStatus.synced.storageValue,
              'updated_at': nowMs,
            },
            where: 'id = ?',
            whereArgs: [localContactId],
          );
        }
      });
      _appDatabase.notifyContactsChanged();
      _appDatabase.notifySyncQueueChanged();
    } catch (e) {
      throw CacheException('Failed to finalize synced update.', cause: e);
    }
  }

  @override
  Future<void> markDeleteSynced({
    required int localContactId,
    required int operationId,
    required DateTime now,
  }) async {
    try {
      final db = await _appDatabase.database;
      final nowMs = now.toUtc().millisecondsSinceEpoch;
      await db.transaction((txn) async {
        await txn.delete(
          AppDatabase.syncQueueTable,
          where: 'id = ?',
          whereArgs: [operationId],
        );
        // Keep a synced tombstone (`is_deleted = 1`) for remote contacts so
        // simulated DummyJSON deletes don't reappear on pull-to-refresh.
        await txn.update(
          AppDatabase.contactsTable,
          {
            'is_deleted': 1,
            'sync_status': SyncStatus.synced.storageValue,
            'updated_at': nowMs,
          },
          where: 'id = ?',
          whereArgs: [localContactId],
        );
      });
      _appDatabase.notifyContactsChanged();
      _appDatabase.notifySyncQueueChanged();
    } catch (e) {
      throw CacheException('Failed to finalize synced delete.', cause: e);
    }
  }

  @override
  Future<void> markOperationFailed({
    required int operationId,
    required int contactId,
    required int attemptCount,
    required String errorMessage,
    required DateTime nextRetryAt,
    required DateTime now,
  }) async {
    try {
      final db = await _appDatabase.database;
      final nowMs = now.toUtc().millisecondsSinceEpoch;
      await db.transaction((txn) async {
        await txn.update(
          AppDatabase.syncQueueTable,
          {
            'status': SyncQueueStatus.failed.storageValue,
            'attempt_count': attemptCount,
            'last_error': errorMessage,
            'next_retry_at': nextRetryAt.toUtc().millisecondsSinceEpoch,
            'updated_at': nowMs,
          },
          where: 'id = ?',
          whereArgs: [operationId],
        );
        await txn.update(
          AppDatabase.contactsTable,
          {
            'sync_status': SyncStatus.failed.storageValue,
            'updated_at': nowMs,
          },
          where: 'id = ?',
          whereArgs: [contactId],
        );
      });
      _appDatabase.notifyContactsChanged();
      _appDatabase.notifySyncQueueChanged();
    } catch (e) {
      throw CacheException('Failed to record sync failure.', cause: e);
    }
  }

  @override
  Future<void> resetFailedOperations(DateTime now) async {
    try {
      final db = await _appDatabase.database;
      final nowMs = now.toUtc().millisecondsSinceEpoch;
      await db.transaction((txn) async {
        final failedRows = await txn.query(
          AppDatabase.syncQueueTable,
          columns: ['contact_id'],
          where: 'status = ?',
          whereArgs: [SyncQueueStatus.failed.storageValue],
        );
        await txn.update(
          AppDatabase.syncQueueTable,
          {
            'status': SyncQueueStatus.pending.storageValue,
            'next_retry_at': null,
            'updated_at': nowMs,
          },
          where: 'status = ?',
          whereArgs: [SyncQueueStatus.failed.storageValue],
        );
        for (final row in failedRows) {
          final contactId = row['contact_id'] as int;
          await txn.update(
            AppDatabase.contactsTable,
            {
              'sync_status': SyncStatus.pending.storageValue,
              'updated_at': nowMs,
            },
            where: 'id = ?',
            whereArgs: [contactId],
          );
        }
      });
      _appDatabase.notifyContactsChanged();
      _appDatabase.notifySyncQueueChanged();
    } catch (e) {
      throw CacheException('Failed to reset failed sync operations.', cause: e);
    }
  }
}
