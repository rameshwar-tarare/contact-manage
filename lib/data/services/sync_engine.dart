import 'dart:async';

import '../../core/network/connectivity_service.dart';
import '../../domain/repositories/contact_repository.dart';

/// Listens to connectivity changes and orchestrates automatic queue flushes
/// plus exponential backoff retries.
class SyncEngine {
  SyncEngine({
    required ConnectivityService connectivityService,
    required ContactRepository repository,
  }) : _connectivity = connectivityService,
       _repository = repository;

  final ConnectivityService _connectivity;
  final ContactRepository _repository;

  StreamSubscription<bool>? _subscription;
  Timer? _retryTimer;
  bool _started = false;
  bool _disposed = false;

  void start() {
    if (_started || _disposed) return;
    _started = true;

    _subscription = _connectivity.onConnectivityChanged.listen((isOnline) {
      if (isOnline) {
        _cancelRetryTimer();
        unawaited(triggerSync());
      } else {
        _cancelRetryTimer();
      }
    });

    // Attempt an initial flush if already online.
    unawaited(_initialFlush());
  }

  Future<void> _initialFlush() async {
    if (_disposed) return;
    if (await _connectivity.isConnected) {
      await triggerSync();
    }
  }

  Future<void> triggerSync({bool force = false}) async {
    if (_disposed) return;
    _cancelRetryTimer();
    final result = await _repository.processSyncQueue(force: force);
    if (_disposed) return;

    final delay = result.nextRetryDelay;
    if (result.remaining > 0 && delay != null && !result.skippedOffline) {
      _retryTimer = Timer(delay, () {
        unawaited(triggerSync());
      });
    }
  }

  Future<void> retryFailedNow() async {
    if (_disposed) return;
    _cancelRetryTimer();
    final result = await _repository.retryFailedSync();
    if (_disposed) return;

    final delay = result.nextRetryDelay;
    if (result.remaining > 0 && delay != null && !result.skippedOffline) {
      _retryTimer = Timer(delay, () {
        unawaited(triggerSync());
      });
    }
  }

  void _cancelRetryTimer() {
    _retryTimer?.cancel();
    _retryTimer = null;
  }

  void dispose() {
    _disposed = true;
    _cancelRetryTimer();
    _subscription?.cancel();
    _subscription = null;
  }
}
