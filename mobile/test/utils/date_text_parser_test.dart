import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/utils/date_text_parser.dart';

DateTime d(int y, int m, int day) => DateTime.utc(y, m, day);

void main() {
  group('findDates', () {
    test('reads dd/MM/yyyy, dd-MM-yyyy and dd.MM.yyyy', () {
      final dates = findDates(['25/12/2031', '25-12-2031', '25.12.2031']);
      expect(dates.map((e) => e.date), [d(2031, 12, 25), d(2031, 12, 25), d(2031, 12, 25)]);
      expect(dates.any((e) => e.ambiguous), isFalse);
    });

    test('reads yyyy-MM-dd', () {
      expect(findDates(['Valid 2031-03-12']).single.date, d(2031, 3, 12));
    });

    test('reads month names in both orders', () {
      expect(findDates(['12 Mar 2031']).single.date, d(2031, 3, 12));
      expect(findDates(['12 MARCH 2031']).single.date, d(2031, 3, 12));
      expect(findDates(['Mar 12, 2031']).single.date, d(2031, 3, 12));
      expect(findDates(['March 3rd, 2031']).single.date, d(2031, 3, 3));
    });

    test('reads a passport style bilingual month', () {
      expect(findDates(['12 MAR/MARS 31']).single.date, d(2031, 3, 12));
    });

    test('two-digit years mean 20xx', () {
      expect(findDates(['12/03/31']).first.date, d(2031, 3, 12));
      expect(findDates(['12 Mar 31']).single.date, d(2031, 3, 12));
    });

    test('returns both readings when day and month are 12 or less', () {
      final dates = findDates(['03/04/2031']);
      expect(dates.map((e) => e.date), [d(2031, 4, 3), d(2031, 3, 4)]);
      expect(dates.every((e) => e.ambiguous), isTrue);
    });

    test('puts the month-first reading first when asked', () {
      final dates = findDates(['03/04/2031'], dayFirst: false);
      expect(dates.map((e) => e.date), [d(2031, 3, 4), d(2031, 4, 3)]);
    });

    test('is not ambiguous when only one reading is a real date', () {
      final dates = findDates(['25/04/2031']);
      expect(dates.single.date, d(2031, 4, 25));
      expect(dates.single.ambiguous, isFalse);
    });

    test('same day and month is a single reading', () {
      expect(findDates(['05/05/2031']).length, 1);
    });

    test('ignores impossible dates and years far from now', () {
      expect(findDates(['31/02/2031', '12/12/1850', '45/13/2031']), isEmpty);
    });

    test('finds nothing in text without dates', () {
      expect(findDates(['PASSPORT', 'Type P', 'No. 12345678']), isEmpty);
    });

    test('keeps the line each date came from', () {
      final dates = findDates(['nothing', 'Expiry 12 Mar 2031']);
      expect(dates.single.lineIndex, 1);
    });
  });

  group('passport MRZ', () {
    // Specimen line 2 from ICAO 9303 (expiry 12 Apr 2012, check digit 6).
    const valid = 'L898902C36UTO7408122F1204159ZE184226B<<<<<10';

    test('check digit rule', () {
      expect(mrzCheckDigitValid('120415', '9'), isTrue);
      expect(mrzCheckDigitValid('120415', '8'), isFalse);
      expect(mrzCheckDigitValid('740812', '2'), isTrue);
    });

    test('reads the expiry when the check digit passes', () {
      final dates = findDates(['P<UTOERIKSSON<<ANNA<MARIA<<<<<<<<<<<<<<<<<<<', valid]);
      expect(dates.single.fromMrz, isTrue);
      expect(dates.single.date, d(2012, 4, 15));
    });

    test('tolerates spaces and lower case from text recognition', () {
      final spaced = valid.toLowerCase().replaceAll('<<<<<', '<< <<<');
      expect(findDates([spaced]).single.date, d(2012, 4, 15));
    });

    test('rejects a line whose check digit fails', () {
      final bad = valid.replaceRange(27, 28, '5');
      expect(findDates([bad]), isEmpty);
    });
  });

  group('suggestExpiry', () {
    final today = d(2026, 6, 1);

    test('prefers the date next to an expiry keyword', () {
      final result = suggestExpiry([
        'Date of issue 01/06/2021',
        'Date of expiry 31/05/2031',
        'Date of birth 14/02/1990',
        'Other 15/08/2040',
      ], today);
      expect(result.first.date, d(2031, 5, 31));
    });

    test('takes the date from the line below a label', () {
      final result = suggestExpiry(['Valid until', '12 MAR 2031', 'Issued', '02 FEB 2021'], today);
      expect(result.first.date, d(2031, 3, 12));
      expect(result.any((c) => c.date == d(2021, 2, 2)), isFalse);
    });

    test('leaves out birth and issue dates', () {
      final result = suggestExpiry(['Born 14/02/1990', 'Issued 01/06/2021'], today);
      expect(result, isEmpty);
    });

    test('without a keyword, offers the latest future date first and skips past ones', () {
      final result = suggestExpiry(['03/03/2020', '10/10/2029', '05/05/2027'], today);
      expect(result.map((c) => c.date), [d(2029, 10, 10), d(2027, 5, 5)]);
    });

    test('shows both readings of an ambiguous date as separate candidates', () {
      final result = suggestExpiry(['Expires 03/04/2031'], today);
      expect(result.map((c) => c.date), [d(2031, 4, 3), d(2031, 3, 4)]);
      expect(result.every((c) => c.ambiguous), isTrue);
    });

    test('a verified MRZ date ranks first', () {
      final result = suggestExpiry([
        'Valid until 01/01/2040',
        'L898902C36UTO7408122F2604159ZE184226B<<<<<10',
      ], today);
      // The check digit does not match the changed expiry, so only the keyword date remains.
      expect(result.single.date, d(2040, 1, 1));
      final valid = suggestExpiry([
        'Valid until 01/01/2040',
        'L898902C36UTO7408122F1204159ZE184226B<<<<<10',
      ], d(2010, 1, 1));
      expect(valid.first.date, d(2012, 4, 15));
    });

    test('returns at most three candidates', () {
      final result = suggestExpiry(['01/01/2030', '01/01/2031', '01/01/2032', '01/01/2033'], today);
      expect(result.length, 3);
    });

    test('returns nothing when there are no dates', () {
      expect(suggestExpiry(['hello', 'world'], today), isEmpty);
    });
  });

  group('isDayFirstLocale', () {
    test('US English is month first, most others are day first', () {
      expect(isDayFirstLocale('en_US'), isFalse);
      expect(isDayFirstLocale('en_GB'), isTrue);
      expect(isDayFirstLocale('en_IN'), isTrue);
    });
  });
}
