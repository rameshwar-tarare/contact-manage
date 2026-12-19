import 'dart:async';

import 'package:contactmanager/domain/entities/contact.dart';
import 'package:contactmanager/domain/entities/contact_results.dart';
import 'package:contactmanager/domain/repositories/contact_repository.dart';
import 'package:contactmanager/presentation/providers/di_providers.dart';
import 'package:contactmanager/presentation/screens/contact_form_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

class MockContactRepository extends Mock implements ContactRepository {}

void main() {
  setUpAll(() {
    registerFallbackValue(
      const ContactInput(fullName: '', email: '', phone: ''),
    );
  });

  late MockContactRepository repo;

  setUp(() {
    repo = MockContactRepository();
  });

  Widget buildSubject() {
    final router = GoRouter(
      initialLocation: '/new',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => const Scaffold(body: Text('Home')),
        ),
        GoRoute(
          path: '/new',
          builder: (_, _) => const ContactFormScreen(),
        ),
      ],
    );
    return ProviderScope(
      overrides: [contactRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp.router(routerConfig: router),
    );
  }

  testWidgets('shows inline validation messages for invalid inputs', (
    tester,
  ) async {
    await tester.pumpWidget(buildSubject());
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Full name *'),
      'A',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email *'),
      'bad-email',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Phone *'),
      '123',
    );

    final saveButton = find.text('Create contact');
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(find.text('Name must be at least 2 characters.'), findsOneWidget);
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(
      find.text('Enter a valid Indian mobile number (e.g. +91 9876543210).'),
      findsOneWidget,
    );
    verifyNever(() => repo.createContact(any()));
  });

  testWidgets('guards against duplicate submission on double-tap Save', (
    tester,
  ) async {
    final completer = Completer<MutationResult>();
    when(() => repo.createContact(any())).thenAnswer((_) => completer.future);

    await tester.pumpWidget(buildSubject());
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Full name *'),
      'Jane Doe',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email *'),
      'jane@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Phone *'),
      '+91 9876543210',
    );

    final saveButton = find.text('Create contact');
    await tester.ensureVisible(saveButton);

    await tester.tap(saveButton);
    await tester.pump();
    // Second tap while submission is still in flight.
    await tester.tap(find.text('Saving...'), warnIfMissed: false);
    await tester.pump();

    verify(() => repo.createContact(any())).called(1);

    completer.complete(
      MutationResult(
        contact: Contact(
          id: -1,
          firstName: 'Jane',
          lastName: 'Doe',
          email: 'jane@example.com',
          phone: '+91 9876543210',
          updatedAt: DateTime.utc(2026, 1, 1),
        ),
        queuedOffline: true,
      ),
    );
    await tester.pumpAndSettle();
  });
}
