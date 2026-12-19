 /// Validation and formatting helpers shared across domain and presentation.
class ContactValidators {
  ContactValidators._();

  static final RegExp _emailRegex = RegExp(
    r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$',
  );

  /// Validates Indian mobile numbers: optional `+91` (with optional space or
  /// hyphen), followed by 10 digits starting with 6, 7, 8, or 9.
  static final RegExp _indianPhoneRegex = RegExp(
    r'^(?:\+91[\s-]?)?[6-9][0-9]{9}$',
  );

  static String? validateName(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Name is required.';
    }
    if (trimmed.length < 2) {
      return 'Name must be at least 2 characters.';
    }
    if (trimmed.length > 100) {
      return 'Name must be 100 characters or fewer.';
    }
    return null;
  }

  static String? validateEmail(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Email is required.';
    }
    if (trimmed.length > 254 || !_emailRegex.hasMatch(trimmed)) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  static String? validatePhone(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) {
      return 'Phone number is required.';
    }
    if (!_indianPhoneRegex.hasMatch(trimmed)) {
      return 'Enter a valid Indian mobile number (e.g. +91 9876543210).';
    }
    return null;
  }

  /// Splits a full name into `(firstName, lastName)` without dropping extra parts.
  static ({String firstName, String lastName}) splitFullName(String fullName) {
    final parts = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return (firstName: '', lastName: '');
    }
    if (parts.length == 1) {
      return (firstName: parts.first, lastName: '');
    }
    return (
      firstName: parts.first,
      lastName: parts.sublist(1).join(' '),
    );
  }

  /// Extracts up to two uppercase initials safely for Unicode/emoji strings.
  static String extractInitials(String fullName) {
    final words = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) {
      return '?';
    }
    final first = String.fromCharCode(words.first.runes.first).toUpperCase();
    if (words.length == 1) {
      return first;
    }
    final last = String.fromCharCode(words.last.runes.first).toUpperCase();
    return '$first$last';
  }
}
