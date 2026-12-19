import 'package:equatable/equatable.dart';

import '../../core/error/failure.dart';
import 'contact.dart';

/// Metadata describing the result of a remote page fetch or search sync.
class RemoteSyncResult extends Equatable {
  const RemoteSyncResult({
    required this.totalRemote,
    required this.fetchedCount,
    required this.hasMore,
    this.isFromCache = false,
    this.failure,
  });

  final int totalRemote;
  final int fetchedCount;
  final bool hasMore;
  final bool isFromCache;
  final Failure? failure;

  bool get isSuccess => failure == null;

  @override
  List<Object?> get props => [
    totalRemote,
    fetchedCount,
    hasMore,
    isFromCache,
    failure,
  ];
}

/// Input payload for creating or updating a contact from the UI form.
class ContactInput extends Equatable {
  const ContactInput({
    required this.fullName,
    required this.email,
    required this.phone,
    this.companyName = '',
    this.companyTitle = '',
    this.city = '',
    this.street = '',
    this.state = '',
    this.country = '',
  });

  final String fullName;
  final String email;
  final String phone;
  final String companyName;
  final String companyTitle;
  final String city;
  final String street;
  final String state;
  final String country;

  @override
  List<Object?> get props => [
    fullName,
    email,
    phone,
    companyName,
    companyTitle,
    city,
    street,
    state,
    country,
  ];
}

/// Outcome wrapper used by repository mutations so UI knows whether the
/// operation synced immediately or was queued for later.
class MutationResult extends Equatable {
  const MutationResult({
    this.contact,
    this.queuedOffline = false,
    this.failure,
  });

  final Contact? contact;
  final bool queuedOffline;
  final Failure? failure;

  bool get isSavedLocally => failure == null || queuedOffline;

  @override
  List<Object?> get props => [contact, queuedOffline, failure];
}
