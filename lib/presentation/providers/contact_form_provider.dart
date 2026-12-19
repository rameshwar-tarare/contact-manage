import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/contact.dart';
import '../../domain/entities/contact_results.dart';
import 'di_providers.dart';

class ContactFormState extends Equatable {
  const ContactFormState({
    this.isSubmitting = false,
    this.errorMessage,
  });

  final bool isSubmitting;
  final String? errorMessage;

  ContactFormState copyWith({
    bool? isSubmitting,
    String? errorMessage,
    bool clearError = false,
  }) {
    return ContactFormState(
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [isSubmitting, errorMessage];
}

final contactFormControllerProvider =
    NotifierProvider.autoDispose<ContactFormController, ContactFormState>(
      ContactFormController.new,
    );

class ContactFormController extends AutoDisposeNotifier<ContactFormState> {
  @override
  ContactFormState build() => const ContactFormState();

  /// Submits create or edit with a synchronous guard preventing double-tap duplicates.
  Future<MutationResult?> submit({
    required int? existingContactId,
    required ContactInput input,
  }) async {
    if (state.isSubmitting) {
      return null;
    }
    state = state.copyWith(isSubmitting: true, clearError: true);

    try {
      final result = existingContactId == null
          ? await ref.read(createContactUseCaseProvider).call(input)
          : await ref
                .read(updateContactUseCaseProvider)
                .call(existingContactId, input);

      if (!result.isSavedLocally) {
        state = state.copyWith(
          isSubmitting: false,
          errorMessage: result.failure?.message ?? 'Unable to save contact.',
        );
        return result;
      }

      state = state.copyWith(isSubmitting: false, clearError: true);
      return result;
    } catch (e) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Failed to save contact: $e',
      );
      return null;
    }
  }

  Future<Contact?> loadExisting(int id) {
    return ref.read(contactRepositoryProvider).getLocalContactById(id);
  }
}
