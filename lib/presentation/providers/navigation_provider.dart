import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Represents a screen in the app's provider-driven navigation stack.
sealed class AppPage extends Equatable {
  const AppPage();
}

final class ContactsListPage extends AppPage {
  const ContactsListPage();

  @override
  List<Object?> get props => const [];
}

final class ContactDetailPage extends AppPage {
  const ContactDetailPage(this.contactId);

  final int contactId;

  @override
  List<Object?> get props => [contactId];
}

final class ContactFormPage extends AppPage {
  const ContactFormPage({this.contactId});

  final int? contactId;

  @override
  List<Object?> get props => [contactId];
}

final class SyncQueuePage extends AppPage {
  const SyncQueuePage();

  @override
  List<Object?> get props => const [];
}

/// Manages screen navigation purely through Riverpod state (no GoRouter/routes).
final navigationProvider = NotifierProvider<NavigationController, List<AppPage>>(
  NavigationController.new,
);

class NavigationController extends Notifier<List<AppPage>> {
  @override
  List<AppPage> build() => const [ContactsListPage()];

  AppPage get currentPage => state.isEmpty ? const ContactsListPage() : state.last;

  bool get canPop => state.length > 1;

  void openDetail(int contactId) {
    state = [...state, ContactDetailPage(contactId)];
  }

  void openCreateForm() {
    state = [...state, const ContactFormPage()];
  }

  void openEditForm(int contactId) {
    state = [...state, ContactFormPage(contactId: contactId)];
  }

  void openSyncQueue() {
    state = [...state, const SyncQueuePage()];
  }

  void pop() {
    if (state.length > 1) {
      state = state.sublist(0, state.length - 1);
    } else {
      state = const [ContactsListPage()];
    }
  }

  void goHome() {
    state = const [ContactsListPage()];
  }
}
