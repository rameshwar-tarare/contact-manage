/// Validation and formatting helpers shared across domain and presentation.
class ContactValidators {
  ContactValidators._();

  static final RegExp _emailRegex = RegExp(
    r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$',
  );

  /// Allows optional leading `+`, digits, spaces, parentheses, dots, hyphens.
  static final RegExp _phoneAllowedCharsRegex = RegExp(r'^\+?[\d\s().\-]+$');
  static final RegExp _consecutivePunctuationRegex = RegExp(r'[\-.]{2,}');
  static final RegExp _digitsOnlyRegex = RegExp(r'\d');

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
    if (trimmed.contains('+') && !trimmed.startsWith('+')) {
      return 'The + sign is only allowed at the start.';
    }
    if (!_phoneAllowedCharsRegex.hasMatch(trimmed)) {
      return 'Only digits, spaces, -, ., (), and a single leading + are allowed.';
    }
    if (_consecutivePunctuationRegex.hasMatch(trimmed)) {
      return 'Enter a valid phone number without repeated separators.';
    }
    final openParens = '('.allMatches(trimmed).length;
    final closeParens = ')'.allMatches(trimmed).length;
    if (openParens != closeParens || trimmed.contains('()')) {
      return 'Parentheses in phone number are not properly matched.';
    }
    final digits = _digitsOnlyRegex.allMatches(trimmed).map((m) => m.group(0)!).join();
    if (digits.length < 10 || digits.length > 15) {
      return 'Enter a valid phone number (10–15 digits).';
    }
    // Reject obvious placeholder numbers like 0000000000 or 1111111111.
    if (digits.split('').toSet().length == 1) {
      return 'Enter a real phone number, not repeated digits.';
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
