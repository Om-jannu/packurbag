import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/trip_edits.dart';
import 'package:packurbag/models/expense.dart';
import 'package:packurbag/models/itinerary_item.dart';
import 'package:packurbag/models/packing_item.dart';
import 'package:packurbag/models/trip.dart';

void main() {
  final day = DateTime.utc(2025, 1, 2);
  final trip = Trip(
    id: 't1',
    title: 'Goa',
    destination: 'Goa',
    startDate: DateTime.utc(2025, 1, 1),
    endDate: DateTime.utc(2025, 1, 5),
    itinerary: [
      ItineraryItem(id: 'i1', text: 'Beach', date: day),
      ItineraryItem(id: 'i2', text: 'Fort', date: day),
    ],
    packingItems: const [
      PackingItem(id: 'p1', text: 'Towel'),
      PackingItem(id: 'p2', text: 'Hat'),
    ],
    expenses: [
      Expense(id: 'e1', title: 'Taxi', amount: 300, date: day),
      Expense(id: 'e2', title: 'Lunch', amount: 500, date: day),
    ],
  );

  test('updateItineraryItem changes only the matching item', () {
    final updated = updateItineraryItem(trip, 'i2', (i) => i.copyWith(completed: true));
    expect(updated.itinerary.map((i) => i.completed), [false, true]);
    expect(updated.packingItems, trip.packingItems);
  });

  test('removeItineraryItem drops the matching item', () {
    expect(removeItineraryItem(trip, 'i1').itinerary.map((i) => i.id), ['i2']);
  });

  test('updatePackingItem changes only the matching item', () {
    final updated = updatePackingItem(trip, 'p1', (i) => i.copyWith(packed: true, text: 'Big towel'));
    expect(updated.packingItems.first, const PackingItem(id: 'p1', text: 'Big towel', packed: true));
    expect(updated.packingItems.last, trip.packingItems.last);
  });

  test('removePackingItem drops the matching item', () {
    expect(removePackingItem(trip, 'p2').packingItems.map((i) => i.id), ['p1']);
  });

  test('updateExpense changes only the matching expense', () {
    final updated = updateExpense(trip, 'e2', (e) => e.copyWith(amount: 650, currency: 'EUR'));
    expect(updated.expenses.last.amount, 650);
    expect(updated.expenses.last.currency, 'EUR');
    expect(updated.expenses.first, trip.expenses.first);
  });

  test('removeExpense drops the matching expense', () {
    expect(removeExpense(trip, 'e1').expenses.map((e) => e.id), ['e2']);
  });

  test('addExpense appends the expense', () {
    final added = Expense(id: 'e3', title: 'Bus', amount: 50, date: day);
    expect(addExpense(trip, added).expenses.map((e) => e.id), ['e1', 'e2', 'e3']);
  });

  test('an unknown id leaves the trip as it was', () {
    expect(updateItineraryItem(trip, 'nope', (i) => i.copyWith(text: 'x')), trip);
    expect(removePackingItem(trip, 'nope'), trip);
    expect(removeExpense(trip, 'nope'), trip);
  });
}
