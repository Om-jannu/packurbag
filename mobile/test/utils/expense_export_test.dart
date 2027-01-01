import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/split_models.dart';
import 'package:packurbag/models/expense.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/utils/csv_encoder.dart';
import 'package:packurbag/utils/expense_export.dart';

const asha = SplitPerson(id: 'a', name: 'Asha');
const ravi = SplitPerson(id: 'r', name: 'Ravi');

Expense exp(String id, String title, double amount, int day, {String cur = 'INR', String cat = 'Food'}) =>
    Expense(id: id, title: title, amount: amount, currency: cur, category: cat, date: DateTime(2026, 3, day));

Trip tripOf(List<Expense> e) => Trip(
      id: 't',
      title: 'Goa, "Trip"',
      destination: 'Goa',
      startDate: DateTime.utc(2026, 3, 1),
      endDate: DateTime.utc(2026, 3, 5),
      expenses: e,
    );

String cell(Object? c) => c is CsvRaw ? c.text : '$c';

void main() {
  test('single payer, equal split, oldest first, header first', () {
    final split = TripSplit(
      people: const [SplitPerson.you, asha, ravi],
      splits: {
        'e2': const ExpenseSplit(expenseId: 'e2', paidById: 'a', shares: {'you': 1, 'a': 1, 'r': 1}),
      },
    );
    final out = buildExpenseExport(trip: tripOf([exp('e2', 'Dinner', 1000, 3), exp('e1', 'Taxi', 50, 2)]), split: split);
    expect(out.expenses.first, expensesHeader);
    expect(out.expenses[1][1], 'Taxi');
    final row = out.expenses[2];
    expect(row[0], '2026-03-03');
    expect(cell(row[3]), '1000.00');
    expect(row.sublist(5).map(cell), ['Asha', 'Equal', 'You 333.34; Asha 333.33; Ravi 333.33']);
    expect(out.expenses[1].sublist(5).map(cell), ['', 'Not split', '']);
  });

  test('two payers and percent / exact / shares modes', () {
    final split = TripSplit(
      people: const [SplitPerson.you, asha],
      splits: {
        'e1': const ExpenseSplit(
          expenseId: 'e1',
          paidById: 'a',
          shares: {'you': 50, 'a': 50},
          mode: SplitMode.percent,
          payers: {'a': 60, 'you': 40},
        ),
        'e2': const ExpenseSplit(
          expenseId: 'e2',
          paidById: 'you',
          shares: {'you': 30, 'a': 70},
          mode: SplitMode.exact,
        ),
        'e3': const ExpenseSplit(expenseId: 'e3', paidById: 'you', shares: {'you': 2, 'a': 1}),
      },
    );
    final out = buildExpenseExport(
      trip: tripOf([exp('e1', 'A', 1000, 1), exp('e2', 'B', 100, 2), exp('e3', 'C', 90, 3)]),
      split: split,
    );
    expect(out.expenses[1].sublist(5).map(cell), ['Asha 600.00; You 400.00', 'Percent', 'You 500.00; Asha 500.00']);
    expect(out.expenses[2].sublist(5).map(cell), ['You', 'Exact amounts', 'You 30.00; Asha 70.00']);
    expect(out.expenses[3].sublist(5).map(cell), ['You', 'Shares', 'You 60.00; Asha 30.00']);
  });

  test('a removed person keeps their name and youName replaces You', () {
    final split = TripSplit(
      people: const [SplitPerson.you],
      former: const [ravi],
      splits: {
        'e1': const ExpenseSplit(expenseId: 'e1', paidById: 'r', shares: {'you': 1, 'r': 1}),
      },
    );
    final out = buildExpenseExport(trip: tripOf([exp('e1', 'Lunch', 10, 1)]), split: split, youName: 'Om');
    expect(out.expenses[1].sublist(5).map(cell), ['Ravi', 'Equal', 'Om 5.00; Ravi 5.00']);
  });

  test('payment rows say who recorded them', () {
    final split = TripSplit(
      people: const [SplitPerson.you, asha],
      settlements: [
        Settlement(id: 's2', fromId: 'a', toId: 'you', amountMinor: 2500, currency: 'INR', date: DateTime(2026, 3, 4), note: 'cash'),
        Settlement(
          id: 's1',
          fromId: 'you',
          toId: 'a',
          amountMinor: 1000,
          currency: 'INR',
          date: DateTime(2026, 3, 2),
          source: SettlementSource.upiPrompt,
        ),
      ],
    );
    final out = buildExpenseExport(trip: tripOf([]), split: split);
    expect(out.payments.first, paymentsHeader);
    expect(out.payments[1].map(cell), ['2026-03-02', 'You', 'Asha', '10.00', 'INR', 'Marked by you after paying with UPI', '']);
    expect(out.payments[2].map(cell), ['2026-03-04', 'Asha', 'You', '25.00', 'INR', 'Recorded by you', 'cash']);
  });

  test('exports never contain UPI ids', () {
    final split = TripSplit(people: const [SplitPerson.you, SplitPerson(id: 'a', name: 'Asha', upi: 'asha@okbank')]);
    final out = buildExpenseExport(trip: tripOf([exp('e1', 'x', 1, 1)]), split: split);
    expect(out.expenses.toString() + out.payments.toString(), isNot(contains('okbank')));
    expect(expenseReportText(trip: tripOf([]), split: split), isNot(contains('okbank')));
  });

  test('budgetCsv keeps the old columns and quotes the title', () {
    final csv = budgetCsv(tripOf([exp('e1', 'Tea, "chai"', 12.5, 2), exp('e0', 'Bus', 100, 1, cur: 'USD', cat: 'Transport')]));
    expect(
      csv,
      '\uFEFFDate,Title,Category,Amount,Currency\r\n'
      '2026-03-01,Bus,Transport,100.0,USD\r\n'
      '2026-03-02,"Tea, ""chai""",Food,12.5,INR\r\n',
    );
  });

  test('exportFileName slugs the title', () {
    expect(exportFileName('Goa, "Trip"', 'settle-up', 'png'), 'goa-trip-settle-up.png');
    expect(exportFileName('李雷', 'expenses', 'csv'), 'trip-expenses.csv');
  });
}
