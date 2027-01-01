import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/utils/upi_parser.dart';

// These fixtures are synthetic: hand-written line lists in the shape on-device
// text recognition returns (one entry per recognised line, noise included),
// modelled on how Google Pay, PhonePe, Paytm and bank apps lay out a success
// screen. All names, ids and numbers are invented. A tuning set of real
// screenshots can be added later; the parser must keep passing these.

final _now = DateTime(2026, 12, 1, 10);

UpiPayment parse(List<String> lines, {bool dayFirst = true}) =>
    parseUpiScreenshot(lines, dayFirst: dayFirst, now: _now);

void main() {
  group('Google Pay layout', () {
    final lines = [
      '9:41',
      'Completed',
      '₹1,250',
      'Paid to',
      'ASHA KUMAR',
      'asha.kumar@okaxis',
      '11 Nov 2026, 8:32 AM',
      'UPI transaction ID',
      '412345678901',
      'Paid from HDFC Bank 1234',
      'Google transaction ID',
      'CICAgPDy1234abcd',
      'Share receipt',
    ];
    test('reads amount, payee, id, date and time, reference', () {
      final p = parse(lines);
      expect(p.amount, 1250);
      expect(p.currency, 'INR');
      expect(p.payeeName, 'ASHA KUMAR');
      expect(p.payeeUpiId, 'asha.kumar@okaxis');
      expect(p.dateTime, DateTime(2026, 11, 11, 8, 32));
      expect(p.hasTime, isTrue);
      expect(p.reference, '412345678901');
      expect(p.referenceLabel, 'UPI transaction ID');
      expect(p.status, UpiStatus.success);
    });
    test('the payer account line is never the payee', () {
      expect(parse(lines).payeeName, isNot(contains('HDFC')));
    });
  });

  group('PhonePe layout', () {
    final lines = [
      'Payment Successful',
      '₹ 499',
      'Paid to',
      'Ravi Stores',
      '+91 98765 43210',
      'Nov 11, 2026 at 08:32 pm',
      'Transaction ID',
      'T2611112032123456789012',
      'UTR: 612345678901',
      'Debited from',
      'XXXXXX1234',
    ];
    test('reads PhonePe style T reference and phone', () {
      final p = parse(lines);
      expect(p.amount, 499);
      expect(p.payeeName, 'Ravi Stores');
      expect(p.payeePhone, '9876543210');
      expect(p.dateTime, DateTime(2026, 11, 11, 20, 32));
      expect(p.reference, 'T2611112032123456789012');
      expect(p.referenceLabel, 'Transaction ID');
      expect(p.status, UpiStatus.success);
    });
  });

  group('Paytm layout', () {
    final lines = [
      'Money Sent Successfully',
      '₹ 2,300.50',
      'To: Mina Joshi',
      'mina@paytm',
      '11/11/2026 | 20:32:10',
      'UPI Ref No: 512345678901',
      'From: Your account XXXX5678',
    ];
    test('reads label variants and a 24-hour time', () {
      final p = parse(lines);
      expect(p.amount, 2300.50);
      expect(p.payeeName, 'Mina Joshi');
      expect(p.payeeUpiId, 'mina@paytm');
      expect(p.dateTime, DateTime(2026, 11, 11, 20, 32));
      expect(p.reference, '512345678901');
      expect(p.referenceLabel, 'UPI Ref No');
      expect(p.status, UpiStatus.success);
    });
  });

  group('bank app layout', () {
    final lines = [
      'Transaction Successful',
      'Debited from A/c XXXX1234',
      'Beneficiary',
      'RAVI KUMAR',
      'ravi@okhdfcbank',
      'Amount',
      'Rs. 1,250.00',
      'Ref No 312345678901',
      '11-11-2026 08:32 PM',
    ];
    test('reads Rs, Ref No and the beneficiary', () {
      final p = parse(lines);
      expect(p.amount, 1250);
      expect(p.payeeName, 'RAVI KUMAR');
      expect(p.payeeUpiId, 'ravi@okhdfcbank');
      expect(p.reference, '312345678901');
      expect(p.dateTime, DateTime(2026, 11, 11, 20, 32));
      expect(p.status, UpiStatus.success);
    });
  });

  group('amounts', () {
    test('Rs, INR, rupee sign and trailing markers', () {
      expect(parse(['Payment successful', 'Rs 75']).amount, 75);
      expect(parse(['Payment successful', 'Rs.75.5']).amount, 75.5);
      expect(parse(['Payment successful', 'INR 1250']).amount, 1250);
      expect(parse(['Payment successful', '1250 INR']).amount, 1250);
      expect(parse(['Payment successful', '₹60']).amount, 60);
    });
    test('Indian and western comma grouping', () {
      expect(parse(['Payment successful', '₹1,23,456.50']).amount, 123456.50);
      expect(parse(['Payment successful', '₹123,456.50']).amount, 123456.50);
    });
    test('a rupee sign misread as ? T z or % still gives the amount', () {
      for (final misread in ['?', 'T', 'z', '%', 'Z']) {
        expect(parse(['Payment successful', '${misread}1,250']).amount, 1250, reason: misread);
        expect(parse(['Payment successful', '$misread 840']).amount, 840, reason: misread);
      }
    });
    test('a bare number next to the heading is used only when nothing is marked', () {
      expect(parse(['Payment successful', '350', 'Paid to', 'Shop']).amount, 350);
      expect(parse(['Hello', '350']).amount, isNull);
    });
    test('cashback, rewards, limits and balance lines are ignored', () {
      final p = parse([
        'Payment successful',
        '₹500',
        'You earned cashback ₹5',
        'Scratch card worth ₹50',
        'Daily UPI limit ₹1,00,000',
        'Available balance ₹9,999',
      ]);
      expect(p.amount, 500);
    });
    test('phone numbers and references are never amounts', () {
      final p = parse(['Paid to', 'Shop', '9876543210', 'UPI Ref No', '412345678901']);
      expect(p.amount, isNull);
    });
    test('the amount nearest the heading wins, the larger one on a tie of markers', () {
      final p = parse(['Payment successful', '₹100', '₹200']);
      expect(p.amount, 100);
      final tie = parse(['₹100', 'Payment successful', '₹200']);
      expect(tie.amount, 200);
    });
    test('a year on its own is not an amount', () {
      expect(parse(['Payment successful', '2026']).amount, isNull);
    });
  });

  group('references', () {
    test('label variants with the value on the same or the next line', () {
      expect(parse(['Transaction ID: 412345678901']).reference, '412345678901');
      expect(parse(['UPI Reference', '412345678901']).reference, '412345678901');
      expect(parse(['UTR 412345678901']).reference, '412345678901');
      expect(parse(['Txn ID - 412345678901']).reference, '412345678901');
      expect(parse(['Ref. No.', '412345678901']).reference, '412345678901');
    });
    test('a bank UTR with letters', () {
      expect(parse(['UTR No', 'SBIN526111112345']).reference, 'SBIN526111112345');
    });
    test('a lone 12-digit number counts when there is no label', () {
      final p = parse(['Payment successful', '412345678901']);
      expect(p.reference, '412345678901');
      expect(p.referenceLabel, isNull);
    });
    test('a status line starting with "Transaction" is not a reference', () {
      expect(parse(['Transaction successful', '₹10']).reference, isNull);
    });
  });

  group('payee', () {
    test('label variants', () {
      expect(parse(['Sent to', 'Mina Joshi']).payeeName, 'Mina Joshi');
      expect(parse(['Money sent to Mina Joshi']).payeeName, 'Mina Joshi');
      expect(parse(['Payment to', 'Mina Joshi']).payeeName, 'Mina Joshi');
      expect(parse(['Paying Mina Joshi']).payeeName, 'Mina Joshi');
    });
    test('only a UPI id or only a phone number', () {
      final id = parse(['Paid to', 'shop123@ybl', '₹10']);
      expect(id.payeeName, isNull);
      expect(id.payeeUpiId, 'shop123@ybl');
      final phone = parse(['Paid to', '98765 43210', '₹10']);
      expect(phone.payeeName, isNull);
      expect(phone.payeePhone, '9876543210');
    });
    test('the payer is never taken as the payee', () {
      final p = parse([
        'Debited from',
        'MY NAME',
        'me@oksbi',
        'XXXX9999',
        'Paid to',
        'Shop Owner',
        'shop@ybl',
      ]);
      expect(p.payeeName, 'Shop Owner');
      expect(p.payeeUpiId, 'shop@ybl');
    });
    test('an email address is not a UPI id', () {
      expect(parse(['Paid to', 'Shop', 'shop@gmail.com']).payeeUpiId, isNull);
    });
  });

  group('dates and times', () {
    test('Indian formats', () {
      expect(parse(['11 Nov 2026']).dateTime, DateTime(2026, 11, 11));
      expect(parse(['11/11/2026']).dateTime, DateTime(2026, 11, 11));
      expect(parse(['11-11-2026']).dateTime, DateTime(2026, 11, 11));
      expect(parse(['Nov 11, 2026']).dateTime, DateTime(2026, 11, 11));
      expect(parse(['11 Nov 2026']).hasTime, isFalse);
    });
    test('12-hour and 24-hour times, also on the next line', () {
      expect(parse(['11 Nov 2026, 8:32 AM']).dateTime, DateTime(2026, 11, 11, 8, 32));
      expect(parse(['11 Nov 2026 08:32 pm']).dateTime, DateTime(2026, 11, 11, 20, 32));
      expect(parse(['11 Nov 2026 12:05 AM']).dateTime, DateTime(2026, 11, 11, 0, 5));
      expect(parse(['11 Nov 2026 12:05 PM']).dateTime, DateTime(2026, 11, 11, 12, 5));
      expect(parse(['11 Nov 2026', '20:32']).dateTime, DateTime(2026, 11, 11, 20, 32));
      expect(parse(['11 Nov 2026 at 8:32 pm']).dateTime, DateTime(2026, 11, 11, 20, 32));
      expect(parse(['11 Nov 2026 20:32:10']).dateTime, DateTime(2026, 11, 11, 20, 32));
    });
    test('day-first by default, month-first when asked', () {
      expect(parse(['03/04/2026']).dateTime, DateTime(2026, 4, 3));
      expect(parse(['03/04/2026'], dayFirst: false).dateTime, DateTime(2026, 3, 4));
    });
    test('a date far in the future is dropped, tomorrow is allowed', () {
      expect(parse(['11 Nov 2030']).dateTime, isNull);
      expect(parse(['2 Dec 2026']).dateTime, DateTime(2026, 12, 2));
    });
  });

  group('status', () {
    test('failed, declined, pending', () {
      expect(parse(['Payment failed', '₹10']).status, UpiStatus.failed);
      expect(parse(['Transaction declined']).status, UpiStatus.failed);
      expect(parse(['Payment unsuccessful']).status, UpiStatus.failed);
      expect(parse(['Payment reversed']).status, UpiStatus.failed);
      expect(parse(['Payment pending']).status, UpiStatus.pending);
      expect(parse(['Processing']).status, UpiStatus.pending);
      expect(parse(['In progress']).status, UpiStatus.pending);
    });
    test('success wording', () {
      expect(parse(['Payment successful']).status, UpiStatus.success);
      expect(parse(['Paid successfully']).status, UpiStatus.success);
      expect(parse(['Money sent']).status, UpiStatus.success);
      expect(parse(['Completed']).status, UpiStatus.success);
    });
    test('a failed payment still reads the amount', () {
      final p = parse(['Payment failed', '₹1,250', 'Paid to', 'Shop']);
      expect(p.status, UpiStatus.failed);
      expect(p.amount, 1250);
    });
  });

  group('non payment input', () {
    test('empty input and blank lines', () {
      expect(parse(const []).isEmpty, isTrue);
      expect(parse(['', '   ']).isEmpty, isTrue);
    });
    test('a photo with unrelated text returns nothing', () {
      final p = parse(['Welcome to Goa', 'Beach Shack Menu', 'Open 9 to 5', '+ Add to cart']);
      expect(p.amount, isNull);
      expect(p.reference, isNull);
      expect(p.dateTime, isNull);
      expect(p.payeeUpiId, isNull);
      expect(p.status, UpiStatus.unknown);
    });
  });
}
