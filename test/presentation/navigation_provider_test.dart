import 'package:contactmanager/presentation/providers/navigation_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('navigationProvider pushes and pops pages cleanly via state', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(navigationProvider.notifier);
    expect(container.read(navigationProvider), const [ContactsListPage()]);

    notifier.openDetail(42);
    expect(notifier.currentPage, const ContactDetailPage(42));
    expect(notifier.canPop, isTrue);

    notifier.openEditForm(42);
    expect(notifier.currentPage, const ContactFormPage(contactId: 42));

    notifier.pop();
    expect(notifier.currentPage, const ContactDetailPage(42));

    notifier.openSyncQueue();
    expect(notifier.currentPage, const SyncQueuePage());

    notifier.goHome();
    expect(container.read(navigationProvider), const [ContactsListPage()]);
    expect(notifier.canPop, isFalse);

    // Popping at root stays safely on ContactsListPage.
    notifier.pop();
    expect(container.read(navigationProvider), const [ContactsListPage()]);
  });
}
