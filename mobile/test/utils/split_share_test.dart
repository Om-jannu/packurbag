import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/split_models.dart';
import 'package:packurbag/models/expense.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/utils/split_settlement.dart';
import 'package:packurbag/utils/split_share.dart';

Trip _trip({String title = 'Goa', String currency = 'INR', List<Expense> expenses = const []}) => Trip(
      id: 't1',
      title: title,
      destination: 'Goa',
      startDate: DateTime.utc(2030, 1, 1),
      endDate: DateTime.utc(2030, 1, 5),
      budgetCurrency: currency,
      expenses: expenses,
    );

Expense _e(String id, double amount, String currency) => Expense(
      id: id,
      title: id,
      amount: amount,
      currency: currency,
      date: DateTime.utc(2030, 1, 2),
    );

const _asha = SplitPerson(id: 'a', name: 'Asha');
const _ravi = SplitPerson(id: 'r', name: 'Ravi');

void main() {
  group('buildUpiLink', () {
    String? link({
      String? upiId = 'asha@okbank',
      String? name = 'Asha',
      double amount = 1250,
      String currency = 'INR',
      String note = 'Goa trip',
    }) =>
        buildUpiLink(upiId: upiId, payeeName: name, amount: amount, currency: currency, note: note);

    test('builds a standard link with a two-decimal amount', () {
      expect(link(), 'upi://pay?pa=asha@okbank&pn=Asha&am=1250.00&cu=INR&tn=Goa%20trip');
      expect(link(amount: 30.5), contains('am=30.50&'));
      expect(link(amount: 0.1 + 0.2), contains('am=0.30&'));
    });

    test('URL-encodes the name and the note', () {
      final l = link(name: 'Ravi & Co=1', note: 'Goa: 50% off?')!;
      expect(l, contains('pn=Ravi%20%26%20Co%3D1'));
      expect(l, contains('tn=Goa%3A%2050%25%20off%3F'));
      final uri = Uri.parse(l);
      expect(uri.scheme, 'upi');
      expect(uri.queryParameters['pn'], 'Ravi & Co=1');
      expect(uri.queryParameters['tn'], 'Goa: 50% off?');
      expect(uri.queryParameters.keys.toSet(), {'pa', 'pn', 'am', 'cu', 'tn'});
    });

    test('only for INR', () {
      expect(link(currency: 'USD'), isNull);
      expect(link(currency: 'inr'), isNull);
    });

    test('no link without a valid saved UPI id', () {
      expect(link(upiId: null), isNull);
      expect(link(upiId: ''), isNull);
      expect(link(upiId: 'no-at-sign'), isNull);
      expect(link(upiId: 'a@b&cu=USD'), isNull);
      expect(link(upiId: 'x y@bank'), isNull);
    });

    test('no link for a zero, negative or non-finite amount', () {
      expect(link(amount: 0), isNull);
      expect(link(amount: -5), isNull);
      expect(link(amount: double.nan), isNull);
    });

    test('leaves out a blank name or note', () {
      expect(link(name: null, note: ' '), 'upi://pay?pa=asha@okbank&am=1250.00&cu=INR');
    });

    test('caps the note at 50 characters', () {
      final tn = Uri.parse(link(note: 'x' * 80)!).queryParameters['tn']!;
      expect(tn.length, 50);
    });
  });

  test('formatShareAmount drops .00 and groups thousands', () {
    expect(formatShareAmount(1250), '1,250');
    expect(formatShareAmount(1250.5), '1,250.50');
    expect(formatShareAmount(0.3), '0.30');
    expect(formatShareAmount(1234567), '1,234,567');
  });

  group('splitSummaryText', () {
    final split = TripSplit(people: [SplitPerson.you, _asha, _ravi]);
    final trip = _trip();

    SplitSummary summary(List<Transfer> transfers, {Map<String, double> paid = const {}, Map<String, int> missing = const {}}) =>
        SplitSummary(
          currency: 'INR',
          balances: const [],
          transfers: transfers,
          unsplitCount: 3,
          missingRates: missing,
          totalSplit: 0,
          paid: paid,
        );

    test('lists who paid and each transfer on its own line', () {
      final text = splitSummaryText(
        trip: trip,
        split: split,
        summary: summary(
          [const Transfer(from: _asha, to: _ravi, amount: 1250), const Transfer(from: _ravi, to: _asha, amount: 80.5)],
          paid: {'r': 2000, 'a': 0.5},
        ),
      );
      expect(
        text,
        'Goa trip: who paid what and who owes whom\n'
        'Amounts in INR\n'
        '\n'
        'Who paid what\n'
        'Asha paid INR 0.50\n'
        'Ravi paid INR 2,000\n'
        '\n'
        'Who owes whom\n'
        'Asha pays Ravi INR 1,250\n'
        'Ravi pays Asha INR 80.50',
      );
    });

    test('no UPI id: no link anywhere, even on lines paying You', () {
      final text = splitSummaryText(
        trip: trip,
        split: split,
        summary: summary([Transfer(from: _ravi, to: SplitPerson.you, amount: 300)]),
        youName: 'om',
      );
      expect(text, contains('Ravi pays om INR 300'));
      expect(text, isNot(contains('upi://')));
    });

    test('saved UPI id: a link only after lines that pay You', () {
      final text = splitSummaryText(
        trip: trip,
        split: split,
        summary: summary([
          Transfer(from: _ravi, to: SplitPerson.you, amount: 300),
          const Transfer(from: _asha, to: _ravi, amount: 50),
        ]),
        upiId: 'om@okbank',
        youName: 'Om',
      );
      expect(
        text,
        contains('Ravi pays Om INR 300\nupi://pay?pa=om@okbank&pn=Om&am=300.00&cu=INR&tn=Goa%20trip\n'),
      );
      expect(text, contains('Asha pays Ravi INR 50'));
      expect('upi://'.allMatches(text), hasLength(1));
    });

    test('non-INR trip: no link', () {
      final usd = SplitSummary(
        currency: 'USD',
        balances: const [],
        transfers: [Transfer(from: _ravi, to: SplitPerson.you, amount: 10)],
        unsplitCount: 0,
        missingRates: const {},
        totalSplit: 10,
      );
      final text = splitSummaryText(trip: _trip(currency: 'USD'), split: split, summary: usd, upiId: 'om@okbank');
      expect(text, contains('Ravi pays You USD 10'));
      expect(text, isNot(contains('upi://')));
    });

    test('settled group and not-included note; nothing else leaks', () {
      final text = splitSummaryText(
        trip: _trip(title: 'Goa trip'),
        split: split,
        summary: summary(const [], missing: {'JPY': 2}),
      );
      expect(text, startsWith('Goa trip: who paid'));
      expect(text, contains('Everyone is settled up.'));
      expect(text, contains('Not included: 2 expenses in JPY (no exchange rate).'));
      expect(text, isNot(contains('Who paid what')));
      // The unsplit count, ids and dates are not part of the text.
      expect(text, isNot(contains('3')));
      expect(text, isNot(contains('2030')));
    });

    test('from a real settlement: paid totals and transfers agree', () {
      final t = _trip(expenses: [_e('e1', 90, 'INR')]);
      final s = TripSplit(
        people: [SplitPerson.you, _asha, _ravi],
        splits: const {
          'e1': ExpenseSplit(expenseId: 'e1', paidById: youPersonId, shares: {youPersonId: 1, 'a': 1, 'r': 1}),
        },
      );
      final sum = computeSettlement(trip: t, split: s, usdRates: const {});
      final text = splitSummaryText(trip: t, split: s, summary: sum, upiId: 'om@okbank', youName: 'Om');
      expect(text, contains('Om paid INR 90'));
      expect(text, contains('Asha pays Om INR 30\nupi://pay?pa=om@okbank&pn=Om&am=30.00&cu=INR&tn=Goa%20trip'));
      expect(text, contains('Ravi pays Om INR 30\nupi://'));
    });
  });

  group('requestLine', () {
    final trip = _trip();
    final owed = Transfer(from: _ravi, to: SplitPerson.you, amount: 1250);

    test('the single line with its link', () {
      expect(
        requestLine(owed, 'INR', trip: trip, upiId: 'om@okbank', youName: 'Om'),
        'Ravi pays Om INR 1,250\nupi://pay?pa=om@okbank&pn=Om&am=1250.00&cu=INR&tn=Goa%20trip',
      );
    });

    test('no link without a saved id, and never for lines not paying You', () {
      expect(requestLine(owed, 'INR', trip: trip, upiId: null), 'Ravi pays You INR 1,250');
      const other = Transfer(from: _asha, to: _ravi, amount: 5);
      expect(requestLine(other, 'INR', trip: trip, upiId: 'om@okbank'), 'Asha pays Ravi INR 5');
      expect(upiLinkForTransfer(other, 'INR', trip: trip, upiId: 'om@okbank'), isNull);
    });
  });

  group('normalizeUpiId', () {
    test('accepts name@bank shapes and trims', () {
      expect(normalizeUpiId(' om.k-1_2@okhdfcbank '), 'om.k-1_2@okhdfcbank');
      expect(normalizeUpiId('9876543210@ybl'), '9876543210@ybl');
    });
    test('rejects other shapes', () {
      for (final bad in ['', 'om', '@bank', 'om@', 'om@bank@x', 'o m@bank', 'om@ban k', 'om@bank?x=1']) {
        expect(normalizeUpiId(bad), isNull, reason: bad);
      }
    });
  });
}
