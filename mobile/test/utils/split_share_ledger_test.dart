import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/split_models.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/screens/trip_detail_screen.dart';
import 'package:packurbag/utils/split_settlement.dart';
import 'package:packurbag/utils/split_share.dart';

const _asha = SplitPerson(id: 'a', name: 'Asha');

final _trip = Trip(
  id: 't1',
  title: 'Goa',
  destination: 'Goa',
  startDate: DateTime.utc(2030, 1, 1),
  endDate: DateTime.utc(2030, 1, 5),
  budgetCurrency: 'INR',
);

SplitSummary _summary({List<Settlement> settlements = const []}) => SplitSummary(
      currency: 'INR',
      balances: const [],
      transfers: const [],
      unsplitCount: 0,
      missingRates: const {},
      totalSplit: 0,
      settlements: settlements,
    );

void main() {
  const split = TripSplit(people: [SplitPerson.you, _asha]);

  test('the summary says recorded payments are subtracted only when there are some', () {
    const line = 'Payments recorded by the sender are already subtracted.';
    expect(splitSummaryText(trip: _trip, split: split, summary: _summary()), isNot(contains(line)));
    final text = splitSummaryText(
      trip: _trip,
      split: split,
      summary: _summary(settlements: [
        Settlement(id: 's', fromId: 'you', toId: 'a', amountMinor: 100, currency: 'INR', date: DateTime(2030)),
      ]),
    );
    expect(text, contains(line));
    expect(text, isNot(contains('confirm')));
  });

  test('normalizeUpiId is still exported from split_share', () {
    expect(normalizeUpiId(' a.b@okbank '), 'a.b@okbank');
    expect(normalizeUpiId('nope'), isNull);
  });

  test('tripPaymentNote does not repeat "trip"', () {
    expect(tripPaymentNote(_trip), 'Goa trip');
    expect(tripPaymentNote(_trip.copyWith(title: 'Office trip')), 'Office trip');
  });

  group('splitCaption', () {
    const people = [SplitPerson.you, _asha, SplitPerson(id: 'r', name: 'Ravi')];

    test('one payer, equal, as before', () {
      const s = TripSplit(people: people, splits: {
        'e': ExpenseSplit(expenseId: 'e', paidById: 'a', shares: {'a': 1, 'r': 1, 'you': 1}),
      });
      expect(splitCaption(s, 'e'), 'Paid by Asha · split 3 ways');
    });

    test('several payers are named', () {
      const s = TripSplit(people: people, splits: {
        'e': ExpenseSplit(
          expenseId: 'e',
          paidById: 'a',
          shares: {'a': 1, 'r': 1, 'you': 1},
          payers: {'a': 60, 'you': 40},
        ),
      });
      expect(splitCaption(s, 'e'), 'Paid by Asha and You · split 3 ways');
    });

    test('percent and exact say so', () {
      const s = TripSplit(people: people, splits: {
        'p': ExpenseSplit(expenseId: 'p', paidById: 'a', shares: {'a': 50, 'r': 50}, mode: SplitMode.percent),
        'x': ExpenseSplit(expenseId: 'x', paidById: 'a', shares: {'a': 20, 'r': 80}, mode: SplitMode.exact),
        'c': ExpenseSplit(expenseId: 'c', paidById: 'a', shares: {'a': 2, 'r': 1}),
      });
      expect(splitCaption(s, 'p'), 'Paid by Asha · split 2 ways (by percent)');
      expect(splitCaption(s, 'x'), 'Paid by Asha · split 2 ways (exact amounts)');
      expect(splitCaption(s, 'c'), 'Paid by Asha · split 2 ways (custom shares)');
    });
  });
}
