import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'presentation/providers/navigation_provider.dart';
import 'presentation/providers/theme_provider.dart';
import 'presentation/screens/contact_detail_screen.dart';
import 'presentation/screens/contact_form_screen.dart';
import 'presentation/screens/contacts_list_screen.dart';
import 'presentation/screens/sync_queue_screen.dart';

class ContactsManagerApp extends ConsumerWidget {
  const ContactsManagerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp(
      title: 'Contacts Manager',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      home: const _ProviderNavigationHost(),
    );
  }
}

/// Renders the active screen directly from [navigationProvider] state.
///
/// Keeps [ContactsListScreen] mounted underneath pushed pages so search text
/// and scroll position are preserved when returning from detail/form/sync.
class _ProviderNavigationHost extends ConsumerWidget {
  const _ProviderNavigationHost();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stack = ref.watch(navigationProvider);
    final currentPage = stack.isEmpty ? const ContactsListPage() : stack.last;
    final canPop = stack.length > 1;
    final isShowingList = currentPage is ContactsListPage;

    final Widget? overlayScreen = switch (currentPage) {
      ContactsListPage() => null,
      ContactDetailPage(:final contactId) => ContactDetailScreen(
        key: ValueKey('detail-$contactId'),
        contactId: contactId,
      ),
      ContactFormPage(:final contactId) => ContactFormScreen(
        key: ValueKey('form-${contactId ?? 'new'}'),
        contactId: contactId,
      ),
      SyncQueuePage() => const SyncQueueScreen(),
    };

    return PopScope(
      canPop: !canPop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && canPop) {
          ref.read(navigationProvider.notifier).pop();
        }
      },
      child: Stack(
        children: [
          Offstage(
            offstage: !isShowingList,
            child: TickerMode(
              enabled: isShowingList,
              child: IgnorePointer(
                ignoring: !isShowingList,
                child: const ContactsListScreen(),
              ),
            ),
          ),
          ?overlayScreen,
        ],
      ),
    );
  }
}
