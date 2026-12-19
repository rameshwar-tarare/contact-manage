import 'package:contactmanager/core/network/connectivity_service.dart';
import 'package:contactmanager/domain/entities/contact.dart';
import 'package:contactmanager/domain/entities/contact_results.dart';
import 'package:contactmanager/domain/repositories/contact_repository.dart';
import 'package:contactmanager/presentation/providers/di_providers.dart';
import 'package:contactmanager/presentation/screens/contact_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

class MockContactRepository extends Mock implements ContactRepository {}

class FakeConnectivity implements ConnectivityService {
  @override
  Future<bool> get isConnected async => true;

  @override
  Stream<bool> get onConnectivityChanged => const Stream.empty();
}

void main() {
  late MockContactRepository repo;
  late Contact sample;

  setUp(() {
    repo = MockContactRepository();
    sample = Contact(
      id: 7,
      remoteId: 7,
      firstName: 'Ada',
      lastName: 'Lovelace',
      email: 'ada@analytical.org',
      phone: '+44 20 7946 0958',
      username: 'adalove',
      companyName: 'Analytical Engine Co',
      companyTitle: 'Lead Mathematician',
      city: 'London',
      country: 'United Kingdom',
      syncStatus: SyncStatus.synced,
      updatedAt: DateTime.utc(2026, 1, 1),
    );

    when(
      () => repo.watchContactById(7),
    ).thenAnswer((_) => Stream.value(sample));
    when(
      () => repo.refreshContactDetail(7),
    ).thenAnswer(
      (_) async => const RemoteSyncResult(
        totalRemote: 1,
        fetchedCount: 1,
        hasMore: false,
      ),
    );
  });

  testWidgets(
    'displays full contact info and confirms optimistic delete',
    (tester) async {
      when(
        () => repo.deleteContact(7),
      ).thenAnswer((_) async => const MutationResult(queuedOffline: false));

      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: Text('Contacts Home')),
          ),
          GoRoute(
            path: '/contacts/7',
            builder: (_, _) => const ContactDetailScreen(contactId: 7),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            contactRepositoryProvider.overrideWithValue(repo),
            connectivityServiceProvider.overrideWithValue(FakeConnectivity()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      router.push('/contacts/7');
      await tester.pumpAndSettle();

      expect(find.text('Ada Lovelace'), findsOneWidget);
      expect(find.text('ada@analytical.org'), findsOneWidget);
      expect(find.text('Analytical Engine Co'), findsOneWidget);
      expect(find.text('Synced'), findsOneWidget);

      // Open delete dialog and cancel first.
      await tester.tap(find.byTooltip('Delete contact'));
      await tester.pumpAndSettle();
      expect(find.text('Delete contact?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      verifyNever(() => repo.deleteContact(any()));

      // Confirm deletion -> pops back to Contacts Home.
      await tester.tap(find.byTooltip('Delete contact'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      verify(() => repo.deleteContact(7)).called(1);
      expect(find.text('Contacts Home'), findsOneWidget);
    },
  );
}
