import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/widgets/app_text_field.dart';

void main() {
  group('Validators.required', () {
    test('rejects null and blank values', () {
      expect(Validators.required(null), 'This field is required');
      expect(Validators.required('   ', field: 'Title'), 'Title is required');
    });

    test('accepts text and applies max', () {
      expect(Validators.required('Goa', field: 'Title', max: 3), isNull);
      expect(Validators.required('Goa!', field: 'Title', max: 3),
          'Title must be 3 characters or fewer');
    });
  });

  group('Validators.maxLength', () {
    test('ignores surrounding spaces and a null max', () {
      expect(Validators.maxLength('  abc  ', 3), isNull);
      expect(Validators.maxLength('abcd', 3), 'This field must be 3 characters or fewer');
      expect(Validators.maxLength('a' * 1000, null), isNull);
      expect(Validators.maxLength(null, 3), isNull);
    });
  });

  group('Validators.currency', () {
    test('requires a value unless allowEmpty', () {
      expect(Validators.currency(''), 'Currency is required');
      expect(Validators.currency(' ', allowEmpty: true), isNull);
    });

    test('accepts three letters in any case', () {
      expect(Validators.currency('INR'), isNull);
      expect(Validators.currency('inr'), isNull);
    });

    test('rejects anything else', () {
      expect(Validators.currency('IN1'), '3 letters, e.g. INR');
      expect(Validators.currency('INRR'), '3 letters, e.g. INR');
    });
  });

  group('Validators.email', () {
    test('requires a value', () {
      expect(Validators.email(null), 'Email is required');
      expect(Validators.email('  '), 'Email is required');
    });

    test('accepts a normal address and rejects malformed ones', () {
      expect(Validators.email('traveler.one@mail.example.com'), isNull);
      expect(Validators.email('traveler'), 'Enter a valid email address');
      expect(Validators.email('traveler@example'), 'Enter a valid email address');
    });
    test('accepts every address the server accepts, after trimming', () {
      expect(Validators.email('maya+trips@gmail.com'), isNull);
      expect(Validators.email('a@b.photography'), isNull);
      expect(Validators.email('maya@mail.com '), isNull);
    });
    test('rejects what the server rejects', () {
      expect(Validators.email('a@b'), 'Enter a valid email address');
      expect(Validators.email('a b@c.com'), 'Enter a valid email address');
      // 255 characters: one over the server's 254 limit.
      expect(Validators.email('${'a' * 246}@mail.com'), 'Enter a valid email address');
    });
  });
  group('username', () {
    test('is limited to the server\'s 50 characters', () {
      expect(Validators.required('a' * 50, field: 'Username', max: 50), isNull);
      expect(Validators.required('a' * 51, field: 'Username', max: 50),
          'Username must be 50 characters or fewer');
    });
  });
  group('Validators.amount', () {
    test('accepts a decimal comma but not a thousands separator', () {
      expect(Validators.amount('12,50'), isNull);
      expect(Validators.amount('1,000'), 'Enter a valid amount');
    });
    test('rejects NaN, zero unless allowZero, and blank unless allowEmpty', () {
      expect(Validators.amount('NaN'), 'Enter a valid amount');
      expect(Validators.amount('Infinity'), 'Enter a valid amount');
      expect(Validators.amount('0'), 'Enter a valid amount');
      expect(Validators.amount('0', allowZero: true), isNull);
      expect(Validators.amount(''), 'Enter a valid amount');
      expect(Validators.amount('', allowEmpty: true), isNull);
      expect(Validators.amount('-1'), 'Enter a valid amount');
    });
    test('matches the server\'s 1e12 upper bound', () {
      expect(Validators.amount('1000000000000'), isNull);
      expect(Validators.amount('1000000000001'), 'Amount is too large');
    });
  });

  group('Validators.password', () {
    test('needs at least 8 characters', () {
      expect(Validators.password(null), 'Password must be at least 8 characters');
      expect(Validators.password('1234567'), 'Password must be at least 8 characters');
      expect(Validators.password('12345678'), isNull);
    });

    test('limits the UTF-8 size to 72 bytes', () {
      expect(Validators.password('a' * 72), isNull);
      // 37 characters, but 74 bytes: bcrypt would silently ignore the end.
      expect(Validators.password('é' * 37), 'Password is too long (72 characters at most)');
    });
  });

  group('Validators.minLength', () {
    test('compares the raw length', () {
      expect(Validators.minLength('abc', 4, field: 'Code'), 'Code must be at least 4 characters');
      expect(Validators.minLength('abcd', 4), isNull);
      expect(Validators.minLength(null, 1), 'This field must be at least 1 characters');
    });
  });
}
