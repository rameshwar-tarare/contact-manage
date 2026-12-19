import 'package:contactmanager/core/utils/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ContactValidators.validateName', () {
    test('rejects empty and whitespace-only names', () {
      expect(ContactValidators.validateName(''), isNotNull);
      expect(ContactValidators.validateName('   '), isNotNull);
      expect(ContactValidators.validateName(null), isNotNull);
    });

    test('rejects single character and overly long names', () {
      expect(ContactValidators.validateName('A'), isNotNull);
      expect(ContactValidators.validateName('A' * 101), isNotNull);
    });

    test('accepts valid names including Unicode', () {
      expect(ContactValidators.validateName('Emily Johnson'), isNull);
      expect(ContactValidators.validateName('José García'), isNull);
      expect(ContactValidators.validateName('अमित शर्मा'), isNull);
    });
  });

  group('ContactValidators.validateEmail', () {
    test('rejects invalid emails', () {
      expect(ContactValidators.validateEmail(''), isNotNull);
      expect(ContactValidators.validateEmail('not-an-email'), isNotNull);
      expect(ContactValidators.validateEmail('foo@bar'), isNotNull);
      expect(ContactValidators.validateEmail('foo@.com'), isNotNull);
    });

    test('accepts valid emails', () {
      expect(ContactValidators.validateEmail('emily@example.com'), isNull);
      expect(ContactValidators.validateEmail('user.name+tag@sub.domain.co'), isNull);
    });
  });

  group('ContactValidators.validatePhone', () {
    test('rejects invalid phone numbers', () {
      expect(ContactValidators.validatePhone(''), isNotNull);
      expect(ContactValidators.validatePhone('12345'), isNotNull);
      expect(ContactValidators.validatePhone('5876543210'), isNotNull); // starts with 5
      expect(ContactValidators.validatePhone('0987654321'), isNotNull); // starts with 0
      expect(ContactValidators.validatePhone('987654321'), isNotNull); // 9 digits
      expect(ContactValidators.validatePhone('98765432101'), isNotNull); // 11 digits
      expect(ContactValidators.validatePhone('+1 9876543210'), isNotNull); // non-Indian code
      expect(ContactValidators.validatePhone('+91  9876543210'), isNotNull); // double space
      expect(ContactValidators.validatePhone('+91 98765-43210'), isNotNull); // hyphen inside 10 digits
      expect(ContactValidators.validatePhone('abc-def-ghij'), isNotNull);
    });

    test('accepts valid Indian mobile number formats', () {
      expect(ContactValidators.validatePhone('9876543210'), isNull);
      expect(ContactValidators.validatePhone('6123456789'), isNull);
      expect(ContactValidators.validatePhone('+919876543210'), isNull);
      expect(ContactValidators.validatePhone('+91 9876543210'), isNull);
      expect(ContactValidators.validatePhone('+91-9876543210'), isNull);
    });
  });

  group('Helpers', () {
    test('splitFullName handles empty, single, and multi-word names', () {
      expect(ContactValidators.splitFullName(''), (firstName: '', lastName: ''));
      expect(
        ContactValidators.splitFullName('Cher'),
        (firstName: 'Cher', lastName: ''),
      );
      expect(
        ContactValidators.splitFullName('Mary Jane Watson'),
        (firstName: 'Mary', lastName: 'Jane Watson'),
      );
    });

    test('extractInitials handles empty, multi-word, and emoji safely', () {
      expect(ContactValidators.extractInitials(''), '?');
      expect(ContactValidators.extractInitials('Emily'), 'E');
      expect(ContactValidators.extractInitials('Emily Johnson'), 'EJ');
      expect(ContactValidators.extractInitials('🚀 Rocket'), '🚀R');
    });
  });
}
