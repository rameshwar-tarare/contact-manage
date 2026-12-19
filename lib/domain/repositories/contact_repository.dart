import '../entities/contact.dart';
import '../entities/contact_results.dart';
import '../entities/sync_operation.dart';

/// Contract between the domain/presentation layers and data storage/sync.
///
/// The UI always observes local database streams ([watchContacts],
/// [watchContactById], [watchSyncOperations], [watchSyncSummary]) rather than
/// reading directly from remote API responses.
abstract interface class ContactRepository {
  /// Watches non-deleted contacts stored locally matching [query] and [sort].
  Stream<List<Contact>> watchContacts({
    String query = '',
    ContactSortOption sort = ContactSortOption.defaultOrder,
  });

  /// Watches a single contact from local storage.
  Stream<Contact?> watchContactById(int id);

  /// Watches all pending/failed operations in the sync queue.
  Stream<List<SyncOperation>> watchSyncOperations();

  /// Watches aggregated pending/failed counts for sync status indicators.
  Stream<SyncSummary> watchSyncSummary();

  /// Reads a contact from local storage (never throws for missing row).
  Future<Contact?> getLocalContactById(int id);

  /// Optionally fetches richer details for [id] from remote and merges into
  /// local DB without overwriting local pending/failed mutations.
  Future<RemoteSyncResult> refreshContactDetail(int id);

  /// Re-syncs page 1 from remote into local storage.
  /// Preserves local-only contacts and rows with pending/failed mutations.
  Future<RemoteSyncResult> refreshContacts({int limit = 20});

  /// Fetches the next page starting at [skip] and merges into local storage.
  Future<RemoteSyncResult> fetchNextPage({
    required int skip,
    int limit = 20,
  });

  /// Synchronizes remote search results for [query] into local storage.
  /// Returns a [RemoteSyncResult] with `isFromCache: true` when offline.
  /// Throws/returns cleanly if cancelled.
  Future<RemoteSyncResult> syncSearchResults({
    required String query,
    int limit = 20,
    int skip = 0,
    Object? cancelToken,
  });

  /// Returns true if the local contacts cache has any non-deleted rows.
  Future<bool> hasCachedContacts();

  /// Creates a contact locally first, then attempts immediate sync or queues.
  Future<MutationResult> createContact(ContactInput input);

  /// Updates a contact locally first, coalescing offline queue entries.
  Future<MutationResult> updateContact(int id, ContactInput input);

  /// Soft-deletes (or hard-deletes unsynced local-only) contact immediately
  /// and reconciles with the sync queue.
  Future<MutationResult> deleteContact(int id);

  /// Processes ready entries in the sync queue using exponential backoff.
  Future<SyncFlushResult> processSyncQueue({bool force = false});

  /// Resets backoff timers for failed entries and triggers an immediate flush.
  Future<SyncFlushResult> retryFailedSync();
}
