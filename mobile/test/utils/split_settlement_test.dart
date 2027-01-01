import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/split_models.dart';
import 'package:packurbag/models/expense.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/utils/split_settlement.dart';

const _asha = SplitPerson(id: 'a', name: 'Asha');
const _ravi = SplitPerson(id: 'r', name: 'Ravi');
const _mina = SplitPerson(id: 'm', name: 'Mina');

Expense _e(String id, double amount, {String currency = 'INR'}) => Expense(
      id: id,
      title: id,
      amount: amount,
      currency: currency,
      date: DateTime.utc(2030, 1, 2),
    );

Trip _trip(List<Expense> expenses, {String currency = 'INR'}) => Trip(
      id: 't',
      title: 'T',
      destination: 'D',
      startDate: DateTime.utc(2030, 1, 1),
      endDate: DateTime.utc(2030, 1, 5),
      budgetCurrency: currency,
      expenses: expenses,
    );

ExpenseSplit _s(String id, String payer, Map<String, double> shares) =>
    ExpenseSplit(expenseId: id, paidById: payer, shares: shares);

double _sum(SplitSummary s) => s.balances.fold(0.0, (a, b) => a + b.balance);

double _balance(SplitSummary s, String id) => s.balances.firstWhere((b) => b.person.id == id).balance;

void main() {
  test('a removed person still counts in old expenses and is listed while they owe', () {
    final summary = computeSettlement(
      trip: _trip([_e('e1', 90)]),
      split: TripSplit(
        people: const [SplitPerson.you, _asha],
        former: const [_ravi],
        splits: {'e1': _s('e1', 'a', {'a': 1, 'r': 1, 'you': 1})},
      ),
      usdRates: const {},
    );
    expect(_sum(summary).abs(), lessThan(1e-9));
    expect(_balance(summary, 'r'), -30);
    expect(_balance(summary, 'a'), 60);
    expect(summary.transfers.any((t) => t.from.id == 'r'), isTrue);
  });

  test('a removed person with nothing owed is left out of the balances', () {
    final summary = computeSettlement(
      trip: _trip([_e('e1', 90)]),
      split: TripSplit(
        people: const [SplitPerson.you, _asha],
        former: const [_ravi],
        splits: {'e1': _s('e1', 'a', {'a': 1, 'you': 1})},
      ),
      usdRates: const {},
    );
    expect(summary.balances.map((b) => b.person.id), ['you', 'a']);
  });

  test('equal 3-way split of 100.00 sums to zero and nobody loses a cent', () {
    final summary = computeSettlement(
      trip: _trip([_e('e1', 100)]),
      split: TripSplit(
        people: const [_asha, _ravi, _mina],
        splits: {'e1': _s('e1', 'a', {'a': 1, 'r': 1, 'm': 1})},
      ),
      usdRates: const {},
    );
    expect(_sum(summary).abs(), lessThan(1e-9));
    // The odd cent is charged to the first person taking part (Asha, who paid).
    expect(_balance(summary, 'a'), 66.66);
    expect(_balance(summary, 'r'), -33.33);
    expect(_balance(summary, 'm'), -33.33);
    final paid = summary.transfers.fold(0.0, (a, t) => a + t.amount);
    expect(paid, closeTo(66.66, 1e-9));
    expect(summary.transfers.every((t) => t.to == _asha), isTrue);
    expect(summary.totalSplit, 100);
  });

  test('custom shares 2:1:1', () {
    final summary = computeSettlement(
      trip: _trip([_e('e1', 100)]),
      split: TripSplit(
        people: const [_asha, _ravi, _mina],
        splits: {'e1': _s('e1', 'r', {'a': 2, 'r': 1, 'm': 1})},
      ),
      usdRates: const {},
    );
    expect(_balance(summary, 'a'), -50);
    expect(_balance(summary, 'r'), 75);
    expect(_balance(summary, 'm'), -25);
    expect(summary.transfers.map((t) => '${t.from.name}>${t.to.name}:${t.amount}'),
        ['Asha>Ravi:50.0', 'Mina>Ravi:25.0']);
  });

  test('two payers net out', () {
    final summary = computeSettlement(
      trip: _trip([_e('e1', 100), _e('e2', 60)]),
      split: TripSplit(
        people: const [_asha, _ravi],
        splits: {
          'e1': _s('e1', 'a', {'a': 1, 'r': 1}),
          'e2': _s('e2', 'r', {'a': 1, 'r': 1}),
        },
      ),
      usdRates: const {},
    );
    expect(_balance(summary, 'a'), 20);
    expect(_balance(summary, 'r'), -20);
    expect(summary.transfers.single.from, _ravi);
    expect(summary.transfers.single.amount, 20);
  });

  test('multi-currency conversion uses the recap maths', () {
    // 10 USD at 80 INR per USD = 800 INR.
    final summary = computeSettlement(
      trip: _trip([_e('e1', 10, currency: 'USD')]),
      split: TripSplit(
        people: const [_asha, _ravi],
        splits: {'e1': _s('e1', 'a', {'a': 1, 'r': 1})},
      ),
      usdRates: const {'USD': 1.0, 'INR': 80.0},
    );
    expect(_balance(summary, 'a'), 400);
    expect(summary.currency, 'INR');
    expect(summary.missingRates, isEmpty);
  });

  test('an expense with no rate is excluded and reported with its count', () {
    final summary = computeSettlement(
      trip: _trip([_e('e1', 10, currency: 'JPY'), _e('e2', 20, currency: 'JPY'), _e('e3', 100)]),
      split: TripSplit(
        people: const [_asha, _ravi],
        splits: {
          'e1': _s('e1', 'a', {'a': 1, 'r': 1}),
          'e2': _s('e2', 'a', {'a': 1, 'r': 1}),
          'e3': _s('e3', 'a', {'a': 1, 'r': 1}),
        },
      ),
      usdRates: const {'USD': 1.0, 'INR': 80.0},
    );
    expect(summary.missingRates, {'JPY': 2});
    expect(_balance(summary, 'a'), 50);
    expect(summary.totalSplit, 100);
  });

  test('single person and settled groups have no transfers', () {
    final one = computeSettlement(
      trip: _trip([_e('e1', 100)]),
      split: TripSplit(people: const [_asha], splits: {'e1': _s('e1', 'a', {'a': 1})}),
      usdRates: const {},
    );
    expect(one.transfers, isEmpty);
    expect(one.isSettled, isTrue);
    expect(_balance(one, 'a'), 0);
    final even = computeSettlement(
      trip: _trip([_e('e1', 50), _e('e2', 50)]),
      split: TripSplit(
        people: const [_asha, _ravi],
        splits: {
          'e1': _s('e1', 'a', {'a': 1, 'r': 1}),
          'e2': _s('e2', 'r', {'a': 1, 'r': 1}),
        },
      ),
      usdRates: const {},
    );
    expect(even.isSettled, isTrue);
  });

  test('expenses without a split are counted and ignored', () {
    final summary = computeSettlement(
      trip: _trip([_e('e1', 100), _e('e2', 40), _e('e3', 5)]),
      split: TripSplit(
        people: const [_asha, _ravi],
        splits: {'e1': _s('e1', 'a', {'a': 1, 'r': 1})},
      ),
      usdRates: const {},
    );
    expect(summary.unsplitCount, 2);
    expect(summary.totalSplit, 100);
  });

  test('rounding never creates or loses a cent and transfers are at most n-1', () {
    final people = [for (var i = 0; i < 7; i++) SplitPerson(id: 'p$i', name: 'P$i')];
    final expenses = [for (var i = 0; i < 9; i++) _e('e$i', 10.01 + i * 3.37)];
    final splits = {
      for (var i = 0; i < 9; i++)
        'e$i': _s('e$i', 'p${i % 7}', {
          for (var j = 0; j < 7; j++)
            if ((i + j) % 3 != 0) 'p$j': 1.0 + (j % 3) * 0.5,
        }),
    };
    final summary = computeSettlement(
      trip: _trip(expenses),
      split: TripSplit(people: people, splits: splits),
      usdRates: const {},
    );
    expect(_sum(summary).abs(), lessThan(1e-9));
    expect(summary.transfers.length, lessThanOrEqualTo(people.length - 1));
    // Applying the transfers settles everyone.
    final after = {for (final b in summary.balances) b.person.id: b.balance};
    for (final t in summary.transfers) {
      after[t.from.id] = after[t.from.id]! + t.amount;
      after[t.to.id] = after[t.to.id]! - t.amount;
    }
    expect(after.values.every((v) => v.abs() < 1e-9), isTrue);
  });

  test('a split whose payer is unknown is skipped', () {
    final summary = computeSettlement(
      trip: _trip([_e('e1', 100)]),
      split: TripSplit(people: const [_asha], splits: {'e1': _s('e1', 'gone', {'a': 1})}),
      usdRates: const {},
    );
    expect(summary.totalSplit, 0);
    expect(_balance(summary, 'a'), 0);
  });

  group('with You in the group', () {
    const you = SplitPerson.you;

    test('default: You pay 90, equal three ways including You', () {
      final summary = computeSettlement(
        trip: _trip([_e('e1', 90)]),
        split: TripSplit(
          people: const [you, _asha, _ravi],
          splits: {'e1': _s('e1', youPersonId, {youPersonId: 1, 'a': 1, 'r': 1})},
        ),
        usdRates: const {},
      );
      expect(_balance(summary, youPersonId), 60);
      expect(_balance(summary, 'a'), -30);
      expect(_balance(summary, 'r'), -30);
      expect(summary.transfers.map((t) => (t.from.id, t.to.id, t.amount)),
          [('a', youPersonId, 30.0), ('r', youPersonId, 30.0)]);
      expect(_sum(summary).abs(), lessThan(1e-9));
    });

    test('custom shares 2:1:1 with You paying', () {
      final summary = computeSettlement(
        trip: _trip([_e('e1', 100)]),
        split: TripSplit(
          people: const [you, _asha, _ravi],
          splits: {'e1': _s('e1', youPersonId, {youPersonId: 2, 'a': 1, 'r': 1})},
        ),
        usdRates: const {},
      );
      expect(_balance(summary, youPersonId), 50);
      expect(_balance(summary, 'a'), -25);
      expect(_balance(summary, 'r'), -25);
    });

    test('someone else pays and You owe them', () {
      final summary = computeSettlement(
        trip: _trip([_e('e1', 60)]),
        split: TripSplit(
          people: const [you, _asha, _ravi],
          splits: {'e1': _s('e1', 'a', {youPersonId: 1, 'a': 1, 'r': 1})},
        ),
        usdRates: const {},
      );
      expect(_balance(summary, youPersonId), -20);
      expect(summary.transfers.map((t) => (t.from.id, t.to.id, t.amount)),
          [(youPersonId, 'a', 20.0), ('r', 'a', 20.0)]);
    });

    test('You excluded: You pay but only Asha and Ravi share', () {
      final summary = computeSettlement(
        trip: _trip([_e('e1', 100)]),
        split: TripSplit(
          people: const [you, _asha, _ravi],
          splits: {'e1': _s('e1', youPersonId, {'a': 1, 'r': 1})},
        ),
        usdRates: const {},
      );
      expect(_balance(summary, youPersonId), 100);
      expect(_balance(summary, 'a'), -50);
      expect(summary.transfers.every((t) => t.to.isYou), isTrue);
    });

    test('You excluded and not the payer: You are not part of it', () {
      final summary = computeSettlement(
        trip: _trip([_e('e1', 100)]),
        split: TripSplit(
          people: const [you, _asha, _ravi],
          splits: {'e1': _s('e1', 'a', {'a': 1, 'r': 1})},
        ),
        usdRates: const {},
      );
      expect(_balance(summary, youPersonId), 0);
      expect(summary.transfers.single.from.id, 'r');
    });

    test('rounding: 100.00 three ways puts the odd cent on the first in the list, every time', () {
      final split = TripSplit(
        people: const [you, _asha, _ravi],
        splits: {'e1': _s('e1', 'a', {youPersonId: 1, 'a': 1, 'r': 1})},
      );
      for (var i = 0; i < 3; i++) {
        final summary = computeSettlement(trip: _trip([_e('e1', 100)]), split: split, usdRates: const {});
        expect(_balance(summary, youPersonId), -33.34);
        expect(_balance(summary, 'r'), -33.33);
        expect(_balance(summary, 'a'), 66.67);
        expect(_sum(summary).abs(), lessThan(1e-9));
      }
    });

    test('an old expense that never included You does not charge You', () {
      final summary = computeSettlement(
        trip: _trip([_e('old', 90)]),
        split: TripSplit(
          people: const [you, _asha, _ravi],
          splits: {'old': _s('old', 'a', {'a': 1, 'r': 2})},
        ),
        usdRates: const {},
      );
      expect(_balance(summary, youPersonId), 0);
      expect(_balance(summary, 'a'), 60);
      expect(_balance(summary, 'r'), -60);
    });

    test('amounts are in the trip currency', () {
      final summary = computeSettlement(
        trip: _trip([_e('e1', 10, currency: 'USD')], currency: 'INR'),
        split: TripSplit(
          people: const [you, _asha],
          splits: {'e1': _s('e1', youPersonId, {youPersonId: 1, 'a': 1})},
        ),
        usdRates: const {'USD': 1.0, 'INR': 80.0},
      );
      expect(summary.currency, 'INR');
      expect(summary.transfers.single.amount, 400);
    });
  });

  group('with 30 people', () {
    final people = [
      SplitPerson.you,
      for (var i = 1; i <= 30; i++) SplitPerson(id: 'p$i', name: 'P$i'),
    ];

    test('1,000.00 in 31 ways: every part is within one cent and the balances sum to zero', () {
      final shares = {for (final p in people) p.id: 1.0};
      final summary = computeSettlement(
        trip: _trip([_e('e1', 1000)]),
        split: TripSplit(people: people, splits: {'e1': _s('e1', 'you', shares)}),
        usdRates: const {},
      );
      // 1000.00 / 31 = 32.258...: 100000 cents, 31 people, 3226 or 3225 cents.
      final parts = [for (final p in people.skip(1)) -_balance(summary, p.id)];
      expect(parts.every((v) => v == 32.26 || v == 32.25), isTrue);
      expect(_sum(summary), closeTo(0, 1e-9));
      expect(summary.transfers, hasLength(30));
      expect(summary.totalSplit, 1000);
    });

    test('everyone except two: the two are untouched', () {
      final shares = {for (final p in people) if (p.id != 'p5' && p.id != 'p6') p.id: 1.0};
      final summary = computeSettlement(
        trip: _trip([_e('e1', 290)]),
        split: TripSplit(people: people, splits: {'e1': _s('e1', 'you', shares)}),
        usdRates: const {},
      );
      expect(_balance(summary, 'p5'), 0);
      expect(_balance(summary, 'p6'), 0);
      expect(_balance(summary, 'p1'), -10);
      expect(_balance(summary, 'you'), 290 - 10);
    });

    test('many expenses with many payers settle quickly and exactly', () {
      final expenses = [for (var i = 0; i < 300; i++) _e('e$i', 100.0 + i * 7.13)];
      final splits = {
        for (var i = 0; i < 300; i++)
          'e$i': _s('e$i', people[i % people.length].id, {
            for (final p in people)
              if ((p.id.hashCode + i) % 5 != 0) p.id: 1.0 + (i % 3),
          }),
      };
      final watch = Stopwatch()..start();
      final summary = computeSettlement(
        trip: _trip(expenses),
        split: TripSplit(people: people, splits: splits),
        usdRates: const {},
      );
      watch.stop();
      expect(watch.elapsedMilliseconds, lessThan(500));
      expect(_sum(summary), closeTo(0, 1e-6));
      expect(summary.transfers.length, lessThanOrEqualTo(30));
    });
  });

  group('settle-up line order', () {
    // You paid nothing; Asha paid 100 and Ravi paid 30, all shared by You, Asha and Ravi
    // unequally so that the greedy pairing depends on the amounts.
    TripSplit split({List<Settlement> settlements = const []}) => TripSplit(
          people: const [SplitPerson.you, _asha, _ravi],
          splits: {
            'e1': _s('e1', 'a', {'you': 1, 'a': 1}),
            'e2': _s('e2', 'r', {'you': 1, 'r': 1}),
          },
          settlements: settlements,
        );

    List<String> order(SplitSummary s) => [for (final t in s.transfers) '${t.from.id}>${t.to.id}'];

    test('lines are ordered by who pays, then who receives, not by amount', () {
      final summary = computeSettlement(trip: _trip([_e('e1', 100), _e('e2', 30)]), split: split(), usdRates: const {});
      // You owe Asha 50 and Ravi 15: the larger line first or last must not matter.
      expect(order(summary), ['you>a', 'you>r']);
    });

    test('a partial payment on the larger line does not move any line', () {
      final before = computeSettlement(trip: _trip([_e('e1', 100), _e('e2', 30)]), split: split(), usdRates: const {});
      // After paying Asha 40, Asha is owed 10 and Ravi 15, so Ravi is now the larger line.
      final after = computeSettlement(
        trip: _trip([_e('e1', 100), _e('e2', 30)]),
        split: split(settlements: [
          Settlement(id: 's1', fromId: 'you', toId: 'a', amountMinor: 4000, currency: 'INR', date: DateTime.utc(2030, 1, 3)),
        ]),
        usdRates: const {},
      );
      expect(order(after), order(before));
      expect(after.transfers.map((t) => t.amount), [10.0, 15.0]);
    });

    test('the order is the same for the same people however the amounts fall', () {
      for (final paid in [0, 1000, 4999, 5000]) {
        final summary = computeSettlement(
          trip: _trip([_e('e1', 100), _e('e2', 30)]),
          split: split(settlements: [
            if (paid > 0)
              Settlement(id: 's', fromId: 'you', toId: 'a', amountMinor: paid, currency: 'INR', date: DateTime.utc(2030, 1, 3)),
          ]),
          usdRates: const {},
        );
        final ids = order(summary);
        expect(ids, [...ids]..sort(), reason: 'paid $paid');
      }
    });
  });
}
