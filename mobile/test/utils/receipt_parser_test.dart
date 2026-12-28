import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/utils/receipt_parser.dart';

void main() {
  test('restaurant bill: total over subtotal, tax and tip', () {
    final r = parseReceipt([
      'The Blue Door Cafe',
      '12 Market Street',
      'Date: 14/03/2026 19:42',
      '2 x Pasta            24.00',
      '1 x Wine             12.50',
      'Subtotal             36.50',
      'Tax 8%                2.92',
      'Tip                   5.00',
      'TOTAL USD            44.42',
      'Cash                 50.00',
      'Change                5.58',
    ]);
    expect(r.amount, 44.42);
    expect(r.merchant, 'The Blue Door Cafe');
    expect(r.date, DateTime.utc(2026, 3, 14));
    expect(r.currencyHint, 'USD');
  });

  test('supermarket: amount on the line after TOTAL, symbol currency', () {
    final r = parseReceipt([
      'FRESHMART',
      'Receipt #00123',
      'Milk 2L          €1.89',
      'Bread            €2.40',
      'Apples           €3.15',
      'TOTAL',
      '€7.44',
      'Card payment',
      '2026-05-02 10:15',
    ]);
    expect(r.amount, 7.44);
    expect(r.currencyHint, 'EUR');
    expect(r.merchant, 'FRESHMART');
    expect(r.date, DateTime.utc(2026, 5, 2));
  });

  test('Indian GST bill: grand total beats subtotal, CGST and SGST', () {
    final r = parseReceipt([
      'TAX INVOICE',
      'Spice Route Restaurant',
      'GSTIN: 29ABCDE1234F1Z5',
      'Bill No: 4521   Dt: 05-01-2026',
      'Paneer Tikka     1   320.00',
      'Butter Naan      4   240.00',
      'Sub Total            560.00',
      'CGST 2.5%             14.00',
      'SGST 2.5%             14.00',
      'Round off              0.00',
      'Grand Total      Rs. 588.00',
    ]);
    expect(r.amount, 588.00);
    expect(r.currencyHint, 'INR');
    expect(r.merchant, 'Spice Route Restaurant');
    expect(r.date, DateTime.utc(2026, 1, 5));
    expect(r.dateAmbiguous, isTrue);
  });

  test('comma decimals and dot thousands', () {
    final r = parseReceipt([
      'Bäckerei Müller',
      'Summe EUR        1.234,50',
      'MwSt 7%             80,76',
      '12.04.2026',
    ]);
    expect(r.amount, 1234.50);
    expect(r.currencyHint, 'EUR');
    expect(r.merchant, 'Bäckerei Müller');
    expect(r.date, DateTime.utc(2026, 4, 12));
  });

  test('thousands with a comma and a dot decimal', () {
    expect(parseReceipt(['Hotel Sunrise', 'Amount due  INR 12,345.00']).amount, 12345.00);
  });

  test('no total line: the largest amount, with a phone number ignored', () {
    final r = parseReceipt([
      'Corner Kiosk',
      'Tel 98450 12345',
      'Water   1.50',
      'Chips   2.25',
      'Gum     0.99',
    ]);
    expect(r.amount, 2.25);
    expect(r.amountCandidates, containsAll([2.25, 1.50, 0.99]));
  });

  test('a quantity before a price is not read as thousands', () {
    final r = parseReceipt(['Shop', 'Coffee   2 320.00']);
    expect(r.amount, 320.00);
  });

  test('a later TOTAL wins over an earlier one with the same label', () {
    final r = parseReceipt(['Shop', 'Total items 3', 'Total   9.00', 'Total   10.50']);
    expect(r.amount, 10.50);
  });

  test('month-first dates follow the phone setting', () {
    final r = parseReceipt(['Store', '03/04/2026', 'Total 5.00'], dayFirst: false);
    expect(r.date, DateTime.utc(2026, 3, 4));
  });

  test('nothing useful gives an empty result', () {
    final r = parseReceipt(['', '***', '12']);
    expect(r.amount, isNull);
    expect(r.date, isNull);
    expect(r.merchant, isNull);
    expect(r.currencyHint, isNull);
    expect(r.isEmpty, isTrue);
  });
}
