import 'dart:async';

import 'package:contactmanager/core/network/connectivity_service.dart';
import 'package:contactmanager/data/services/sync_engine.dart';
import 'package:contactmanager/domain/entities/sync_operation.dart';
import 'package:contactmanager/domain/repositories/contact_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockContactRepository extends Mock implements ContactRepository {}

class _ControllableConnectivity implements ConnectivityService {
  _ControllableConnectivity({required bool online}) : _online = online;

  bool _online;
  final _controller = StreamController<bool>.broadcast();

  void emit(bool online) {
    _online = online;
    _controller.add(online);
  }

  @override
  Future<bool> get isConnected async => _online;

  @override
  Stream<bool> get onConnectivityChanged => _controller.stream;

  void close() => _controller.close();
}

void main() {
  test('automatically flushes queue when connectivity returns online', () async {
    final connectivity = _ControllableConnectivity(online: false);
    final repo = MockContactRepository();

    when(
      () => repo.processSyncQueue(force: any(named: 'force')),
    ).thenAnswer((_) async => const SyncFlushResult(succeeded: 2, remaining: 0));

    final engine = SyncEngine(
      connectivityService: connectivity,
      repository: repo,
    )..start();

    await Future<void>.delayed(Duration.zero);
    verifyNever(() => repo.processSyncQueue(force: any(named: 'force')));

    connectivity.emit(true);
    await Future<void>.delayed(Duration.zero);
    verify(() => repo.processSyncQueue(force: false)).called(1);

    engine.dispose();
    connectivity.close();
  });

  test('retryFailedNow delegates to repository retryFailedSync', () async {
    final connectivity = _ControllableConnectivity(online: true);
    final repo = MockContactRepository();

    when(
      () => repo.processSyncQueue(force: any(named: 'force')),
    ).thenAnswer((_) async => const SyncFlushResult());
    when(
      () => repo.retryFailedSync(),
    ).thenAnswer((_) async => const SyncFlushResult(succeeded: 1, remaining: 0));

    final engine = SyncEngine(
      connectivityService: connectivity,
      repository: repo,
    )..start();

    await engine.retryFailedNow();
    verify(() => repo.retryFailedSync()).called(1);

    engine.dispose();
    connectivity.close();
  });
}
