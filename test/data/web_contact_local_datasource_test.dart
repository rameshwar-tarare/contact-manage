import 'package:contactmanager/data/datasources/web_contact_local_datasource.dart';
import 'package:contactmanager/data/models/contact_model.dart';
import 'package:contactmanager/domain/entities/contact.dart';
import 'package:contactmanager/domain/entities/sync_operation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late WebContactLocalDataSource ds;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    ds = WebContactLocalDataSource(prefs);
  });

  tearDown(() async {
    await ds.dispose();
  });

  test('supports create -> edit coalescing and create -> delete cancel on Web', () async {
    final now = DateTime.utc(2026, 1, 1);
    final created = await ds.createLocalContactWithQueue(
      contactTemplate: ContactModel(
        id: 0,
        firstName: 'Web',
        lastName: 'User',
        email: 'web@example.com',
        phone: '+1 555-000-1111',
        updatedAt: now,
      ),
      payloadJson: '{"firstName":"Web"}',
      now: now,
    );

    expect(created.contact.id, -1);
    expect(created.operation.type, SyncOperationType.create);

    await ds.updateLocalContactWithQueue(
      updatedContact: ContactModel.fromEntity(
        created.contact.toEntity().copyWith(firstName: 'EditedWeb'),
      ),
      payloadJson: '{"firstName":"EditedWeb"}',
      now: now,
    );

    var queue = await ds.getSyncOperations();
    expect(queue.length, 1);
    expect(queue.first.type, SyncOperationType.create);
    expect(queue.first.payloadJson, contains('EditedWeb'));

    final deleted = await ds.deleteLocalContactWithQueue(
      contactId: created.contact.id,
      payloadJson: '{}',
      now: now,
    );
    expect(deleted.droppedUnsyncedCreate, isTrue);
    expect(await ds.getSyncOperations(), isEmpty);
    expect(await ds.getContacts(), isEmpty);
  });

  test('preserves pending local edits on remote upsert', () async {
    final now = DateTime.utc(2026, 1, 1);
    final remote = ContactModel(
      id: 1,
      remoteId: 1,
      firstName: 'Original',
      email: 'a@example.com',
      phone: '+1 555-123-4567',
      updatedAt: now,
    );
    await ds.upsertRemoteContacts([remote]);

    await ds.updateLocalContactWithQueue(
      updatedContact: ContactModel.fromEntity(
        remote.toEntity().copyWith(firstName: 'Dirty'),
      ),
      payloadJson: '{"firstName":"Dirty"}',
      now: now,
    );

    await ds.upsertRemoteContacts([remote]);
    final stored = await ds.getContactById(1);
    expect(stored!.firstName, 'Dirty');
    expect(stored.syncStatus, SyncStatus.pending);
  });

  test('preserves edited remote contact even after marking update synced', () async {
    final now = DateTime.utc(2026, 1, 1);
    final remote = ContactModel(
      id: 1,
      remoteId: 1,
      firstName: 'Emily',
      lastName: 'Johnson',
      email: 'emily@example.com',
      phone: '+1 555-123-4567',
      updatedAt: now,
    );
    await ds.upsertRemoteContacts([remote]);

    final edit = await ds.updateLocalContactWithQueue(
      updatedContact: ContactModel.fromEntity(
        remote.toEntity().copyWith(firstName: 'EmilyEdited'),
      ),
      payloadJson: '{"firstName":"EmilyEdited"}',
      now: now,
    );
    await ds.markUpdateSynced(
      localContactId: 1,
      operationId: edit.operation!.id,
      now: now,
    );

    // DummyJSON still returns old name on subsequent GET.
    await ds.upsertRemoteContactDetail(remote);
    final stored = await ds.getContactById(1);
    expect(stored!.firstName, 'EmilyEdited');
    expect(stored.syncStatus, SyncStatus.synced);
    expect(stored.isLocalOnly, isTrue);
  });
}
