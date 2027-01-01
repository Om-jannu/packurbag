import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/split_models.dart';
import 'package:packurbag/models/expense.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/utils/expense_export.dart';
import 'package:packurbag/utils/expense_pdf.dart';
import 'package:packurbag/utils/itinerary_pdf.dart';
import 'package:packurbag/utils/split_settlement.dart';

Trip _trip(String person) => Trip(
      id: 't',
      title: 'Goa Escape',
      destination: 'Goa',
      startDate: DateTime.utc(2026, 3, 1),
      endDate: DateTime.utc(2026, 3, 5),
      expenses: [
        for (var i = 0; i < 60; i++)
          Expense(id: 'e$i', title: 'Item $i', amount: 10.0 + i, date: DateTime.utc(2026, 3, 2)),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  TripSplit splitFor(String name) => TripSplit(
        people: [SplitPerson.you, SplitPerson(id: 'a', name: name)],
        splits: {
          for (var i = 0; i < 60; i++)
            'e$i': ExpenseSplit(expenseId: 'e$i', paidById: i.isEven ? 'you' : 'a', shares: const {'you': 1, 'a': 1}),
        },
        settlements: [
          Settlement(id: 's', fromId: 'a', toId: 'you', amountMinor: 1000, currency: 'INR', date: DateTime(2026, 3, 3), note: 'cash'),
        ],
      );

  test('a PDF with a table, people, transfers and payments', () async {
    final trip = _trip('Asha');
    final split = splitFor('Asha');
    final summary = computeSettlement(trip: trip, split: split, usdRates: const {});
    final bytes = await buildExpensePdf(trip: trip, split: split, summary: summary, youName: 'Om');
    expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
    // 60 rows do not fit on one page.
    final count = RegExp(r'/Count (\d+)').firstMatch(latin1.decode(bytes));
    expect(int.parse(count!.group(1)!), greaterThan(1));
  });

  test('a trip with no expenses still produces a PDF', () async {
    final trip = _trip('x').copyWith(expenses: []);
    const split = TripSplit();
    final summary = computeSettlement(trip: trip, split: split, usdRates: const {});
    final bytes = await buildExpensePdf(trip: trip, split: split, summary: summary);
    expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
  });

  test('unsupportedCharacters flags Devanagari and CJK names, not Latin ones', () async {
    final trip = _trip('x');
    final latin = expenseReportText(trip: trip, split: splitFor('Ana José'));
    expect(await unsupportedCharacters(latin), isEmpty);
    final hindi = expenseReportText(trip: trip, split: splitFor('राज'));
    expect(await unsupportedCharacters(hindi), contains('र'));
    final cjk = expenseReportText(trip: trip, split: splitFor('李雷'));
    expect(await unsupportedCharacters(cjk), contains('李'));
  });
}
