import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../presentation/screens/contact_detail_screen.dart';
import '../../presentation/screens/contact_form_screen.dart';
import '../../presentation/screens/contacts_list_screen.dart';
import '../../presentation/screens/sync_queue_screen.dart';

abstract final class AppRoutes {
  static const String contacts = '/';
  static const String newContact = '/contacts/new';
  static const String syncQueue = '/sync';

  static String contactDetail(int id) => '/contacts/$id';
  static String editContact(int id) => '/contacts/$id/edit';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.contacts,
    routes: [
      GoRoute(
        path: AppRoutes.contacts,
        name: 'contacts',
        builder: (context, state) => const ContactsListScreen(),
      ),
      GoRoute(
        path: AppRoutes.newContact,
        name: 'new-contact',
        builder: (context, state) => const ContactFormScreen(),
      ),
      GoRoute(
        path: AppRoutes.syncQueue,
        name: 'sync-queue',
        builder: (context, state) => const SyncQueueScreen(),
      ),
      GoRoute(
        path: '/contacts/:id',
        name: 'contact-detail',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          return ContactDetailScreen(contactId: id ?? 0);
        },
      ),
      GoRoute(
        path: '/contacts/:id/edit',
        name: 'edit-contact',
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['id'] ?? '');
          return ContactFormScreen(contactId: id);
        },
      ),
    ],
  );
});
