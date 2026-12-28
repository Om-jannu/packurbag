import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/models/expense.dart';
import 'package:packurbag/models/itinerary_item.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/utils/trip_recap.dart';

void main() {
  final start = DateTime.utc(2026, 3, 1);
  Expense expense(String id, double amount, String currency, String category) =>
      Expense(id: id, title: id, amount: amount, currency: currency, category: category, date: start);
  ItineraryItem item(String id, DateTime date, {bool done = false}) =>
      ItineraryItem(id: id, text: id, date: date, completed: done);

  Trip trip({
    List<Expense> expenses = const [],
    List<ItineraryItem> itinerary = const [],
    DateTime? end,
    double? budget,
  }) =>
      Trip(
        id: 't1',
        title: 'Goa',
        destination: 'Goa, India',
        startDate: start,
        endDate: end ?? DateTime.utc(2026, 3, 5),
        budgetCurrency: 'INR',
        budgetAmount: budget,
        expenses: expenses,
        itinerary: itinerary,
      );

  test('counts days, items, completed items and days with something planned', () {
    final recap = computeRecap(trip(itinerary: [
      item('a', DateTime.utc(2026, 3, 1), done: true),
      item('b', DateTime.utc(2026, 3, 1)),
      item('c', DateTime.utc(2026, 3, 3), done: true),
    ]));
    expect(recap.destination, 'Goa, India');
    expect(recap.dayCount, 5);
    expect(recap.itineraryItems, 3);
    expect(recap.completedItems, 2);
    expect(recap.daysWithItems, 2);
  });

  test('a one-day trip is one day', () {
    expect(computeRecap(trip(end: start)).dayCount, 1);
  });

  test('zero expenses gives no categories and a zero total', () {
    final recap = computeRecap(trip(budget: 1000));
    expect(recap.categories, isEmpty);
    expect(recap.totalSpent, 0);
    expect(recap.expenseCount, 0);
    expect(recap.budgetAmount, 1000);
  });

  test('without rates only budget-currency spending counts, others are listed', () {
    final recap = computeRecap(trip(expenses: [
      expense('1', 100, 'INR', 'Food'),
      expense('2', 50, 'INR', 'Food'),
      expense('3', 10, 'USD', 'Transport'),
    ]));
    expect(recap.totalSpent, 150);
    expect(recap.unconverted, {'USD'});
    final food = recap.categories.firstWhere((c) => c.category == 'Food');
    expect(food.byCurrency, {'INR': 150});
    expect(food.converted, 150);
    final transport = recap.categories.firstWhere((c) => c.category == 'Transport');
    expect(transport.byCurrency, {'USD': 10});
    expect(transport.unconverted, {'USD'});
  });

  test('with rates mixed currencies are converted and sorted by size', () {
    final recap = computeRecap(
      trip(expenses: [
        expense('1', 100, 'INR', 'Food'),
        expense('2', 10, 'USD', 'Transport'),
        expense('3', 5, 'XYZ', 'Other'),
      ]),
      usdRates: {'USD': 1, 'INR': 80},
    );
    expect(recap.totalSpent, 900);
    expect(recap.unconverted, {'XYZ'});
    expect(recap.categories.map((c) => c.category), ['Transport', 'Food', 'Other']);
    expect(recap.categories.first.converted, 800);
    expect(recap.categories.last.converted, 0);
  });

  test('a category with INR and USD is one converted total, USD kept as entered', () {
    final recap = computeRecap(
      trip(expenses: [
        expense('1', 100, 'INR', 'Activities'),
        expense('2', 25, 'USD', 'Activities'),
      ]),
      usdRates: {'USD': 1, 'INR': 80},
    );
    final activities = recap.categories.single;
    expect(activities.converted, 2100);
    expect(activities.byCurrency, {'INR': 100, 'USD': 25});
    expect(activities.unconverted, isEmpty);
    expect(recap.totalSpent, 2100);
    expect(recap.unconverted, isEmpty);
  });

  test('without rates a USD amount is never added to INR bars', () {
    final recap = computeRecap(trip(expenses: [
      expense('1', 100, 'INR', 'Activities'),
      expense('2', 25, 'USD', 'Activities'),
    ]));
    final activities = recap.categories.single;
    expect(activities.converted, 100);
    expect(activities.unconverted, {'USD'});
    expect(recap.totalSpent, 100);
    expect(recap.unconverted, {'USD'});
  });
}
