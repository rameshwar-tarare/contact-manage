import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/contact.dart';
import '../../domain/entities/sync_operation.dart';
import '../providers/contacts_list_provider.dart';
import '../providers/di_providers.dart';
import '../providers/navigation_provider.dart';
import '../providers/theme_provider.dart';
import '../widgets/contact_list_tile.dart';
import '../widgets/state_views.dart';
import '../widgets/sync_status_banner.dart';

class ContactsListScreen extends ConsumerStatefulWidget {
  const ContactsListScreen({super.key});

  @override
  ConsumerState<ContactsListScreen> createState() => _ContactsListScreenState();
}

class _ContactsListScreenState extends ConsumerState<ContactsListScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _searchController.text = ref.read(contactsListControllerProvider).rawQuery;
    _scrollController.addListener(_handleScroll);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 240) {
      unawaited(ref.read(contactsListControllerProvider.notifier).loadNextPage());
    }
  }

  @override
  Widget build(BuildContext context) {
    // Ensure SyncEngine stays alive for automatic reconnect queue flushing.
    ref.watch(syncEngineProvider);

    final listState = ref.watch(contactsListControllerProvider);
    final contactsAsync = ref.watch(visibleContactsProvider);
    final isOnline = ref.watch(isOnlineProvider).valueOrNull ?? true;
    final syncSummary =
        ref.watch(syncSummaryStreamProvider).valueOrNull ?? const SyncSummary();
    final themeMode = ref.watch(themeModeProvider);
    final isDark =
        themeMode == ThemeMode.dark ||
        (themeMode == ThemeMode.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);

    ref.listen<String?>(
      contactsListControllerProvider.select((s) => s.transientError),
      (_, message) {
        if (message == null || !mounted) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(message)));
        ref.read(contactsListControllerProvider.notifier).clearTransientError();
      },
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Contacts'),
        actions: [
          PopupMenuButton<ContactSortOption>(
            tooltip: 'Sort contacts',
            icon: const Icon(Icons.sort),
            initialValue: listState.sortOption,
            onSelected: (option) {
              ref
                  .read(contactsListControllerProvider.notifier)
                  .setSortOption(option);
            },
            itemBuilder: (context) => [
              for (final option in ContactSortOption.values)
                PopupMenuItem(
                  value: option,
                  child: Row(
                    children: [
                      Icon(
                        listState.sortOption == option
                            ? Icons.check
                            : Icons.sort_by_alpha,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(option.label),
                    ],
                  ),
                ),
            ],
          ),
          IconButton(
            tooltip: 'Sync queue',
            onPressed: () => ref.read(navigationProvider.notifier).openSyncQueue(),
            icon: Badge(
              isLabelVisible: syncSummary.totalQueued > 0,
              label: Text('${syncSummary.totalQueued}'),
              backgroundColor: syncSummary.hasFailed
                  ? Theme.of(context).colorScheme.error
                  : Theme.of(context).colorScheme.primary,
              child: const Icon(Icons.sync),
            ),
          ),
          IconButton(
            tooltip: isDark ? 'Switch to light mode' : 'Switch to dark mode',
            onPressed: () =>
                ref.read(themeModeProvider.notifier).toggleTheme(),
            icon: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                controller: _searchController,
                textInputAction: TextInputAction.search,
                onChanged: (value) {
                  ref
                      .read(contactsListControllerProvider.notifier)
                      .onSearchChanged(value);
                },
                decoration: InputDecoration(
                  hintText: 'Search by name, email, or phone...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (listState.isSearchingRemote)
                        const Padding(
                          padding: EdgeInsets.only(right: 8),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      if (listState.rawQuery.isNotEmpty)
                        IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _searchController.clear();
                            ref
                                .read(contactsListControllerProvider.notifier)
                                .clearSearch();
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
            SyncStatusBanner(
              isOnline: isOnline,
              summary: syncSummary,
              onViewQueue: () =>
                  ref.read(navigationProvider.notifier).openSyncQueue(),
              onRetry: () =>
                  unawaited(ref.read(syncEngineProvider).retryFailedNow()),
            ),
            Expanded(
              child: _buildBody(
                context: context,
                listState: listState,
                contactsAsync: contactsAsync,
                isOnline: isOnline,
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => ref.read(navigationProvider.notifier).openCreateForm(),
        icon: const Icon(Icons.person_add_outlined),
        label: const Text('Add'),
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required ContactsListState listState,
    required AsyncValue<List<Contact>> contactsAsync,
    required bool isOnline,
  }) {
    if (listState.isInitialLoading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 14),
            Text('Loading contacts...'),
          ],
        ),
      );
    }

    return contactsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => ErrorStateView(
        title: 'Unable to load contacts',
        message: 'Local storage returned an error: $err',
        onRetry: () => ref.read(contactsListControllerProvider.notifier).refresh(),
      ),
      data: (contacts) {
        if (contacts.isEmpty &&
            !listState.isSearching &&
            listState.initialError != null) {
          return ErrorStateView(
            title: isOnline ? 'Could not load contacts' : 'You are offline',
            message: listState.initialError!,
            onRetry: () =>
                ref.read(contactsListControllerProvider.notifier).loadInitial(),
            secondaryActionLabel: 'Add offline',
            onSecondaryAction: () =>
                ref.read(navigationProvider.notifier).openCreateForm(),
          );
        }

        if (contacts.isEmpty) {
          final isSearching = listState.isSearching;
          return RefreshIndicator(
            onRefresh: () =>
                ref.read(contactsListControllerProvider.notifier).refresh(),
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: EmptyStateView(
                    icon: isSearching
                        ? Icons.search_off_outlined
                        : Icons.contacts_outlined,
                    title: isSearching
                        ? 'No matching contacts'
                        : 'No contacts yet',
                    message: isSearching
                        ? isOnline
                              ? 'Try a different name, email, or phone number.'
                              : 'Offline search checked saved contacts only.'
                        : 'Pull down to refresh or add a contact offline.',
                    actionLabel: isSearching ? 'Clear search' : 'Refresh',
                    onAction: isSearching
                        ? () {
                            _searchController.clear();
                            ref
                                .read(contactsListControllerProvider.notifier)
                                .clearSearch();
                          }
                        : () => ref
                              .read(contactsListControllerProvider.notifier)
                              .refresh(),
                  ),
                ),
              ),
            ),
          );
        }

        final showFooter = !listState.isSearching ||
            listState.searchHasMore ||
            listState.isLoadingMore ||
            listState.loadMoreError != null;

        return RefreshIndicator(
          onRefresh: () =>
              ref.read(contactsListControllerProvider.notifier).refresh(),
          child: ListView.separated(
            key: const PageStorageKey<String>('contacts_list'),
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
            itemCount: contacts.length + (showFooter ? 1 : 0),
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              if (index == contacts.length) {
                return LoadingFooter(
                  isLoading: listState.isLoadingMore,
                  errorMessage: listState.loadMoreError,
                  hasMore: listState.isSearching
                      ? listState.searchHasMore
                      : listState.hasMore,
                  onRetry: () => ref
                      .read(contactsListControllerProvider.notifier)
                      .loadNextPage(),
                );
              }
              final contact = contacts[index];
              return ContactListTile(
                contact: contact,
                onTap: () => ref
                    .read(navigationProvider.notifier)
                    .openDetail(contact.id),
              );
            },
          ),
        );
      },
    );
  }
}
