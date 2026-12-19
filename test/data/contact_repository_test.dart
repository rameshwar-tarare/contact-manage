import 'dart:async';

import 'package:contactmanager/core/error/app_exception.dart';
import 'package:contactmanager/core/error/failure.dart';
import 'package:contactmanager/core/network/connectivity_service.dart';
import 'package:contactmanager/data/datasources/app_database.dart';
import 'package:contactmanager/data/datasources/contact_local_datasource.dart';
import 'package:contactmanager/data/datasources/contact_remote_datasource.dart';
import 'package:contactmanager/data/models/contact_model.dart';
import 'package:contactmanager/data/repositories/contact_repository_impl.dart';
import 'package:contactmanager/domain/entities/contact.dart';
import 'package:contactmanager/domain/entities/contact_results.dart';
import 'package:contactmanager/domain/entities/sync_operation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class MockContactRemoteDataSource extends Mock
    implements ContactRemoteDataSource {}

class FakeConnectivityService implements ConnectivityService {
  FakeConnectivityService({bool initialOnline = true})
    : _online = initialOnline;

  bool _online;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();

  void setOnline(bool value) {
    _online = value;
    _controller.add(value);
  }

  @override
  Future<bool> get isConnected async => _online;

  @override
  Stream<bool> get onConnectivityChanged => _controller.stream;

  void dispose() => _controller.close();
}

ContactModel _remoteContact(
  int id, {
  String firstName = 'Alice',
  String lastName = 'Smith',
  String email = 'alice@example.com',
  String phone = '+1 555-010-1000',
  String city = 'Austin',
}) {
  return ContactModel(
    id: id,
    remoteId: id,
    firstName: firstName,
    lastName: lastName,
    email: email,
    phone: phone,
    city: city,
    updatedAt: DateTime.utc(2026, 1, 1),
  );
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  late AppDatabase appDb;
  late SqfliteContactLocalDataSource localDs;
  late MockContactRemoteDataSource remoteDs;
  late FakeConnectivityService connectivity;
  late DateTime currentTime;
  late ContactRepositoryImpl repository;

  setUp(() {
    currentTime = DateTime.utc(2026, 1, 1, 12, 0, 0);
    appDb = AppDatabase(
      databaseFactoryOverride: databaseFactoryFfi,
      databasePathOverride: inMemoryDatabasePath,
    );
    localDs = SqfliteContactLocalDataSource(appDb);
    remoteDs = MockContactRemoteDataSource();
    connectivity = FakeConnectivityService(initialOnline: true);
    repository = ContactRepositoryImpl(
      localDataSource: localDs,
      remoteDataSource: remoteDs,
      connectivityService: connectivity,
      clock: () => currentTime,
      baseBackoff: const Duration(seconds: 2),
      maxBackoff: const Duration(seconds: 16),
    );
  });

  tearDown(() async {
    connectivity.dispose();
    await appDb.close();
  });

  group('Fetching, caching & pagination', () {
    test('refreshContacts fetches remote page 1 and persists locally', () async {
      when(
        () => remoteDs.fetchUsers(limit: 2, skip: 0),
      ).thenAnswer(
        (_) async => RemoteUsersPage(
          users: [
            _remoteContact(1, firstName: 'Emily', city: 'Phoenix'),
            _remoteContact(2, firstName: 'Michael', city: 'Houston'),
          ],
          total: 4,
          skip: 0,
          limit: 2,
        ),
      );

      final result = await repository.refreshContacts(limit: 2);
      expect(result.isSuccess, isTrue);
      expect(result.hasMore, isTrue);
      expect(result.fetchedCount, 2);

      final cached = await repository.watchContacts().first;
      expect(cached.length, 2);
      expect(cached.first.firstName, 'Emily');
    });

    test('offline first run returns NetworkFailure without throwing', () async {
      connectivity.setOnline(false);

      final result = await repository.refreshContacts();
      expect(result.isSuccess, isFalse);
      expect(result.isFromCache, isTrue);
      expect(result.failure, isA<NetworkFailure>());
      expect(await repository.hasCachedContacts(), isFalse);
      verifyNever(
        () => remoteDs.fetchUsers(
          limit: any(named: 'limit'),
          skip: any(named: 'skip'),
        ),
      );
    });

    test('mid-pagination error preserves already-cached contacts', () async {
      await localDs.upsertRemoteContacts([
        _remoteContact(1, firstName: 'Emily'),
        _remoteContact(2, firstName: 'Michael'),
      ]);

      when(
        () => remoteDs.fetchUsers(limit: 2, skip: 2),
      ).thenThrow(const NetworkException('Connection lost mid-page'));

      final next = await repository.fetchNextPage(skip: 2, limit: 2);
      expect(next.isSuccess, isFalse);
      expect(next.isFromCache, isTrue);

      final cached = await repository.watchContacts().first;
      expect(cached.length, 2);
    });

    test('offline search and sorting operate directly on local DB', () async {
      await localDs.upsertRemoteContacts([
        _remoteContact(
          1,
          firstName: 'Zoe',
          email: 'zoe@alpha.com',
          city: 'Miami',
        ),
        _remoteContact(
          2,
          firstName: 'Aaron',
          email: 'aaron@beta.com',
          city: 'Austin',
        ),
        _remoteContact(
          3,
          firstName: 'Mia',
          email: 'mia@alpha.com',
          city: '',
        ),
      ]);
      connectivity.setOnline(false);

      final searched = await repository.watchContacts(query: 'alpha.com').first;
      expect(searched.map((c) => c.firstName), ['Zoe', 'Mia']);

      final sortedByName = await repository
          .watchContacts(sort: ContactSortOption.nameAsc)
          .first;
      expect(sortedByName.map((c) => c.firstName), ['Aaron', 'Mia', 'Zoe']);

      final sortedByCity = await repository
          .watchContacts(sort: ContactSortOption.cityAsc)
          .first;
      expect(sortedByCity.map((c) => c.firstName), ['Aaron', 'Zoe', 'Mia']);
    });
  });

  group('Offline mutations & conflict/ordering coalescing', () {
    test(
      'two offline creates synced later keep distinct local PKs even if DummyJSON returns same remote id',
      () async {
        connectivity.setOnline(false);

        final first = await repository.createContact(
          const ContactInput(
            fullName: 'First Offline',
            email: 'first@example.com',
            phone: '+1 555-000-0001',
          ),
        );
        final second = await repository.createContact(
          const ContactInput(
            fullName: 'Second Offline',
            email: 'second@example.com',
            phone: '+1 555-000-0002',
          ),
        );

        expect(first.contact!.id, -1);
        expect(second.contact!.id, -2);
        expect(first.queuedOffline, isTrue);
        expect(second.queuedOffline, isTrue);

        // DummyJSON always returns simulated id 209 for POST /users/add.
        when(() => remoteDs.createUser(any())).thenAnswer(
          (_) async => _remoteContact(209, firstName: 'Simulated'),
        );

        connectivity.setOnline(true);
        final flush = await repository.processSyncQueue();
        expect(flush.succeeded, 2);
        expect(flush.failed, 0);
        expect(flush.remaining, 0);

        final contacts = await repository.watchContacts().first;
        expect(contacts.length, 2);
        expect(contacts.every((c) => c.syncStatus == SyncStatus.synced), isTrue);
        expect(contacts.every((c) => c.remoteId == 209), isTrue);
      },
    );

    test(
      'create offline then edit offline coalesces into a single create op',
      () async {
        connectivity.setOnline(false);

        final created = await repository.createContact(
          const ContactInput(
            fullName: 'Draft Name',
            email: 'draft@example.com',
            phone: '+1 555-111-1111',
          ),
        );
        final localId = created.contact!.id;

        final edited = await repository.updateContact(
          localId,
          const ContactInput(
            fullName: 'Final Name',
            email: 'final@example.com',
            phone: '+1 555-222-2222',
          ),
        );

        expect(edited.contact!.fullName, 'Final Name');
        final queue = await localDs.getSyncOperations();
        expect(queue.length, 1);
        expect(queue.first.type, SyncOperationType.create);
        expect(queue.first.payloadJson, contains('Final'));

        when(() => remoteDs.createUser(any())).thenAnswer(
          (_) async => _remoteContact(209, firstName: 'Final', lastName: 'Name'),
        );

        connectivity.setOnline(true);
        final flush = await repository.processSyncQueue();
        expect(flush.succeeded, 1);
        verify(() => remoteDs.createUser(any())).called(1);
        verifyNever(() => remoteDs.updateUser(any(), any()));
      },
    );

    test(
      'create offline then delete offline cancels out with zero remote calls',
      () async {
        connectivity.setOnline(false);

        final created = await repository.createContact(
          const ContactInput(
            fullName: 'Temp Contact',
            email: 'temp@example.com',
            phone: '+1 555-333-3333',
          ),
        );

        final deleted = await repository.deleteContact(created.contact!.id);
        expect(deleted.queuedOffline, isFalse);

        final contacts = await repository.watchContacts().first;
        final queue = await localDs.getSyncOperations();
        expect(contacts, isEmpty);
        expect(queue, isEmpty);

        connectivity.setOnline(true);
        final flush = await repository.processSyncQueue();
        expect(flush.succeeded, 0);
        expect(flush.remaining, 0);
        verifyNever(() => remoteDs.createUser(any()));
        verifyNever(() => remoteDs.deleteUser(any()));
      },
    );

    test(
      'edit offline then delete offline replaces update with delete and keeps tombstone on refresh',
      () async {
        await localDs.upsertRemoteContacts([
          _remoteContact(10, firstName: 'Original', lastName: 'User'),
        ]);
        connectivity.setOnline(false);

        await repository.updateContact(
          10,
          const ContactInput(
            fullName: 'Edited User',
            email: 'edited@example.com',
            phone: '+1 555-444-4444',
          ),
        );
        await repository.deleteContact(10);

        final contactsAfterDelete = await repository.watchContacts().first;
        expect(contactsAfterDelete, isEmpty);

        final queue = await localDs.getSyncOperations();
        expect(queue.length, 1);
        expect(queue.first.type, SyncOperationType.delete);

        when(() => remoteDs.deleteUser(10)).thenAnswer((_) async {});
        when(
          () => remoteDs.fetchUsers(limit: 20, skip: 0),
        ).thenAnswer(
          (_) async => RemoteUsersPage(
            users: [_remoteContact(10, firstName: 'Original', lastName: 'User')],
            total: 1,
            skip: 0,
            limit: 20,
          ),
        );

        connectivity.setOnline(true);
        final flush = await repository.processSyncQueue();
        expect(flush.succeeded, 1);
        verify(() => remoteDs.deleteUser(10)).called(1);
        verifyNever(() => remoteDs.updateUser(any(), any()));

        // Pull-to-refresh must NOT resurrect the deleted remote tombstone.
        await repository.refreshContacts(limit: 20);
        expect(await repository.watchContacts().first, isEmpty);
      },
    );

    test(
      'pull-to-refresh does not overwrite pending local edits',
      () async {
        await localDs.upsertRemoteContacts([
          _remoteContact(5, firstName: 'ServerName', lastName: 'One'),
        ]);
        connectivity.setOnline(false);

        await repository.updateContact(
          5,
          const ContactInput(
            fullName: 'LocalDirty Name',
            email: 'dirty@example.com',
            phone: '+1 555-999-0000',
          ),
        );

        connectivity.setOnline(true);
        when(
          () => remoteDs.fetchUsers(limit: 20, skip: 0),
        ).thenAnswer(
          (_) async => RemoteUsersPage(
            users: [_remoteContact(5, firstName: 'ServerName', lastName: 'One')],
            total: 1,
            skip: 0,
            limit: 20,
          ),
        );

        await repository.refreshContacts(limit: 20);
        final stored = await repository.getLocalContactById(5);
        expect(stored!.fullName, 'LocalDirty Name');
        expect(stored.syncStatus, SyncStatus.pending);
      },
    );

    test(
      'synced local edit is NOT reverted by refreshContactDetail or pull-to-refresh',
      () async {
        await localDs.upsertRemoteContacts([
          _remoteContact(
            1,
            firstName: 'Emily',
            lastName: 'Johnson',
            email: 'emily@example.com',
            phone: '+1 555-000-0001',
          ),
        ]);

        when(
          () => remoteDs.updateUser(1, any()),
        ).thenAnswer(
          (_) async => _remoteContact(1, firstName: 'Emily', lastName: 'Updated'),
        );
        when(
          () => remoteDs.fetchUserById(1),
        ).thenAnswer(
          (_) async => _remoteContact(1, firstName: 'Emily', lastName: 'Johnson'),
        );
        when(
          () => remoteDs.fetchUsers(limit: 20, skip: 0),
        ).thenAnswer(
          (_) async => RemoteUsersPage(
            users: [_remoteContact(1, firstName: 'Emily', lastName: 'Johnson')],
            total: 1,
            skip: 0,
            limit: 20,
          ),
        );

        final updated = await repository.updateContact(
          1,
          const ContactInput(
            fullName: 'Emily Updated',
            email: 'emily.updated@example.com',
            phone: '+1 555-999-9999',
          ),
        );
        expect(updated.queuedOffline, isFalse);
        expect(updated.contact!.syncStatus, SyncStatus.synced);
        expect(updated.contact!.fullName, 'Emily Updated');

        // Reopening detail screen and refreshing list must keep Emily Updated.
        await repository.refreshContactDetail(1);
        await repository.refreshContacts(limit: 20);

        final afterRefresh = await repository.getLocalContactById(1);
        expect(afterRefresh!.fullName, 'Emily Updated');
        expect(afterRefresh.email, 'emily.updated@example.com');
        verifyNever(() => remoteDs.fetchUserById(1));
      },
    );
  });

  group('Exponential backoff & failure paths', () {
    test('failed sync schedules exponential backoff and retryFailedSync succeeds', () async {
      connectivity.setOnline(false);
      final created = await repository.createContact(
        const ContactInput(
          fullName: 'Retry Me',
          email: 'retry@example.com',
          phone: '+1 555-777-8888',
        ),
      );

      when(() => remoteDs.createUser(any())).thenThrow(
        const ServerException('Temporary outage', statusCode: 503),
      );

      connectivity.setOnline(true);

      // Attempt 1 -> fails with 2s backoff.
      final flush1 = await repository.processSyncQueue();
      expect(flush1.failed, 1);
      expect(flush1.nextRetryDelay, const Duration(seconds: 2));

      var contact = await repository.getLocalContactById(created.contact!.id);
      expect(contact!.syncStatus, SyncStatus.failed);

      // Calling immediately before backoff elapses skips the item.
      final flushSkipped = await repository.processSyncQueue();
      expect(flushSkipped.succeeded, 0);
      expect(flushSkipped.failed, 0);
      expect(flushSkipped.remaining, 1);

      // Advance clock by 2s -> Attempt 2 fails with 4s backoff.
      currentTime = currentTime.add(const Duration(seconds: 2));
      final flush2 = await repository.processSyncQueue();
      expect(flush2.failed, 1);
      expect(flush2.nextRetryDelay, const Duration(seconds: 4));

      // Backoff cap verification (attempt 10 -> capped at maxBackoff 16s).
      expect(
        repository.computeBackoffDelay(10),
        const Duration(seconds: 16),
      );

      // Server recovers -> manual retryFailedSync succeeds immediately.
      when(() => remoteDs.createUser(any())).thenAnswer(
        (_) async => _remoteContact(209, firstName: 'Retry', lastName: 'Me'),
      );
      final recovered = await repository.retryFailedSync();
      expect(recovered.succeeded, 1);
      expect(recovered.remaining, 0);

      contact = await repository.getLocalContactById(created.contact!.id);
      expect(contact!.syncStatus, SyncStatus.synced);
    });

    test('connection dropping mid-sync pauses cleanly keeping remaining items', () async {
      connectivity.setOnline(false);
      await repository.createContact(
        const ContactInput(
          fullName: 'First Item',
          email: 'one@example.com',
          phone: '+1 555-100-0001',
        ),
      );
      await repository.createContact(
        const ContactInput(
          fullName: 'Second Item',
          email: 'two@example.com',
          phone: '+1 555-100-0002',
        ),
      );

      when(() => remoteDs.createUser(any())).thenAnswer((_) async {
        // Drop connectivity right after first request completes.
        connectivity.setOnline(false);
        return _remoteContact(209);
      });

      connectivity.setOnline(true);
      final flush = await repository.processSyncQueue();
      expect(flush.succeeded, 1);
      expect(flush.remaining, 1);
      verify(() => remoteDs.createUser(any())).called(1);
    });

    test('online delete failure stays soft-deleted locally and retries cleanly', () async {
      await localDs.upsertRemoteContacts([
        _remoteContact(12, firstName: 'Delete', lastName: 'Later'),
      ]);
      when(
        () => remoteDs.deleteUser(12),
      ).thenThrow(const ServerException('Server down', statusCode: 500));

      final result = await repository.deleteContact(12);
      expect(result.queuedOffline, isTrue);
      expect(await repository.watchContacts().first, isEmpty);

      final failedOps = await localDs.getSyncOperations();
      expect(failedOps.length, 1);
      expect(failedOps.first.type, SyncOperationType.delete);
      expect(failedOps.first.status, SyncQueueStatus.failed);

      when(() => remoteDs.deleteUser(12)).thenAnswer((_) async {});
      final retried = await repository.retryFailedSync();
      expect(retried.succeeded, 1);
      expect(retried.remaining, 0);
      expect(await repository.watchContacts().first, isEmpty);
    });

    test(
      'creating online then editing or deleting local contact avoids DummyJSON 209 404 failure',
      () async {
        when(() => remoteDs.createUser(any())).thenAnswer(
          (_) async => _remoteContact(209, firstName: 'Ramesh', lastName: 'User'),
        );
        // Simulate DummyJSON returning 404 if PUT/DELETE /users/209 were called.
        when(() => remoteDs.updateUser(209, any())).thenThrow(
          const ServerException("User with id '209' not found", statusCode: 404),
        );
        when(() => remoteDs.deleteUser(209)).thenThrow(
          const ServerException("User with id '209' not found", statusCode: 404),
        );

        final created = await repository.createContact(
          const ContactInput(
            fullName: 'Ramesh User',
            email: 'ramesh@example.com',
            phone: '+91 9876543210',
          ),
        );
        expect(created.queuedOffline, isFalse);
        expect(created.contact!.id, -1);
        expect(created.contact!.remoteId, 209);

        final edited = await repository.updateContact(
          created.contact!.id,
          const ContactInput(
            fullName: 'Ramesh Edited',
            email: 'ramesh@example.com',
            phone: '+91 9876543210',
          ),
        );
        expect(edited.queuedOffline, isFalse);
        expect(edited.contact!.syncStatus, SyncStatus.synced);

        final deleted = await repository.deleteContact(created.contact!.id);
        expect(deleted.queuedOffline, isFalse);
        expect(await repository.watchContacts().first, isEmpty);
        expect(await localDs.getSyncOperations(), isEmpty);

        verifyNever(() => remoteDs.updateUser(209, any()));
        verifyNever(() => remoteDs.deleteUser(209));
      },
    );

    test(
      'delete returning 404 on a remote contact is treated as idempotent success',
      () async {
        await localDs.upsertRemoteContacts([
          _remoteContact(15, firstName: 'Already', lastName: 'Gone'),
        ]);
        when(() => remoteDs.deleteUser(15)).thenThrow(
          const ServerException('Not found', statusCode: 404),
        );

        final result = await repository.deleteContact(15);
        expect(result.queuedOffline, isFalse);
        expect(await repository.watchContacts().first, isEmpty);
        expect(await localDs.getSyncOperations(), isEmpty);
      },
    );
  });
}
