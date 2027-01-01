import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/split_models.dart';
import 'package:packurbag/models/expense.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/utils/expense_story.dart';
import 'package:packurbag/utils/itinerary_pdf.dart';
import 'package:packurbag/utils/split_settlement.dart';

Expense exp(String id, String title, double amount, int day, {String cur = 'INR', String cat = 'Food'}) =>
    Expense(id: id, title: title, amount: amount, currency: cur, category: cat, date: DateTime.utc(2026, 3, day));

Trip tripOf(List<Expense> e) => Trip(
      id: 't',
      title: 'Goa trip',
      destination: 'Goa',
      startDate: DateTime.utc(2026, 3, 1),
      endDate: DateTime.utc(2026, 3, 4),
      budgetCurrency: 'INR',
      expenses: e,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final expenses = [
    exp('e1', 'Hotel', 2000, 1, cat: 'Stay'),
    exp('e2', 'Lunch', 400, 2),
    exp('e3', 'Dinner', 600, 2),
    exp('e4', 'Bus', 100, 3, cat: 'Transport'),
    exp('e5', 'Snacks', 50, 3),
  ];

  test('categories are ordered, capped at three, with their share of the total', () {
    final s = computeStory(tripOf([...expenses, exp('e6', 'Gift', 10, 4, cat: 'Shopping')]));
    expect(s.topCategories.map((c) => c.name), ['Stay', 'Food', 'Transport']);
    expect(s.totalSpent, 3160);
    expect(s.topCategories.first.share, closeTo(2000 / 3160, 1e-9));
  });

  test('biggest expense, average per day, priciest day and days with spending', () {
    final s = computeStory(tripOf(expenses));
    expect(s.biggestTitle, 'Hotel');
    expect(s.biggest, 2000);
    expect(s.dayCount, 4);
    expect(s.averagePerDay, closeTo(3150 / 4, 1e-9));
    expect(s.priciestDay, DateTime.utc(2026, 3, 1));
    expect(s.priciestDayAmount, 2000);
    expect(s.daysWithSpending, 3);
  });

  test('a multi-currency fixture converts with the rates; a missing rate is skipped and named', () {
    final trip = tripOf([
      exp('e1', 'Kayak', 25, 2, cur: 'USD', cat: 'Fun'),
      exp('e2', 'Lunch', 400, 2),
      exp('e3', 'Mystery', 99999, 3, cur: 'JPY', cat: 'Fun'),
    ]);
    final s = computeStory(trip, usdRates: const {'USD': 1.0, 'INR': 80.0});
    expect(s.totalSpent, 2400);
    expect(s.biggestTitle, 'Kayak');
    expect(s.biggest, 2000);
    expect(s.skippedExpenses, ['Mystery']);
    expect(s.unconverted, {'JPY'});
    expect(s.daysWithSpending, 1);
    final text = storyText(s);
    expect(text, contains('Not included: expenses in JPY'));
    expect(text, contains('skipped: Mystery'));
  });

  test('no split gives no per-person block; a split adds paid and share', () {
    final trip = tripOf(expenses.take(2).toList());
    expect(computeStory(trip).people, isEmpty);
    expect(storyText(computeStory(trip)), isNot(contains('Per person')));

    final split = TripSplit(
      people: const [SplitPerson.you, SplitPerson(id: 'a', name: 'Asha', upi: 'asha@okbank')],
      splits: {
        'e1': const ExpenseSplit(expenseId: 'e1', paidById: 'a', shares: {'you': 1, 'a': 1}),
        'e2': const ExpenseSplit(expenseId: 'e2', paidById: 'you', shares: {'you': 1, 'a': 1}),
      },
    );
    final summary = computeSettlement(trip: trip, split: split, usdRates: const {});
    final s = computeStory(trip, split: split, summary: summary, youName: 'Om');
    expect(s.people.map((p) => p.name), ['Om', 'Asha']);
    expect(s.people[0].paid, 400);
    expect(s.people[1].paid, 2000);
    expect(s.people[0].share, 1200);
    final text = storyText(s);
    expect(text, contains('Per person (INR):'));
    expect(text, contains('Asha paid 2,000.00'));
    expect(text, isNot(contains('okbank')));
    expect(text, endsWith('Made with Packurbag'));
  });

  test('an empty trip says there are no expenses yet', () {
    final s = computeStory(tripOf([]));
    expect(s.isEmpty, isTrue);
    expect(storyText(s), contains('No expenses yet.'));
  });

  test('the PDF is built, and non-Latin names are flagged by the font check', () async {
    final s = computeStory(tripOf(expenses));
    final bytes = await buildStoryPdf(s);
    expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
    final hindi = computeStory(tripOf([exp('e1', 'लाल किला', 10, 1)]));
    expect(await unsupportedCharacters(storyText(hindi)), contains('ल'));
  });
}
