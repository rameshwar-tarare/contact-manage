import 'dart:async';

import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/contact.dart';
import 'di_providers.dart';

const int contactsPageSize = 20;
const Duration searchDebounceDuration = Duration(milliseconds: 350);

class ContactsListState extends Equatable {
  const ContactsListState({
    this.rawQuery = '',
    this.debouncedQuery = '',
    this.sortOption = ContactSortOption.defaultOrder,
    this.isInitialLoading = true,
    this.isRefreshing = false,
    this.isLoadingMore = false,
    this.isSearchingRemote = false,
    this.hasMore = true,
    this.nextSkip = 0,
    this.initialError,
    this.loadMoreError,
    this.transientError,
  });

  final String rawQuery;
  final String debouncedQuery;
  final ContactSortOption sortOption;
  final bool isInitialLoading;
  final bool isRefreshing;
  final bool isLoadingMore;
  final bool isSearchingRemote;
  final bool hasMore;
  final int nextSkip;
  final String? initialError;
  final String? loadMoreError;
  final String? transientError;

  bool get isSearching => debouncedQuery.trim().isNotEmpty;

  ContactsListState copyWith({
    String? rawQuery,
    String? debouncedQuery,
    ContactSortOption? sortOption,
    bool? isInitialLoading,
    bool? isRefreshing,
    bool? isLoadingMore,
    bool? isSearchingRemote,
    bool? hasMore,
    int? nextSkip,
    String? initialError,
    bool clearInitialError = false,
    String? loadMoreError,
    bool clearLoadMoreError = false,
    String? transientError,
    bool clearTransientError = false,
  }) {
    return ContactsListState(
      rawQuery: rawQuery ?? this.rawQuery,
      debouncedQuery: debouncedQuery ?? this.debouncedQuery,
      sortOption: sortOption ?? this.sortOption,
      isInitialLoading: isInitialLoading ?? this.isInitialLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      isSearchingRemote: isSearchingRemote ?? this.isSearchingRemote,
      hasMore: hasMore ?? this.hasMore,
      nextSkip: nextSkip ?? this.nextSkip,
      initialError: clearInitialError
          ? null
          : (initialError ?? this.initialError),
      loadMoreError: clearLoadMoreError
          ? null
          : (loadMoreError ?? this.loadMoreError),
      transientError: clearTransientError
          ? null
          : (transientError ?? this.transientError),
    );
  }

  @override
  List<Object?> get props => [
    rawQuery,
    debouncedQuery,
    sortOption,
    isInitialLoading,
    isRefreshing,
    isLoadingMore,
    isSearchingRemote,
    hasMore,
    nextSkip,
    initialError,
    loadMoreError,
    transientError,
  ];
}

final contactsListControllerProvider =
    NotifierProvider<ContactsListController, ContactsListState>(
      ContactsListController.new,
    );

/// Watches local SQLite contacts filtered by the active debounced query & sort.
final visibleContactsProvider = StreamProvider<List<Contact>>((ref) {
  final query = ref.watch(
    contactsListControllerProvider.select((s) => s.debouncedQuery),
  );
  final sort = ref.watch(
    contactsListControllerProvider.select((s) => s.sortOption),
  );
  return ref
      .watch(watchContactsUseCaseProvider)
      .call(query: query, sort: sort);
});

class ContactsListController extends Notifier<ContactsListState> {
  Timer? _debounceTimer;
  CancelToken? _searchCancelToken;
  int _searchRequestId = 0;
  bool _initialized = false;

  @override
  ContactsListState build() {
    ref.onDispose(() {
      _debounceTimer?.cancel();
      _searchCancelToken?.cancel('Controller disposed');
    });

    if (!_initialized) {
      _initialized = true;
      Future.microtask(loadInitial);
    }

    return const ContactsListState();
  }

  Future<void> loadInitial() async {
    final repo = ref.read(contactRepositoryProvider);
    final hasCache = await repo.hasCachedContacts();

    if (hasCache) {
      // Show cached contacts immediately; refresh page 1 quietly in background.
      state = state.copyWith(
        isInitialLoading: false,
        clearInitialError: true,
        nextSkip: contactsPageSize,
      );
      final result = await ref
          .read(refreshContactsUseCaseProvider)
          .call(limit: contactsPageSize);
      if (result.isSuccess) {
        state = state.copyWith(
          hasMore: result.hasMore,
          nextSkip: result.fetchedCount,
          clearTransientError: true,
        );
      }
      return;
    }

    state = state.copyWith(isInitialLoading: true, clearInitialError: true);
    final result = await ref
        .read(refreshContactsUseCaseProvider)
        .call(limit: contactsPageSize);

    if (result.isSuccess) {
      state = state.copyWith(
        isInitialLoading: false,
        hasMore: result.hasMore,
        nextSkip: result.fetchedCount,
        clearInitialError: true,
      );
    } else {
      final cacheAfter = await repo.hasCachedContacts();
      state = state.copyWith(
        isInitialLoading: false,
        initialError: cacheAfter ? null : result.failure?.message,
      );
    }
  }

  Future<void> refresh() async {
    if (state.isRefreshing) return;
    state = state.copyWith(
      isRefreshing: true,
      clearInitialError: true,
      clearLoadMoreError: true,
      clearTransientError: true,
    );

    if (state.isSearching) {
      await _performRemoteSearch(state.debouncedQuery);
      state = state.copyWith(isRefreshing: false);
      return;
    }

    final result = await ref
        .read(refreshContactsUseCaseProvider)
        .call(limit: contactsPageSize);

    // Also kick off any pending offline sync items during manual refresh.
    unawaited(ref.read(syncEngineProvider).triggerSync());

    if (result.isSuccess) {
      state = state.copyWith(
        isRefreshing: false,
        hasMore: result.hasMore,
        nextSkip: result.fetchedCount,
        clearInitialError: true,
        clearLoadMoreError: true,
      );
    } else {
      final hasCache = await ref
          .read(contactRepositoryProvider)
          .hasCachedContacts();
      state = state.copyWith(
        isRefreshing: false,
        initialError: hasCache ? null : result.failure?.message,
        transientError: hasCache ? result.failure?.message : null,
      );
    }
  }

  Future<void> loadNextPage() async {
    if (state.isSearching ||
        state.isInitialLoading ||
        state.isRefreshing ||
        state.isLoadingMore ||
        !state.hasMore) {
      return;
    }

    state = state.copyWith(isLoadingMore: true, clearLoadMoreError: true);
    final result = await ref
        .read(loadMoreContactsUseCaseProvider)
        .call(skip: state.nextSkip, limit: contactsPageSize);

    if (result.isSuccess) {
      state = state.copyWith(
        isLoadingMore: false,
        hasMore: result.hasMore,
        nextSkip: state.nextSkip + result.fetchedCount,
        clearLoadMoreError: true,
      );
    } else {
      state = state.copyWith(
        isLoadingMore: false,
        loadMoreError:
            result.failure?.message ?? 'Could not load more contacts.',
      );
    }
  }

  void onSearchChanged(String rawQuery) {
    state = state.copyWith(rawQuery: rawQuery, clearTransientError: true);
    _debounceTimer?.cancel();

    // Cancel any in-flight search request immediately when user types again.
    _searchCancelToken?.cancel('Superseded by newer search query');
    _searchCancelToken = null;
    _searchRequestId++;

    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty) {
      state = state.copyWith(
        debouncedQuery: '',
        isSearchingRemote: false,
        clearTransientError: true,
      );
      return;
    }

    _debounceTimer = Timer(searchDebounceDuration, () {
      state = state.copyWith(debouncedQuery: trimmed);
      unawaited(_performRemoteSearch(trimmed));
    });
  }

  void clearSearch() {
    onSearchChanged('');
  }

  void setSortOption(ContactSortOption option) {
    state = state.copyWith(sortOption: option);
  }

  void clearTransientError() {
    state = state.copyWith(clearTransientError: true);
  }

  Future<void> _performRemoteSearch(String query) async {
    final requestId = ++_searchRequestId;
    _searchCancelToken?.cancel('Superseded by newer search request');
    final cancelToken = CancelToken();
    _searchCancelToken = cancelToken;

    state = state.copyWith(isSearchingRemote: true);
    final result = await ref
        .read(syncSearchContactsUseCaseProvider)
        .call(
          query: query,
          limit: contactsPageSize,
          cancelToken: cancelToken,
        );

    // Stale-response guard: ignore results if a newer search started.
    if (requestId != _searchRequestId || cancelToken.isCancelled) {
      return;
    }

    state = state.copyWith(
      isSearchingRemote: false,
      transientError: result.failure?.message,
      clearTransientError: result.failure == null,
    );
  }
}
