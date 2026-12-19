import 'package:contactmanager/core/network/connectivity_service.dart';
import 'package:contactmanager/domain/entities/sync_operation.dart';
import 'package:contactmanager/domain/repositories/contact_repository.dart';
import 'package:contactmanager/presentation/providers/di_providers.dart';
import 'package:contactmanager/presentation/screens/sync_queue_screen.dart';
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
  late MockContactRepository repo;

  setUp(() {
    repo = MockContactRepository();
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
        home: SyncQueueScreen(),
      ),
    );
  }

  testWidgets('shows empty state when all changes are synced', (tester) async {
    when(
      () => repo.watchSyncOperations(),
    ).thenAnswer((_) => Stream.value(const []));

    await tester.pumpWidget(buildSubject(online: true));
    await tester.pumpAndSettle();

    expect(find.text('All caught up'), findsOneWidget);
  });

  testWidgets(
    'displays failed sync operation details and triggers manual retry',
    (tester) async {
      final op = SyncOperation(
        id: 1,
        contactId: -1,
        type: SyncOperationType.create,
        payloadJson: '{"firstName":"Offline"}',
        status: SyncQueueStatus.failed,
        attemptCount: 3,
        lastError: 'Server returned an error (503).',
        nextRetryAt: DateTime.utc(2026, 1, 1, 12, 5, 30),
        createdAt: DateTime.utc(2026, 1, 1, 12, 0, 0),
        updatedAt: DateTime.utc(2026, 1, 1, 12, 1, 0),
      );
      when(
        () => repo.watchSyncOperations(),
      ).thenAnswer((_) => Stream.value([op]));
      when(
        () => repo.retryFailedSync(),
      ).thenAnswer((_) async => const SyncFlushResult(succeeded: 1));

      await tester.pumpWidget(buildSubject(online: true));
      await tester.pumpAndSettle();

      expect(find.text('CREATE'), findsOneWidget);
      expect(find.text('Contact #-1'), findsOneWidget);
      expect(find.text('Failed'), findsOneWidget);
      expect(find.text('Attempts: 3'), findsOneWidget);
      expect(find.text('Server returned an error (503).'), findsOneWidget);

      await tester.tap(find.text('Sync now'));
      await tester.pumpAndSettle();
      verify(() => repo.retryFailedSync()).called(1);
    },
  );
}
