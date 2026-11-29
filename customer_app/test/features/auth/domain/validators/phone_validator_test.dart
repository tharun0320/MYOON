import 'package:flutter_test/flutter_test.dart';
import 'package:wearnow_customer/features/auth/domain/validators/phone_validator.dart';

void main() {
  group('PhoneValidator.normalize', () {
    test('handles empty and whitespace strings', () {
      expect(PhoneValidator.normalize(''), '');
      expect(PhoneValidator.normalize('   '), '');
    });

    test('strips spaces, dashes, parentheses and special characters', () {
      expect(PhoneValidator.normalize('98765 43210'), '9876543210');
      expect(PhoneValidator.normalize('98765-43210'), '9876543210');
      expect(PhoneValidator.normalize('(987) 654-3210'), '9876543210');
    });

    test(
      'strips leading +91 or 91 country code when pasted with 10 digits',
      () {
        expect(PhoneValidator.normalize('+919876543210'), '9876543210');
        expect(PhoneValidator.normalize('+91 98765 43210'), '9876543210');
        expect(PhoneValidator.normalize('919876543210'), '9876543210');
      },
    );

    test('strips leading 0 when pasted with 10 digits (11 digits total)', () {
      expect(PhoneValidator.normalize('09876543210'), '9876543210');
      expect(PhoneValidator.normalize('0 98765 43210'), '9876543210');
    });

    test('truncates strings longer than 10 digits', () {
      expect(PhoneValidator.normalize('987654321012345'), '9876543210');
    });
  });

  group('PhoneValidator.validate & isValid', () {
    test('rejects empty input', () {
      expect(PhoneValidator.validate(''), 'Enter your mobile number');
      expect(PhoneValidator.isValid(''), isFalse);
    });

    test('rejects inputs shorter than 10 digits', () {
      expect(
        PhoneValidator.validate('98765'),
        'Enter a 10-digit mobile number',
      );
      expect(PhoneValidator.isValid('98765'), isFalse);
      expect(
        PhoneValidator.validate('987654321'),
        'Enter a 10-digit mobile number',
      );
      expect(PhoneValidator.isValid('987654321'), isFalse);
    });

    test('rejects invalid leading digits (1-5 in India)', () {
      for (final startDigit in [0, 1, 2, 3, 4, 5]) {
        final phone = '${startDigit}876543210';
        expect(
          PhoneValidator.validate(phone),
          'Enter a valid mobile number starting with 6, 7, 8, 9',
          reason: 'Phone starting with $startDigit should be rejected',
        );
        expect(PhoneValidator.isValid(phone), isFalse);
      }
    });

    test('accepts valid 10-digit numbers starting with 6, 7, 8, 9', () {
      for (final startDigit in [6, 7, 8, 9]) {
        final phone = '${startDigit}876543210';
        expect(PhoneValidator.validate(phone), isNull);
        expect(PhoneValidator.isValid(phone), isTrue);
      }
    });

    test('validates formatted and pasted inputs correctly', () {
      expect(PhoneValidator.isValid('+91 98765 43210'), isTrue);
      expect(PhoneValidator.isValid('098765 43210'), isTrue);
      expect(PhoneValidator.isValid('+91 58765 43210'), isFalse);
    });
  });

  group('PhoneValidator.formatDisplay', () {
    test('formats 10 digits into 5-5 split', () {
      expect(PhoneValidator.formatDisplay('9876543210'), '98765 43210');
      expect(PhoneValidator.formatDisplay('98765'), '98765');
      expect(PhoneValidator.formatDisplay('987'), '987');
    });
  });
}
