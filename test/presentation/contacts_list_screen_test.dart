import 'dart:async';

import 'package:contactmanager/core/error/failure.dart';
import 'package:contactmanager/core/network/connectivity_service.dart';
import 'package:contactmanager/domain/entities/contact.dart';
import 'package:contactmanager/domain/entities/contact_results.dart';
import 'package:contactmanager/domain/entities/sync_operation.dart';
import 'package:contactmanager/domain/repositories/contact_repository.dart';
import 'package:contactmanager/presentation/providers/di_providers.dart';
import 'package:contactmanager/presentation/screens/contacts_list_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockContactRepository extends Mock implements ContactRepository {}

class FakeConnectivity implements ConnectivityService {
  FakeConnectivity(this.online);

  bool online;

  @override
  Future<bool> get isConnected async => online;

  @override
  Stream<bool> get onConnectivityChanged => const Stream.empty();
}

void main() {
  setUpAll(() {
    registerFallbackValue(ContactSortOption.defaultOrder);
  });

  late MockContactRepository repo;

  setUp(() {
    repo = MockContactRepository();
    when(
      () => repo.watchSyncSummary(),
    ).thenAnswer((_) => Stream.value(const SyncSummary()));
    when(
      () => repo.processSyncQueue(force: any(named: 'force')),
    ).thenAnswer((_) async => const SyncFlushResult());
  });

  Widget buildSubject({required bool online}) {
    return ProviderScope(
      overrides: [
        contactRepositoryProvider.overrideWithValue(repo),
        connectivityServiceProvider.overrideWithValue(FakeConnectivity(online)),
      ],
      child: const MaterialApp(
        home: ContactsListScreen(),
      ),
    );
  }

  testWidgets('shows offline empty state with Retry on first-run offline', (
    tester,
  ) async {
    when(() => repo.hasCachedContacts()).thenAnswer((_) async => false);
    when(
      () => repo.watchContacts(
        query: any(named: 'query'),
        sort: any(named: 'sort'),
      ),
    ).thenAnswer((_) => Stream.value(const []));
    when(
      () => repo.refreshContacts(limit: any(named: 'limit')),
    ).thenAnswer(
      (_) async => const RemoteSyncResult(
        totalRemote: 0,
        fetchedCount: 0,
        hasMore: true,
        isFromCache: true,
        failure: NetworkFailure('No internet connection.'),
      ),
    );

    await tester.pumpWidget(buildSubject(online: false));
    await tester.pumpAndSettle();

    expect(find.text('You are offline'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Add offline'), findsOneWidget);
  });

  testWidgets(
    'renders contacts including long Unicode names without overflow on small screen',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final contacts = [
        Contact(
          id: 1,
          remoteId: 1,
          firstName: 'Emily',
          lastName: 'Johnson',
          email: 'emily@example.com',
          phone: '+1 555-010-2000',
          syncStatus: SyncStatus.synced,
          updatedAt: DateTime.utc(2026, 1, 1),
        ),
        Contact(
          id: -1,
          firstName: 'Alexandria-Bartholomew-Supercalifragilistic',
          lastName: 'José 🚀 García-Hernández',
          email: 'very.long.email.address+testing@sub.example-domain.com',
          phone: '+44 20 7946 0958',
          syncStatus: SyncStatus.pending,
          isLocalOnly: true,
          updatedAt: DateTime.utc(2026, 1, 1),
        ),
      ];

      when(() => repo.hasCachedContacts()).thenAnswer((_) async => true);
      when(
        () => repo.watchContacts(
          query: any(named: 'query'),
          sort: any(named: 'sort'),
        ),
      ).thenAnswer((_) => Stream.value(contacts));
      when(
        () => repo.refreshContacts(limit: any(named: 'limit')),
      ).thenAnswer(
        (_) async => const RemoteSyncResult(
          totalRemote: 2,
          fetchedCount: 2,
          hasMore: false,
        ),
      );

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
          child: buildSubject(online: true),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Emily Johnson'), findsOneWidget);
      expect(find.text('emily@example.com'), findsOneWidget);
      expect(find.text('Synced'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('debounces search input instead of querying on every keystroke', (
    tester,
  ) async {
    when(() => repo.hasCachedContacts()).thenAnswer((_) async => true);
    when(
      () => repo.watchContacts(
        query: any(named: 'query'),
        sort: any(named: 'sort'),
      ),
    ).thenAnswer((_) => Stream.value(const []));
    when(
      () => repo.refreshContacts(limit: any(named: 'limit')),
    ).thenAnswer(
      (_) async => const RemoteSyncResult(
        totalRemote: 0,
        fetchedCount: 0,
        hasMore: false,
      ),
    );
    when(
      () => repo.syncSearchResults(
        query: any(named: 'query'),
        limit: any(named: 'limit'),
        skip: any(named: 'skip'),
        cancelToken: any(named: 'cancelToken'),
      ),
    ).thenAnswer(
      (_) async => const RemoteSyncResult(
        totalRemote: 0,
        fetchedCount: 0,
        hasMore: false,
      ),
    );

    await tester.pumpWidget(buildSubject(online: true));
    await tester.pumpAndSettle();

    final searchField = find.byType(TextField);
    await tester.enterText(searchField, 'e');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(searchField, 'em');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(searchField, 'emily');

    // Before debounce completes, zero remote search requests should fire.
    verifyNever(
      () => repo.syncSearchResults(
        query: any(named: 'query'),
        limit: any(named: 'limit'),
        skip: any(named: 'skip'),
        cancelToken: any(named: 'cancelToken'),
      ),
    );

    await tester.pump(const Duration(milliseconds: 400));
    verify(
      () => repo.syncSearchResults(
        query: 'emily',
        limit: any(named: 'limit'),
        skip: any(named: 'skip'),
        cancelToken: any(named: 'cancelToken'),
      ),
    ).called(1);
  });
}
