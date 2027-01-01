import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/split_models.dart';
import 'package:packurbag/models/expense.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/utils/split_settlement.dart';

const _asha = SplitPerson(id: 'a', name: 'Asha');
const _ravi = SplitPerson(id: 'r', name: 'Ravi');

Expense _e(String id, double amount, {String currency = 'INR'}) => Expense(
      id: id,
      title: id,
      amount: amount,
      currency: currency,
      date: DateTime.utc(2030, 1, 2),
    );

Trip _trip(List<Expense> expenses) => Trip(
      id: 't',
      title: 'T',
      destination: 'D',
      startDate: DateTime.utc(2030, 1, 1),
      endDate: DateTime.utc(2030, 1, 5),
      budgetCurrency: 'INR',
      expenses: expenses,
    );

Settlement _paid(String from, String to, int minor, {String currency = 'INR', String id = 's', DateTime? date}) =>
    Settlement(
      id: id,
      fromId: from,
      toId: to,
      amountMinor: minor,
      currency: currency,
      date: date ?? DateTime(2030, 1, 3),
    );

/// Asha paid 90, split equally between You, Asha and Ravi: You and Ravi owe
/// Asha 30 each.
TripSplit _base({List<Settlement> settlements = const []}) => TripSplit(
      people: const [SplitPerson.you, _asha, _ravi],
      splits: const {
        'e1': ExpenseSplit(expenseId: 'e1', paidById: 'a', shares: {'you': 1, 'a': 1, 'r': 1}),
      },
      settlements: settlements,
    );

double _balance(SplitSummary s, String id) => s.balances.firstWhere((b) => b.person.id == id).balance;
double _sum(SplitSummary s) => s.balances.fold(0.0, (a, b) => a + b.balance);
const _rates = {'USD': 1.0, 'INR': 80.0, 'EUR': 0.5};

void main() {
  test('a full payment removes that transfer', () {
    final s = computeSettlement(trip: _trip([_e('e1', 90)]), split: _base(settlements: [_paid('you', 'a', 3000)]), usdRates: _rates);
    expect(_balance(s, 'you'), 0);
    expect(s.transfers.map((t) => '${t.from.id}>${t.to.id} ${t.amount}'), ['r>a 30.0']);
    expect(s.totalSettled, 30);
  });

  test('a partial payment leaves the rest', () {
    final s = computeSettlement(trip: _trip([_e('e1', 90)]), split: _base(settlements: [_paid('you', 'a', 1000)]), usdRates: _rates);
    final you = s.transfers.firstWhere((t) => t.from.isYou);
    expect(you.amount, 20);
    expect(_sum(s).abs(), lessThan(1e-9));
  });

  test('an overpayment reverses the direction', () {
    final s = computeSettlement(trip: _trip([_e('e1', 90)]), split: _base(settlements: [_paid('you', 'a', 5000)]), usdRates: _rates);
    expect(_balance(s, 'you'), 20);
    // Ravi still owes 30: 20 of it now goes to You, 10 to Asha.
    expect(s.transfers.map((t) => '${t.from.id}>${t.to.id} ${t.amount}'), ['r>you 20.0', 'r>a 10.0']);
  });

  test('a payment in another currency is converted with the same rates', () {
    // 0.25 EUR = 0.5 USD = 40 INR.
    final s = computeSettlement(
      trip: _trip([_e('e1', 90)]),
      split: _base(settlements: [_paid('you', 'a', 25, currency: 'EUR')]),
      usdRates: _rates,
    );
    expect(_balance(s, 'you'), 10);
    expect(s.totalSettled, 40);
    expect(s.missingSettlementRates, isEmpty);
  });

  test('a payment without a rate is reported and not counted', () {
    final s = computeSettlement(
      trip: _trip([_e('e1', 90)]),
      split: _base(settlements: [_paid('you', 'a', 1000, currency: 'JPY')]),
      usdRates: _rates,
    );
    expect(s.missingSettlementRates, {'JPY': 1});
    expect(_balance(s, 'you'), -30);
  });

  test('settlements are listed newest first', () {
    final s = computeSettlement(
      trip: _trip([_e('e1', 90)]),
      split: _base(settlements: [
        _paid('you', 'a', 100, id: 'old', date: DateTime(2030, 1, 1)),
        _paid('r', 'a', 100, id: 'new', date: DateTime(2030, 1, 4)),
        _paid('r', 'a', 100, id: 'sameDayLater', date: DateTime(2030, 1, 4)),
      ]),
      usdRates: _rates,
    );
    expect(s.settlements.map((x) => x.id), ['sameDayLater', 'new', 'old']);
  });

  test('two payers with a remainder cent never lose or create a cent', () {
    // 100.01 paid 50/50 by You and Asha, shared by three.
    final split = TripSplit(
      people: const [SplitPerson.you, _asha, _ravi],
      splits: const {
        'e1': ExpenseSplit(
          expenseId: 'e1',
          paidById: 'you',
          shares: {'you': 1, 'a': 1, 'r': 1},
          payers: {'you': 50, 'a': 50},
        ),
      },
    );
    final s = computeSettlement(trip: _trip([_e('e1', 100.01)]), split: split, usdRates: _rates);
    expect(s.paid['you']! + s.paid['a']!, closeTo(100.01, 1e-9));
    expect(s.paid['you'], 50.01); // ties go to the first payer
    expect(s.paid['a'], 50.0);
    expect(_sum(s).abs(), lessThan(1e-9));
    final owed = s.owedShare.values.fold(0.0, (a, b) => a + b);
    expect(owed, closeTo(s.totalSplit, 1e-9));
  });

  test('single payer results are unchanged (same credit, same shares)', () {
    final s = computeSettlement(trip: _trip([_e('e1', 100)]), split: _base(), usdRates: _rates);
    expect(_balance(s, 'a'), 66.67);
    expect(_balance(s, 'you'), -33.34);
    expect(_balance(s, 'r'), -33.33);
    expect(s.owedShare, {'you': 33.34, 'a': 33.33, 'r': 33.33});
    expect(s.paid, {'a': 100.0});
  });

  test('owedShare adds up to totalSplit', () {
    final split = TripSplit(
      people: const [SplitPerson.you, _asha, _ravi],
      splits: const {
        'e1': ExpenseSplit(expenseId: 'e1', paidById: 'a', shares: {'you': 2, 'a': 1, 'r': 1}),
        'e2': ExpenseSplit(expenseId: 'e2', paidById: 'you', shares: {'you': 1, 'r': 1}),
      },
    );
    final s = computeSettlement(trip: _trip([_e('e1', 77.77), _e('e2', 10.01)]), split: split, usdRates: _rates);
    final owed = s.owedShare.values.fold(0.0, (a, b) => a + b);
    expect(owed, closeTo(s.totalSplit, 1e-9));
  });

  group('allocateCents', () {
    test('parts add up and ties go to the earlier key', () {
      expect(allocateCents(10000, {'a': 1, 'b': 1, 'c': 1}), {'a': 3334, 'b': 3333, 'c': 3333});
      expect(allocateCents(1, {'a': 1, 'b': 1}), {'a': 1, 'b': 0});
      expect(allocateCents(0, {'a': 1}), {'a': 0});
    });
  });
}
