import 'package:equatable/equatable.dart';

/// Per-contact synchronization status stored locally.
enum SyncStatus {
  synced,
  pending,
  failed;

  String get storageValue => name;

  static SyncStatus fromStorage(String? raw) {
    return switch (raw) {
      'pending' => SyncStatus.pending,
      'failed' => SyncStatus.failed,
      _ => SyncStatus.synced,
    };
  }
}

/// Sort options supported by the contacts list query.
enum ContactSortOption {
  defaultOrder('Default'),
  nameAsc('Name (A–Z)'),
  nameDesc('Name (Z–A)'),
  cityAsc('City (A–Z)');

  const ContactSortOption(this.label);

  final String label;
}

/// Immutable domain entity representing a contact.
class Contact extends Equatable {
  const Contact({
    required this.id,
    this.remoteId,
    required this.firstName,
    this.lastName = '',
    this.email = '',
    this.phone = '',
    this.imageUrl = '',
    this.username = '',
    this.age,
    this.gender = '',
    this.birthDate = '',
    this.companyName = '',
    this.companyTitle = '',
    this.department = '',
    this.street = '',
    this.city = '',
    this.state = '',
    this.postalCode = '',
    this.country = '',
    this.university = '',
    this.syncStatus = SyncStatus.synced,
    this.isDeleted = false,
    this.isLocalOnly = false,
    required this.updatedAt,
  });

  /// Stable local primary key. Negative for contacts created offline before sync.
  final int id;

  /// Server-assigned ID once known. Kept separate from [id] because DummyJSON
  /// returns the same simulated ID for every POST /users/add request.
  final int? remoteId;

  final String firstName;
  final String lastName;
  final String email;
  final String phone;
  final String imageUrl;
  final String username;
  final int? age;
  final String gender;
  final String birthDate;
  final String companyName;
  final String companyTitle;
  final String department;
  final String street;
  final String city;
  final String state;
  final String postalCode;
  final String country;
  final String university;
  final SyncStatus syncStatus;
  final bool isDeleted;

  /// True for contacts created locally so pull-to-refresh preserves them
  /// despite DummyJSON not persisting mutations server-side.
  final bool isLocalOnly;

  final DateTime updatedAt;

  String get fullName {
    final combined = '$firstName $lastName'.trim();
    return combined.isEmpty ? 'Unnamed Contact' : combined;
  }

  String get displayEmail => email.trim().isEmpty ? 'No email' : email.trim();

  String get displayPhone => phone.trim().isEmpty ? 'No phone' : phone.trim();

  String get formattedAddress {
    final parts = [street, city, state, postalCode, country]
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return parts.join(', ');
  }

  Contact copyWith({
    int? id,
    int? remoteId,
    bool clearRemoteId = false,
    String? firstName,
    String? lastName,
    String? email,
    String? phone,
    String? imageUrl,
    String? username,
    int? age,
    bool clearAge = false,
    String? gender,
    String? birthDate,
    String? companyName,
    String? companyTitle,
    String? department,
    String? street,
    String? city,
    String? state,
    String? postalCode,
    String? country,
    String? university,
    SyncStatus? syncStatus,
    bool? isDeleted,
    bool? isLocalOnly,
    DateTime? updatedAt,
  }) {
    return Contact(
      id: id ?? this.id,
      remoteId: clearRemoteId ? null : (remoteId ?? this.remoteId),
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      imageUrl: imageUrl ?? this.imageUrl,
      username: username ?? this.username,
      age: clearAge ? null : (age ?? this.age),
      gender: gender ?? this.gender,
      birthDate: birthDate ?? this.birthDate,
      companyName: companyName ?? this.companyName,
      companyTitle: companyTitle ?? this.companyTitle,
      department: department ?? this.department,
      street: street ?? this.street,
      city: city ?? this.city,
      state: state ?? this.state,
      postalCode: postalCode ?? this.postalCode,
      country: country ?? this.country,
      university: university ?? this.university,
      syncStatus: syncStatus ?? this.syncStatus,
      isDeleted: isDeleted ?? this.isDeleted,
      isLocalOnly: isLocalOnly ?? this.isLocalOnly,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  List<Object?> get props => [
    id,
    remoteId,
    firstName,
    lastName,
    email,
    phone,
    imageUrl,
    username,
    age,
    gender,
    birthDate,
    companyName,
    companyTitle,
    department,
    street,
    city,
    state,
    postalCode,
    country,
    university,
    syncStatus,
    isDeleted,
    isLocalOnly,
    updatedAt,
  ];
}
