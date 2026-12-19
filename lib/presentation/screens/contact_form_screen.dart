import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../core/utils/validators.dart';
import '../../domain/entities/contact_results.dart';
import '../providers/contact_form_provider.dart';

class ContactFormScreen extends ConsumerStatefulWidget {
  const ContactFormScreen({super.key, this.contactId});

  final int? contactId;

  bool get isEditing => contactId != null;

  @override
  ConsumerState<ContactFormScreen> createState() => _ContactFormScreenState();
}

class _ContactFormScreenState extends ConsumerState<ContactFormScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _companyController = TextEditingController();
  final _titleController = TextEditingController();
  final _streetController = TextEditingController();
  final _cityController = TextEditingController();
  final _stateController = TextEditingController();
  final _countryController = TextEditingController();

  bool _loadingExisting = false;
  bool _notFound = false;

  @override
  void initState() {
    super.initState();
    final id = widget.contactId;
    if (id != null) {
      _loadingExisting = true;
      Future.microtask(() => _prefillContact(id));
    }
  }

  Future<void> _prefillContact(int id) async {
    final contact = await ref
        .read(contactFormControllerProvider.notifier)
        .loadExisting(id);
    if (!mounted) return;
    if (contact == null) {
      setState(() {
        _loadingExisting = false;
        _notFound = true;
      });
      return;
    }
    _nameController.text = '${contact.firstName} ${contact.lastName}'.trim();
    _emailController.text = contact.email;
    _phoneController.text = contact.phone;
    _companyController.text = contact.companyName;
    _titleController.text = contact.companyTitle;
    _streetController.text = contact.street;
    _cityController.text = contact.city;
    _stateController.text = contact.state;
    _countryController.text = contact.country;
    setState(() => _loadingExisting = false);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _companyController.dispose();
    _titleController.dispose();
    _streetController.dispose();
    _cityController.dispose();
    _stateController.dispose();
    _countryController.dispose();
    super.dispose();
  }

  Future<void> _onSave() async {
    final formState = ref.read(contactFormControllerProvider);
    if (formState.isSubmitting) return;

    FocusScope.of(context).unfocus();
    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;

    final input = ContactInput(
      fullName: _nameController.text.trim(),
      email: _emailController.text.trim(),
      phone: _phoneController.text.trim(),
      companyName: _companyController.text.trim(),
      companyTitle: _titleController.text.trim(),
      street: _streetController.text.trim(),
      city: _cityController.text.trim(),
      state: _stateController.text.trim(),
      country: _countryController.text.trim(),
    );

    final result = await ref
        .read(contactFormControllerProvider.notifier)
        .submit(existingContactId: widget.contactId, input: input);

    if (!mounted || result == null) return;
    if (!result.isSavedLocally) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            result.queuedOffline
                ? 'Saved offline — queued to sync when online.'
                : widget.isEditing
                ? 'Contact updated and synced.'
                : 'Contact created and synced.',
          ),
        ),
      );
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.contacts);
    }
  }

  @override
  Widget build(BuildContext context) {
    final formState = ref.watch(contactFormControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit Contact' : 'New Contact'),
      ),
      body: SafeArea(
        child: _loadingExisting
            ? const Center(child: CircularProgressIndicator())
            : _notFound
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Contact not found.'),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () {
                        if (context.canPop()) {
                          context.pop();
                        } else {
                          context.go(AppRoutes.contacts);
                        }
                      },
                      child: const Text('Go back'),
                    ),
                  ],
                ),
              )
            : Form(
                key: _formKey,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (formState.errorMessage != null) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            formState.errorMessage!,
                            style: TextStyle(
                              color: Theme.of(
                                context,
                              ).colorScheme.onErrorContainer,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      Text(
                        'Required information',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _nameController,
                        textInputAction: TextInputAction.next,
                        textCapitalization: TextCapitalization.words,
                        enabled: !formState.isSubmitting,
                        decoration: const InputDecoration(
                          labelText: 'Full name *',
                          hintText: 'e.g. Emily Johnson',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                        validator: ContactValidators.validateName,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        enabled: !formState.isSubmitting,
                        decoration: const InputDecoration(
                          labelText: 'Email *',
                          hintText: 'e.g. emily@example.com',
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                        validator: ContactValidators.validateEmail,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        enabled: !formState.isSubmitting,
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(
                            RegExp(r'[+\d\s\-]'),
                          ),
                          LengthLimitingTextInputFormatter(14),
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Phone *',
                          hintText: 'e.g. +91 9876543210 or 9876543210',
                          helperText: '10-digit Indian mobile number (optional +91)',
                          prefixIcon: Icon(Icons.phone_outlined),
                        ),
                        validator: ContactValidators.validatePhone,
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'Work & address (optional)',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _companyController,
                        textInputAction: TextInputAction.next,
                        enabled: !formState.isSubmitting,
                        decoration: const InputDecoration(
                          labelText: 'Company',
                          prefixIcon: Icon(Icons.business_outlined),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _titleController,
                        textInputAction: TextInputAction.next,
                        enabled: !formState.isSubmitting,
                        decoration: const InputDecoration(
                          labelText: 'Job title',
                          prefixIcon: Icon(Icons.badge_outlined),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _streetController,
                        textInputAction: TextInputAction.next,
                        enabled: !formState.isSubmitting,
                        decoration: const InputDecoration(
                          labelText: 'Street address',
                          prefixIcon: Icon(Icons.home_outlined),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _cityController,
                              textInputAction: TextInputAction.next,
                              enabled: !formState.isSubmitting,
                              decoration: const InputDecoration(
                                labelText: 'City',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextFormField(
                              controller: _stateController,
                              textInputAction: TextInputAction.next,
                              enabled: !formState.isSubmitting,
                              decoration: const InputDecoration(
                                labelText: 'State',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _countryController,
                        textInputAction: TextInputAction.done,
                        enabled: !formState.isSubmitting,
                        onFieldSubmitted: (_) => _onSave(),
                        decoration: const InputDecoration(
                          labelText: 'Country',
                          prefixIcon: Icon(Icons.public_outlined),
                        ),
                      ),
                      const SizedBox(height: 28),
                      FilledButton.icon(
                        onPressed: formState.isSubmitting ? null : _onSave,
                        icon: formState.isSubmitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.save_outlined),
                        label: Text(
                          formState.isSubmitting
                              ? 'Saving...'
                              : widget.isEditing
                              ? 'Save changes'
                              : 'Create contact',
                        ),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
