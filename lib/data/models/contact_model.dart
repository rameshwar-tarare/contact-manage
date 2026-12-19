import 'package:equatable/equatable.dart';

import '../../domain/entities/contact.dart';

/// Immutable data-layer model with JSON and SQLite mapping.
class ContactModel extends Equatable {
  const ContactModel({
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

  final int id;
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
  final bool isLocalOnly;
  final DateTime updatedAt;

  /// Parses a DummyJSON user object safely, tolerating missing/null fields.
  factory ContactModel.fromJson(
    Map<String, dynamic> json, {
    DateTime? updatedAt,
  }) {
    final company = json['company'] is Map<String, dynamic>
        ? json['company'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final address = json['address'] is Map<String, dynamic>
        ? json['address'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final rawId = json['id'];
    final id = rawId is int ? rawId : int.tryParse('$rawId') ?? 0;
    final rawAge = json['age'];
    final age = rawAge is int ? rawAge : int.tryParse('$rawAge');

    return ContactModel(
      id: id,
      remoteId: id > 0 ? id : null,
      firstName: _asString(json['firstName']),
      lastName: _asString(json['lastName']),
      email: _asString(json['email']),
      phone: _asString(json['phone']),
      imageUrl: _asString(json['image']),
      username: _asString(json['username']),
      age: age,
      gender: _asString(json['gender']),
      birthDate: _asString(json['birthDate']),
      companyName: _asString(company['name']),
      companyTitle: _asString(company['title']),
      department: _asString(company['department']),
      street: _asString(address['address']),
      city: _asString(address['city']),
      state: _asString(address['state']),
      postalCode: _asString(address['postalCode']),
      country: _asString(address['country']),
      university: _asString(json['university']),
      syncStatus: SyncStatus.synced,
      isDeleted: false,
      isLocalOnly: false,
      updatedAt: updatedAt ?? DateTime.now().toUtc(),
    );
  }

  /// Serializes this contact for DummyJSON create/update endpoints.
  Map<String, dynamic> toJson() {
    return {
      'firstName': firstName,
      'lastName': lastName,
      'email': email,
      'phone': phone,
      if (companyName.isNotEmpty || companyTitle.isNotEmpty)
        'company': {
          'name': companyName,
          'title': companyTitle,
          if (department.isNotEmpty) 'department': department,
        },
      if (street.isNotEmpty ||
          city.isNotEmpty ||
          state.isNotEmpty ||
          country.isNotEmpty)
        'address': {
          'address': street,
          'city': city,
          'state': state,
          'country': country,
          if (postalCode.isNotEmpty) 'postalCode': postalCode,
        },
    };
  }

  factory ContactModel.fromDbMap(Map<String, Object?> map) {
    final updatedMs = map['updated_at'] as int? ?? 0;
    return ContactModel(
      id: map['id'] as int,
      remoteId: map['remote_id'] as int?,
      firstName: (map['first_name'] as String?) ?? '',
      lastName: (map['last_name'] as String?) ?? '',
      email: (map['email'] as String?) ?? '',
      phone: (map['phone'] as String?) ?? '',
      imageUrl: (map['image_url'] as String?) ?? '',
      username: (map['username'] as String?) ?? '',
      age: map['age'] as int?,
      gender: (map['gender'] as String?) ?? '',
      birthDate: (map['birth_date'] as String?) ?? '',
      companyName: (map['company_name'] as String?) ?? '',
      companyTitle: (map['company_title'] as String?) ?? '',
      department: (map['department'] as String?) ?? '',
      street: (map['street'] as String?) ?? '',
      city: (map['city'] as String?) ?? '',
      state: (map['state'] as String?) ?? '',
      postalCode: (map['postal_code'] as String?) ?? '',
      country: (map['country'] as String?) ?? '',
      university: (map['university'] as String?) ?? '',
      syncStatus: SyncStatus.fromStorage(map['sync_status'] as String?),
      isDeleted: (map['is_deleted'] as int? ?? 0) == 1,
      isLocalOnly: (map['is_local_only'] as int? ?? 0) == 1,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(updatedMs, isUtc: true),
    );
  }

  Map<String, Object?> toDbMap() {
    final fullNameNormalized = '$firstName $lastName'.trim().toLowerCase();
    return {
      'id': id,
      'remote_id': remoteId,
      'first_name': firstName,
      'last_name': lastName,
      'full_name_lower': fullNameNormalized,
      'email': email,
      'email_lower': email.trim().toLowerCase(),
      'phone': phone,
      'image_url': imageUrl,
      'username': username,
      'age': age,
      'gender': gender,
      'birth_date': birthDate,
      'company_name': companyName,
      'company_title': companyTitle,
      'department': department,
      'street': street,
      'city': city,
      'state': state,
      'postal_code': postalCode,
      'country': country,
      'university': university,
      'sync_status': syncStatus.storageValue,
      'is_deleted': isDeleted ? 1 : 0,
      'is_local_only': isLocalOnly ? 1 : 0,
      'updated_at': updatedAt.toUtc().millisecondsSinceEpoch,
    };
  }

  Contact toEntity() {
    return Contact(
      id: id,
      remoteId: remoteId,
      firstName: firstName,
      lastName: lastName,
      email: email,
      phone: phone,
      imageUrl: imageUrl,
      username: username,
      age: age,
      gender: gender,
      birthDate: birthDate,
      companyName: companyName,
      companyTitle: companyTitle,
      department: department,
      street: street,
      city: city,
      state: state,
      postalCode: postalCode,
      country: country,
      university: university,
      syncStatus: syncStatus,
      isDeleted: isDeleted,
      isLocalOnly: isLocalOnly,
      updatedAt: updatedAt,
    );
  }

  factory ContactModel.fromEntity(Contact entity) {
    return ContactModel(
      id: entity.id,
      remoteId: entity.remoteId,
      firstName: entity.firstName,
      lastName: entity.lastName,
      email: entity.email,
      phone: entity.phone,
      imageUrl: entity.imageUrl,
      username: entity.username,
      age: entity.age,
      gender: entity.gender,
      birthDate: entity.birthDate,
      companyName: entity.companyName,
      companyTitle: entity.companyTitle,
      department: entity.department,
      street: entity.street,
      city: entity.city,
      state: entity.state,
      postalCode: entity.postalCode,
      country: entity.country,
      university: entity.university,
      syncStatus: entity.syncStatus,
      isDeleted: entity.isDeleted,
      isLocalOnly: entity.isLocalOnly,
      updatedAt: entity.updatedAt,
    );
  }

  static String _asString(Object? value) {
    if (value == null) return '';
    return value.toString().trim();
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

/// Paginated API response returned by DummyJSON `/users` and `/users/search`.
class RemoteUsersPage extends Equatable {
  const RemoteUsersPage({
    required this.users,
    required this.total,
    required this.skip,
    required this.limit,
  });

  final List<ContactModel> users;
  final int total;
  final int skip;
  final int limit;

  bool get hasMore => (skip + users.length) < total;

  factory RemoteUsersPage.fromJson(Map<String, dynamic> json) {
    final rawUsers = json['users'];
    final users = <ContactModel>[];
    if (rawUsers is List) {
      for (final item in rawUsers) {
        if (item is Map<String, dynamic>) {
          users.add(ContactModel.fromJson(item));
        }
      }
    }
    final total = json['total'] is int ? json['total'] as int : users.length;
    final skip = json['skip'] is int ? json['skip'] as int : 0;
    final limit = json['limit'] is int ? json['limit'] as int : users.length;

    return RemoteUsersPage(
      users: users,
      total: total,
      skip: skip,
      limit: limit,
    );
  }

  @override
  List<Object?> get props => [users, total, skip, limit];
}
