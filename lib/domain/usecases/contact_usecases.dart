import '../entities/contact.dart';
import '../entities/contact_results.dart';
import '../entities/sync_operation.dart';
import '../repositories/contact_repository.dart';

class WatchContactsUseCase {
  const WatchContactsUseCase(this._repository);

  final ContactRepository _repository;

  Stream<List<Contact>> call({
    String query = '',
    ContactSortOption sort = ContactSortOption.defaultOrder,
  }) {
    return _repository.watchContacts(query: query, sort: sort);
  }
}

class WatchContactByIdUseCase {
  const WatchContactByIdUseCase(this._repository);

  final ContactRepository _repository;

  Stream<Contact?> call(int id) => _repository.watchContactById(id);
}

class RefreshContactsUseCase {
  const RefreshContactsUseCase(this._repository);

  final ContactRepository _repository;

  Future<RemoteSyncResult> call({int limit = 20}) {
    return _repository.refreshContacts(limit: limit);
  }
}

class LoadMoreContactsUseCase {
  const LoadMoreContactsUseCase(this._repository);

  final ContactRepository _repository;

  Future<RemoteSyncResult> call({required int skip, int limit = 20}) {
    return _repository.fetchNextPage(skip: skip, limit: limit);
  }
}

class SyncSearchContactsUseCase {
  const SyncSearchContactsUseCase(this._repository);

  final ContactRepository _repository;

  Future<RemoteSyncResult> call({
    required String query,
    int limit = 20,
    int skip = 0,
    Object? cancelToken,
  }) {
    return _repository.syncSearchResults(
      query: query,
      limit: limit,
      skip: skip,
      cancelToken: cancelToken,
    );
  }
}

class CreateContactUseCase {
  const CreateContactUseCase(this._repository);

  final ContactRepository _repository;

  Future<MutationResult> call(ContactInput input) {
    return _repository.createContact(input);
  }
}

class UpdateContactUseCase {
  const UpdateContactUseCase(this._repository);

  final ContactRepository _repository;

  Future<MutationResult> call(int id, ContactInput input) {
    return _repository.updateContact(id, input);
  }
}

class DeleteContactUseCase {
  const DeleteContactUseCase(this._repository);

  final ContactRepository _repository;

  Future<MutationResult> call(int id) {
    return _repository.deleteContact(id);
  }
}

class SyncPendingOperationsUseCase {
  const SyncPendingOperationsUseCase(this._repository);

  final ContactRepository _repository;

  Future<SyncFlushResult> call({bool force = false}) {
    return _repository.processSyncQueue(force: force);
  }

  Future<SyncFlushResult> retryFailed() {
    return _repository.retryFailedSync();
  }
}
