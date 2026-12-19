import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/contact.dart';
import '../providers/di_providers.dart';
import '../providers/navigation_provider.dart';
import '../widgets/contact_avatar.dart';
import '../widgets/delete_confirm_dialog.dart';
import '../widgets/state_views.dart';
import '../widgets/sync_status_badge.dart';

class ContactDetailScreen extends ConsumerStatefulWidget {
  const ContactDetailScreen({super.key, required this.contactId});

  final int contactId;

  @override
  ConsumerState<ContactDetailScreen> createState() =>
      _ContactDetailScreenState();
}

class _ContactDetailScreenState extends ConsumerState<ContactDetailScreen> {
  bool _isDeleting = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(contactRepositoryProvider).refreshContactDetail(widget.contactId);
    });
  }

  Future<void> _handleDelete(Contact contact) async {
    if (_isDeleting) return;
    final confirmed = await showDeleteConfirmDialog(
      context,
      contactName: contact.fullName,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isDeleting = true);
    final result = await ref
        .read(deleteContactUseCaseProvider)
        .call(contact.id);

    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            result.queuedOffline
                ? 'Deleted locally. Will sync when online.'
                : 'Contact deleted.',
          ),
        ),
      );
    ref.read(navigationProvider.notifier).pop();
  }

  @override
  Widget build(BuildContext context) {
    final contactAsync = ref.watch(contactByIdStreamProvider(widget.contactId));

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => ref.read(navigationProvider.notifier).pop(),
        ),
        title: const Text('Contact Details'),
        actions: contactAsync.maybeWhen(
          data: (contact) => contact == null
              ? null
              : [
                  IconButton(
                    tooltip: 'Edit contact',
                    onPressed: _isDeleting
                        ? null
                        : () => ref
                              .read(navigationProvider.notifier)
                              .openEditForm(contact.id),
                    icon: const Icon(Icons.edit_outlined),
                  ),
                  IconButton(
                    tooltip: 'Delete contact',
                    onPressed: _isDeleting ? null : () => _handleDelete(contact),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
          orElse: () => null,
        ),
      ),
      body: SafeArea(
        child: contactAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => ErrorStateView(
            title: 'Could not load contact',
            message: '$err',
            onRetry: () => ref.invalidate(
              contactByIdStreamProvider(widget.contactId),
            ),
          ),
          data: (contact) {
            if (contact == null) {
              return EmptyStateView(
                icon: Icons.person_off_outlined,
                title: 'Contact not found',
                message: 'This contact may have been deleted.',
                actionLabel: 'Go back',
                onAction: () => ref.read(navigationProvider.notifier).pop(),
              );
            }
            return _DetailBody(contact: contact);
          },
        ),
      ),
    );
  }
}

class _DetailBody extends StatelessWidget {
  const _DetailBody({required this.contact});

  final Contact contact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final contactRows = <_InfoItem>[
      _InfoItem(Icons.email_outlined, 'Email', contact.displayEmail),
      _InfoItem(Icons.phone_outlined, 'Phone', contact.displayPhone),
      if (contact.username.isNotEmpty)
        _InfoItem(Icons.alternate_email, 'Username', '@${contact.username}'),
    ];

    final workRows = <_InfoItem>[
      if (contact.companyName.isNotEmpty)
        _InfoItem(Icons.business_outlined, 'Company', contact.companyName),
      if (contact.companyTitle.isNotEmpty)
        _InfoItem(Icons.badge_outlined, 'Role', contact.companyTitle),
      if (contact.department.isNotEmpty)
        _InfoItem(Icons.apartment_outlined, 'Department', contact.department),
      if (contact.university.isNotEmpty)
        _InfoItem(Icons.school_outlined, 'University', contact.university),
    ];

    final personalRows = <_InfoItem>[
      if (contact.formattedAddress.isNotEmpty)
        _InfoItem(
          Icons.location_on_outlined,
          'Address',
          contact.formattedAddress,
        ),
      if (contact.birthDate.isNotEmpty)
        _InfoItem(Icons.cake_outlined, 'Birth date', contact.birthDate),
      if (contact.age != null)
        _InfoItem(Icons.info_outline, 'Age', '${contact.age}'),
      if (contact.gender.isNotEmpty)
        _InfoItem(Icons.person_outline, 'Gender', contact.gender),
    ];

    return SelectionArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 24,
                ),
                child: Column(
                  children: [
                    ContactAvatar(
                      fullName: contact.fullName,
                      imageUrl: contact.imageUrl,
                      radius: 44,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      contact.fullName,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (contact.companyTitle.isNotEmpty ||
                        contact.companyName.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        [contact.companyTitle, contact.companyName]
                            .where((s) => s.isNotEmpty)
                            .join(' · '),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        SyncStatusBadge(status: contact.syncStatus),
                        if (contact.isLocalOnly)
                          Chip(
                            label: Text(
                              contact.id < 0 ? 'Local record' : 'Edited locally',
                            ),
                            avatar: const Icon(Icons.smartphone, size: 16),
                            visualDensity: VisualDensity.compact,
                            side: BorderSide.none,
                            backgroundColor:
                                scheme.surfaceContainerHighest,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            _InfoSection(title: 'Contact Info', items: contactRows),
            if (workRows.isNotEmpty) ...[
              const SizedBox(height: 16),
              _InfoSection(title: 'Work & Education', items: workRows),
            ],
            if (personalRows.isNotEmpty) ...[
              const SizedBox(height: 16),
              _InfoSection(title: 'Additional Details', items: personalRows),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _InfoItem {
  const _InfoItem(this.icon, this.label, this.value);

  final IconData icon;
  final String label;
  final String value;
}

class _InfoSection extends StatelessWidget {
  const _InfoSection({required this.title, required this.items});

  final String title;
  final List<_InfoItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < items.length; i++) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(items[i].icon, size: 20, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          items[i].label,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          items[i].value,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (i != items.length - 1) const Divider(height: 20),
            ],
          ],
        ),
      ),
    );
  }
}
