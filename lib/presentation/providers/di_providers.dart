import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/network/connectivity_service.dart';
import '../../core/network/dio_client.dart';
import '../../data/datasources/app_database.dart';
import '../../data/datasources/contact_local_datasource.dart';
import '../../data/datasources/contact_remote_datasource.dart';
import '../../data/datasources/web_contact_local_datasource.dart';
import '../../data/repositories/contact_repository_impl.dart';
import '../../data/services/sync_engine.dart';
import '../../domain/entities/contact.dart';
import '../../domain/entities/sync_operation.dart';
import '../../domain/repositories/contact_repository.dart';
import '../../domain/usecases/contact_usecases.dart';

/// Overridden in `main()` after initializing `SharedPreferences`.
final sharedPreferencesProvider = Provider<SharedPreferences?>((ref) => null);

final dioProvider = Provider<Dio>((ref) {
  final dio = createDioClient();
  ref.onDispose(dio.close);
  return dio;
});

final connectivityServiceProvider = Provider<ConnectivityService>(
  (ref) => ConnectivityPlusService(),
);

final isOnlineProvider = StreamProvider<bool>((ref) async* {
  final service = ref.watch(connectivityServiceProvider);
  yield await service.isConnected;
  yield* service.onConnectivityChanged;
});

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(() {
    db.close();
  });
  return db;
});

final contactLocalDataSourceProvider = Provider<ContactLocalDataSource>((ref) {
  if (kIsWeb) {
    final webDs = WebContactLocalDataSource(ref.watch(sharedPreferencesProvider));
    ref.onDispose(() {
      webDs.dispose();
    });
    return webDs;
  }
  return SqfliteContactLocalDataSource(ref.watch(appDatabaseProvider));
});

final contactRemoteDataSourceProvider = Provider<ContactRemoteDataSource>(
  (ref) => DummyJsonContactRemoteDataSource(ref.watch(dioProvider)),
);

final contactRepositoryProvider = Provider<ContactRepository>((ref) {
  return ContactRepositoryImpl(
    localDataSource: ref.watch(contactLocalDataSourceProvider),
    remoteDataSource: ref.watch(contactRemoteDataSourceProvider),
    connectivityService: ref.watch(connectivityServiceProvider),
  );
});

final syncEngineProvider = Provider<SyncEngine>((ref) {
  final engine = SyncEngine(
    connectivityService: ref.watch(connectivityServiceProvider),
    repository: ref.watch(contactRepositoryProvider),
  );
  engine.start();
  ref.onDispose(engine.dispose);
  return engine;
});

// Domain use-case providers
final watchContactsUseCaseProvider = Provider<WatchContactsUseCase>(
  (ref) => WatchContactsUseCase(ref.watch(contactRepositoryProvider)),
);

final watchContactByIdUseCaseProvider = Provider<WatchContactByIdUseCase>(
  (ref) => WatchContactByIdUseCase(ref.watch(contactRepositoryProvider)),
);

final refreshContactsUseCaseProvider = Provider<RefreshContactsUseCase>(
  (ref) => RefreshContactsUseCase(ref.watch(contactRepositoryProvider)),
);

final loadMoreContactsUseCaseProvider = Provider<LoadMoreContactsUseCase>(
  (ref) => LoadMoreContactsUseCase(ref.watch(contactRepositoryProvider)),
);

final syncSearchContactsUseCaseProvider = Provider<SyncSearchContactsUseCase>(
  (ref) => SyncSearchContactsUseCase(ref.watch(contactRepositoryProvider)),
);

final createContactUseCaseProvider = Provider<CreateContactUseCase>(
  (ref) => CreateContactUseCase(ref.watch(contactRepositoryProvider)),
);

final updateContactUseCaseProvider = Provider<UpdateContactUseCase>(
  (ref) => UpdateContactUseCase(ref.watch(contactRepositoryProvider)),
);

final deleteContactUseCaseProvider = Provider<DeleteContactUseCase>(
  (ref) => DeleteContactUseCase(ref.watch(contactRepositoryProvider)),
);

final syncPendingOperationsUseCaseProvider =
    Provider<SyncPendingOperationsUseCase>(
      (ref) =>
          SyncPendingOperationsUseCase(ref.watch(contactRepositoryProvider)),
    );

// Reactive local streams
final contactByIdStreamProvider = StreamProvider.family<Contact?, int>(
  (ref, id) => ref.watch(watchContactByIdUseCaseProvider).call(id),
);

final syncOperationsStreamProvider = StreamProvider<List<SyncOperation>>(
  (ref) => ref.watch(contactRepositoryProvider).watchSyncOperations(),
);

final syncSummaryStreamProvider = StreamProvider<SyncSummary>(
  (ref) => ref.watch(contactRepositoryProvider).watchSyncSummary(),
);
