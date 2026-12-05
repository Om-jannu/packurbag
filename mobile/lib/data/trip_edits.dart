import '../models/expense.dart';
import '../models/itinerary_item.dart';
import '../models/packing_item.dart';
import '../models/trip.dart';

// Pure helpers that apply one saved change to a trip, so the screens can
// patch the list they already have (see TripsNotifier.updateTripLocally)
// instead of downloading every trip again after each tick or edit.

Trip updateItineraryItem(
  Trip trip,
  String itemId,
  ItineraryItem Function(ItineraryItem item) change,
) =>
    trip.copyWith(
      itinerary: [
        for (final item in trip.itinerary) item.id == itemId ? change(item) : item,
      ],
    );

Trip removeItineraryItem(Trip trip, String itemId) => trip.copyWith(
      itinerary: [
        for (final item in trip.itinerary)
          if (item.id != itemId) item,
      ],
    );

Trip updatePackingItem(
  Trip trip,
  String itemId,
  PackingItem Function(PackingItem item) change,
) =>
    trip.copyWith(
      packingItems: [
        for (final item in trip.packingItems) item.id == itemId ? change(item) : item,
      ],
    );

Trip removePackingItem(Trip trip, String itemId) => trip.copyWith(
      packingItems: [
        for (final item in trip.packingItems)
          if (item.id != itemId) item,
      ],
    );

Trip updateExpense(
  Trip trip,
  String expenseId,
  Expense Function(Expense expense) change,
) =>
    trip.copyWith(
      expenses: [
        for (final expense in trip.expenses)
          expense.id == expenseId ? change(expense) : expense,
      ],
    );

Trip removeExpense(Trip trip, String expenseId) => trip.copyWith(
      expenses: [
        for (final expense in trip.expenses)
          if (expense.id != expenseId) expense,
      ],
    );

Trip addExpense(Trip trip, Expense expense) =>
    trip.copyWith(expenses: [...trip.expenses, expense]);
