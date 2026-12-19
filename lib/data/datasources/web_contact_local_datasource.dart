import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/contact.dart';
import '../../domain/entities/sync_operation.dart';
import '../models/contact_model.dart';
import '../models/sync_operation_model.dart';
import 'contact_local_datasource.dart';

/// Web fallback implementation of [ContactLocalDataSource].
///
/// `sqflite` does not initialize a databaseFactory on Flutter Web without extra
/// WASM worker assets. Keeping the exact same interface lets Android/iOS use
/// SQLite while Chrome/Web runs immediately with full offline-first behavior.
class WebContactLocalDataSource implements ContactLocalDataSource {
  WebContactLocalDataSource(this._prefs) {
    _hydrate();
  }

  static const String _contactsKey = 'cm_web_contacts_v1';
  static const String _queueKey = 'cm_web_sync_queue_v1';
  static const String _nextOpIdKey = 'cm_web_next_op_id_v1';

  final SharedPreferences? _prefs;

  final Map<int, ContactModel> _contacts = {};
  final List<SyncOperationModel> _queue = [];
  int _nextOpId = 1;
  bool _hydrated = false;

  final StreamController<void> _contactsChanges =
      StreamController<void>.broadcast();
  final StreamController<void> _syncQueueChanges =
      StreamController<void>.broadcast();

  void _hydrate() {
    if (_hydrated) return;
    _hydrated = true;

    final rawContacts = _prefs?.getString(_contactsKey);
    if (rawContacts != null && rawContacts.isNotEmpty) {
      final decoded = jsonDecode(rawContacts);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            final model = ContactModel.fromDbMap(item);
            _contacts[model.id] = model;
          }
        }
      }
    }

    final rawQueue = _prefs?.getString(_queueKey);
    if (rawQueue != null && rawQueue.isNotEmpty) {
      final decoded = jsonDecode(rawQueue);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            _queue.add(SyncOperationModel.fromDbMap(item));
          }
        }
      }
    }

    _nextOpId = _prefs?.getInt(_nextOpIdKey) ?? (_queue.isEmpty
        ? 1
        : _queue.map((e) => e.id).reduce((a, b) => a > b ? a : b) + 1);
  }

  Future<void> _persistContacts() async {
    final encoded = jsonEncode(_contacts.values.map((c) => c.toDbMap()).toList());
    await _prefs?.setString(_contactsKey, encoded);
    if (!_contactsChanges.isClosed) {
      _contactsChanges.add(null);
    }
  }

  Future<void> _persistQueue() async {
    final encoded = jsonEncode(_queue.map(_opToMap).toList());
    await _prefs?.setString(_queueKey, encoded);
    await _prefs?.setInt(_nextOpIdKey, _nextOpId);
    if (!_syncQueueChanges.isClosed) {
      _syncQueueChanges.add(null);
    }
  }

  Map<String, Object?> _opToMap(SyncOperationModel op) {
    return {
      'id': op.id,
      'contact_id': op.contactId,
      'operation_type': op.type.storageValue,
      'payload_json': op.payloadJson,
      'status': op.status.storageValue,
      'attempt_count': op.attemptCount,
      'last_error': op.lastError,
      'next_retry_at': op.nextRetryAt?.toUtc().millisecondsSinceEpoch,
      'created_at': op.createdAt.toUtc().millisecondsSinceEpoch,
      'updated_at': op.updatedAt.toUtc().millisecondsSinceEpoch,
    };
  }

  @override
  Stream<List<ContactModel>> watchContacts({
    String query = '',
    ContactSortOption sort = ContactSortOption.defaultOrder,
  }) async* {
    yield await getContacts(query: query, sort: sort);
    await for (final _ in _contactsChanges.stream) {
      yield await getContacts(query: query, sort: sort);
    }
  }

  @override
  Stream<ContactModel?> watchContactById(int id) async* {
    yield await getContactById(id);
    await for (final _ in _contactsChanges.stream) {
      yield await getContactById(id);
    }
  }

  @override
  Stream<List<SyncOperationModel>> watchSyncOperations() async* {
    yield await getSyncOperations();
    await for (final _ in _syncQueueChanges.stream) {
      yield await getSyncOperations();
    }
  }

  @override
  Stream<SyncSummary> watchSyncSummary() async* {
    yield _buildSummary();
    await for (final _ in _syncQueueChanges.stream) {
      yield _buildSummary();
    }
  }

  SyncSummary _buildSummary() {
    var pending = 0;
    var failed = 0;
    for (final op in _queue) {
      if (op.status == SyncQueueStatus.failed) {
        failed++;
      } else {
        pending++;
      }
    }
    return SyncSummary(pendingCount: pending, failedCount: failed);
  }

  @override
  Future<List<ContactModel>> getContacts({
    String query = '',
    ContactSortOption sort = ContactSortOption.defaultOrder,
  }) async {
    final trimmed = query.trim().toLowerCase();
    final filtered = _contacts.values.where((c) {
      if (c.isDeleted) return false;
      if (trimmed.isEmpty) return true;
      final fullName = '${c.firstName} ${c.lastName}'.toLowerCase();
      return fullName.contains(trimmed) ||
          c.email.toLowerCase().contains(trimmed) ||
          c.phone.toLowerCase().contains(trimmed);
    }).toList();

    filtered.sort((a, b) {
      switch (sort) {
        case ContactSortOption.defaultOrder:
          final aNewLocal = a.id < 0 ? 0 : 1;
          final bNewLocal = b.id < 0 ? 0 : 1;
          final localCmp = aNewLocal.compareTo(bNewLocal);
          return localCmp != 0 ? localCmp : a.id.compareTo(b.id);
        case ContactSortOption.nameAsc:
          return '${a.firstName} ${a.lastName}'
              .toLowerCase()
              .compareTo('${b.firstName} ${b.lastName}'.toLowerCase());
        case ContactSortOption.nameDesc:
          return '${b.firstName} ${b.lastName}'
              .toLowerCase()
              .compareTo('${a.firstName} ${a.lastName}'.toLowerCase());
        case ContactSortOption.cityAsc:
          final aEmpty = a.city.trim().isEmpty ? 1 : 0;
          final bEmpty = b.city.trim().isEmpty ? 1 : 0;
          if (aEmpty != bEmpty) return aEmpty.compareTo(bEmpty);
          final cityCmp = a.city.toLowerCase().compareTo(b.city.toLowerCase());
          return cityCmp != 0
              ? cityCmp
              : '${a.firstName} ${a.lastName}'
                    .toLowerCase()
                    .compareTo('${b.firstName} ${b.lastName}'.toLowerCase());
      }
    });

    return filtered;
  }

  @override
  Future<ContactModel?> getContactById(int id) async {
    final contact = _contacts[id];
    if (contact == null || contact.isDeleted) return null;
    return contact;
  }

  @override
  Future<bool> hasCachedContacts() async {
    return _contacts.values.any((c) => !c.isDeleted);
  }

  @override
  Future<void> upsertRemoteContacts(List<ContactModel> remoteContacts) async {
    var changed = false;
    for (final remote in remoteContacts) {
      final existing = _contacts[remote.id];
      if (existing != null &&
          (existing.syncStatus != SyncStatus.synced ||
              existing.isDeleted ||
              existing.isLocalOnly)) {
        continue;
      }
      _contacts[remote.id] = remote;
      changed = true;
    }
    if (changed) {
      await _persistContacts();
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
    final minId = _contacts.keys.isEmpty
        ? 0
        : _contacts.keys.reduce((a, b) => a < b ? a : b);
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

    _contacts[tempLocalId] = contact;
    final op = SyncOperationModel(
      id: _nextOpId++,
      contactId: tempLocalId,
      type: SyncOperationType.create,
      payloadJson: payloadJson,
      status: SyncQueueStatus.pending,
      attemptCount: 0,
      createdAt: now.toUtc(),
      updatedAt: now.toUtc(),
    );
    _queue.add(op);

    await _persistContacts();
    await _persistQueue();
    return (contact: contact, operation: op);
  }

  @override
  Future<({ContactModel contact, SyncOperationModel? operation})>
  updateLocalContactWithQueue({
    required ContactModel updatedContact,
    required String payloadJson,
    required DateTime now,
  }) async {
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

    _contacts[pendingContact.id] = pendingContact;

    final existingCreateIndex = _queue.indexWhere(
      (o) =>
          o.contactId == pendingContact.id &&
          o.type == SyncOperationType.create,
    );
    final existingUpdateIndex = _queue.indexWhere(
      (o) =>
          o.contactId == pendingContact.id &&
          o.type == SyncOperationType.update,
    );

    SyncOperationModel op;
    if (existingCreateIndex != -1) {
      final old = _queue[existingCreateIndex];
      op = SyncOperationModel(
        id: old.id,
        contactId: old.contactId,
        type: SyncOperationType.create,
        payloadJson: payloadJson,
        status: SyncQueueStatus.pending,
        attemptCount: 0,
        createdAt: old.createdAt,
        updatedAt: now.toUtc(),
      );
      _queue[existingCreateIndex] = op;
    } else if (existingUpdateIndex != -1) {
      final old = _queue[existingUpdateIndex];
      op = SyncOperationModel(
        id: old.id,
        contactId: old.contactId,
        type: SyncOperationType.update,
        payloadJson: payloadJson,
        status: SyncQueueStatus.pending,
        attemptCount: 0,
        createdAt: old.createdAt,
        updatedAt: now.toUtc(),
      );
      _queue[existingUpdateIndex] = op;
    } else {
      op = SyncOperationModel(
        id: _nextOpId++,
        contactId: pendingContact.id,
        type: SyncOperationType.update,
        payloadJson: payloadJson,
        status: SyncQueueStatus.pending,
        attemptCount: 0,
        createdAt: now.toUtc(),
        updatedAt: now.toUtc(),
      );
      _queue.add(op);
    }

    await _persistContacts();
    await _persistQueue();
    return (contact: pendingContact, operation: op);
  }

  @override
  Future<({bool droppedUnsyncedCreate, SyncOperationModel? operation})>
  deleteLocalContactWithQueue({
    required int contactId,
    required String payloadJson,
    required DateTime now,
  }) async {
    final hasCreate = _queue.any(
      (o) => o.contactId == contactId && o.type == SyncOperationType.create,
    );

    if (hasCreate) {
      _queue.removeWhere((o) => o.contactId == contactId);
      _contacts.remove(contactId);
      await _persistContacts();
      await _persistQueue();
      return (droppedUnsyncedCreate: true, operation: null);
    }

    final existing = _contacts[contactId];
    if (existing != null) {
      _contacts[contactId] = ContactModel(
        id: existing.id,
        remoteId: existing.remoteId,
        firstName: existing.firstName,
        lastName: existing.lastName,
        email: existing.email,
        phone: existing.phone,
        imageUrl: existing.imageUrl,
        username: existing.username,
        age: existing.age,
        gender: existing.gender,
        birthDate: existing.birthDate,
        companyName: existing.companyName,
        companyTitle: existing.companyTitle,
        department: existing.department,
        street: existing.street,
        city: existing.city,
        state: existing.state,
        postalCode: existing.postalCode,
        country: existing.country,
        university: existing.university,
        syncStatus: SyncStatus.pending,
        isDeleted: true,
        isLocalOnly: existing.isLocalOnly,
        updatedAt: now.toUtc(),
      );
    }

    _queue.removeWhere(
      (o) => o.contactId == contactId && o.type == SyncOperationType.update,
    );

    final existingDeleteIdx = _queue.indexWhere(
      (o) => o.contactId == contactId && o.type == SyncOperationType.delete,
    );

    SyncOperationModel op;
    if (existingDeleteIdx != -1) {
      final old = _queue[existingDeleteIdx];
      op = SyncOperationModel(
        id: old.id,
        contactId: contactId,
        type: SyncOperationType.delete,
        payloadJson: payloadJson,
        status: SyncQueueStatus.pending,
        attemptCount: 0,
        createdAt: old.createdAt,
        updatedAt: now.toUtc(),
      );
      _queue[existingDeleteIdx] = op;
    } else {
      op = SyncOperationModel(
        id: _nextOpId++,
        contactId: contactId,
        type: SyncOperationType.delete,
        payloadJson: payloadJson,
        status: SyncQueueStatus.pending,
        attemptCount: 0,
        createdAt: now.toUtc(),
        updatedAt: now.toUtc(),
      );
      _queue.add(op);
    }

    await _persistContacts();
    await _persistQueue();
    return (droppedUnsyncedCreate: false, operation: op);
  }

  @override
  Future<List<SyncOperationModel>> getSyncOperations() async {
    return List.unmodifiable(_queue);
  }

  @override
  Future<List<SyncOperationModel>> getReadySyncOperations(
    DateTime now, {
    bool force = false,
  }) async {
    if (force) return List.unmodifiable(_queue);
    final utcNow = now.toUtc();
    return _queue
        .where((o) => o.nextRetryAt == null || !o.nextRetryAt!.isAfter(utcNow))
        .toList();
  }

  @override
  Future<void> markCreateSynced({
    required int localContactId,
    required int operationId,
    required int remoteId,
    required DateTime now,
  }) async {
    _queue.removeWhere((o) => o.id == operationId);
    final hasMore = _queue.any((o) => o.contactId == localContactId);
    final existing = _contacts[localContactId];
    if (existing != null) {
      _contacts[localContactId] = ContactModel(
        id: existing.id,
        remoteId: remoteId,
        firstName: existing.firstName,
        lastName: existing.lastName,
        email: existing.email,
        phone: existing.phone,
        imageUrl: existing.imageUrl,
        username: existing.username,
        age: existing.age,
        gender: existing.gender,
        birthDate: existing.birthDate,
        companyName: existing.companyName,
        companyTitle: existing.companyTitle,
        department: existing.department,
        street: existing.street,
        city: existing.city,
        state: existing.state,
        postalCode: existing.postalCode,
        country: existing.country,
        university: existing.university,
        syncStatus: hasMore ? existing.syncStatus : SyncStatus.synced,
        isDeleted: existing.isDeleted,
        isLocalOnly: existing.isLocalOnly,
        updatedAt: now.toUtc(),
      );
    }
    await _persistContacts();
    await _persistQueue();
  }

  @override
  Future<void> markUpdateSynced({
    required int localContactId,
    required int operationId,
    required DateTime now,
  }) async {
    _queue.removeWhere((o) => o.id == operationId);
    final hasMore = _queue.any((o) => o.contactId == localContactId);
    final existing = _contacts[localContactId];
    if (existing != null && !hasMore) {
      _contacts[localContactId] = _copyStatus(
        existing,
        syncStatus: SyncStatus.synced,
        updatedAt: now.toUtc(),
      );
    }
    await _persistContacts();
    await _persistQueue();
  }

  @override
  Future<void> markDeleteSynced({
    required int localContactId,
    required int operationId,
    required DateTime now,
  }) async {
    _queue.removeWhere((o) => o.id == operationId);
    final existing = _contacts[localContactId];
    if (existing != null) {
      _contacts[localContactId] = _copyStatus(
        existing,
        syncStatus: SyncStatus.synced,
        isDeleted: true,
        updatedAt: now.toUtc(),
      );
    }
    await _persistContacts();
    await _persistQueue();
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
    final idx = _queue.indexWhere((o) => o.id == operationId);
    if (idx != -1) {
      final old = _queue[idx];
      _queue[idx] = SyncOperationModel(
        id: old.id,
        contactId: old.contactId,
        type: old.type,
        payloadJson: old.payloadJson,
        status: SyncQueueStatus.failed,
        attemptCount: attemptCount,
        lastError: errorMessage,
        nextRetryAt: nextRetryAt.toUtc(),
        createdAt: old.createdAt,
        updatedAt: now.toUtc(),
      );
    }
    final existing = _contacts[contactId];
    if (existing != null) {
      _contacts[contactId] = _copyStatus(
        existing,
        syncStatus: SyncStatus.failed,
        updatedAt: now.toUtc(),
      );
    }
    await _persistContacts();
    await _persistQueue();
  }

  @override
  Future<void> resetFailedOperations(DateTime now) async {
    for (var i = 0; i < _queue.length; i++) {
      final op = _queue[i];
      if (op.status == SyncQueueStatus.failed) {
        _queue[i] = SyncOperationModel(
          id: op.id,
          contactId: op.contactId,
          type: op.type,
          payloadJson: op.payloadJson,
          status: SyncQueueStatus.pending,
          attemptCount: op.attemptCount,
          lastError: op.lastError,
          nextRetryAt: null,
          createdAt: op.createdAt,
          updatedAt: now.toUtc(),
        );
        final contact = _contacts[op.contactId];
        if (contact != null) {
          _contacts[op.contactId] = _copyStatus(
            contact,
            syncStatus: SyncStatus.pending,
            updatedAt: now.toUtc(),
          );
        }
      }
    }
    await _persistContacts();
    await _persistQueue();
  }

  ContactModel _copyStatus(
    ContactModel existing, {
    required SyncStatus syncStatus,
    bool? isDeleted,
    required DateTime updatedAt,
  }) {
    return ContactModel(
      id: existing.id,
      remoteId: existing.remoteId,
      firstName: existing.firstName,
      lastName: existing.lastName,
      email: existing.email,
      phone: existing.phone,
      imageUrl: existing.imageUrl,
      username: existing.username,
      age: existing.age,
      gender: existing.gender,
      birthDate: existing.birthDate,
      companyName: existing.companyName,
      companyTitle: existing.companyTitle,
      department: existing.department,
      street: existing.street,
      city: existing.city,
      state: existing.state,
      postalCode: existing.postalCode,
      country: existing.country,
      university: existing.university,
      syncStatus: syncStatus,
      isDeleted: isDeleted ?? existing.isDeleted,
      isLocalOnly: existing.isLocalOnly,
      updatedAt: updatedAt,
    );
  }

  Future<void> dispose() async {
    await _contactsChanges.close();
    await _syncQueueChanges.close();
  }
}
