import '../models/trip.dart';
import '../utils.dart';

/// Spending in one expense category.
class CategorySpend {
  const CategorySpend({
    required this.category,
    required this.byCurrency,
    this.converted,
    this.unconverted = const {},
  });

  final String category;

  /// The sum per currency, as entered.
  final Map<String, double> byCurrency;

  /// The category total in the trip's budget currency, counting only the
  /// currencies that could be converted.
  final double? converted;

  /// Currencies left out of [converted] because no rate was available.
  final Set<String> unconverted;
}

/// What a finished (or planned) trip looked like, computed from the trip
/// already on the phone. Nothing here touches the network.
class TripRecap {
  const TripRecap({
    required this.destination,
    required this.dayCount,
    required this.itineraryItems,
    required this.completedItems,
    required this.daysWithItems,
    required this.categories,
    required this.expenseCount,
    required this.budgetCurrency,
    required this.budgetAmount,
    required this.totalSpent,
    required this.unconverted,
  });

  final String destination;
  final int dayCount;
  final int itineraryItems;
  final int completedItems;
  final int daysWithItems;

  /// Highest converted total first.
  final List<CategorySpend> categories;
  final int expenseCount;
  final String budgetCurrency;
  final double? budgetAmount;

  /// Everything that could be converted to [budgetCurrency]; expenses in
  /// [unconverted] currencies are not included.
  final double totalSpent;

  /// Currencies not included in [totalSpent].
  final Set<String> unconverted;
}

/// Builds the recap for [trip]. [usdRates] are USD-based rates (live or the
/// saved copy); without them only expenses already in the budget currency are
/// summed into [TripRecap.totalSpent].
TripRecap computeRecap(Trip trip, {Map<String, double>? usdRates}) {
  final first = calendarDayOf(trip.startDate);
  final last = calendarDayOf(trip.endDate);
  final days = last.difference(first).inDays + 1;
  final rates = usdRates ?? const <String, double>{};
  const converter = _Converter();

  final perCategory = <String, Map<String, double>>{};
  for (final expense in trip.expenses) {
    final sums = perCategory.putIfAbsent(expense.category, () => {});
    sums[expense.currency] = (sums[expense.currency] ?? 0) + expense.amount;
  }

  final categories = <CategorySpend>[];
  var total = 0.0;
  final missing = <String>{};
  for (final entry in perCategory.entries) {
    var converted = 0.0;
    final unconverted = <String>{};
    for (final sum in entry.value.entries) {
      final value = converter.convert(sum.value, sum.key, trip.budgetCurrency, rates);
      if (value == null) {
        unconverted.add(sum.key);
      } else {
        converted += value;
      }
    }
    total += converted;
    missing.addAll(unconverted);
    categories.add(CategorySpend(
      category: entry.key,
      byCurrency: Map.unmodifiable(entry.value),
      converted: converted,
      unconverted: unconverted,
    ));
  }
  categories.sort((a, b) => (b.converted ?? 0).compareTo(a.converted ?? 0));

  final itemDays = <DateTime>{
    for (final item in trip.itinerary) calendarDayOf(item.date),
  };

  return TripRecap(
    destination: trip.destination,
    dayCount: days < 1 ? 1 : days,
    itineraryItems: trip.itinerary.length,
    completedItems: trip.itinerary.where((item) => item.completed).length,
    daysWithItems: itemDays.length,
    categories: categories,
    expenseCount: trip.expenses.length,
    budgetCurrency: trip.budgetCurrency,
    budgetAmount: trip.budgetAmount,
    totalSpent: total,
    unconverted: missing,
  );
}

/// The same USD-based maths as `CurrencyRepository.convert`, kept here so this
/// stays a pure function with no repository or API client.
class _Converter {
  const _Converter();

  double? convert(double amount, String from, String to, Map<String, double> rates) {
    if (from == to) return amount;
    final fromRate = rates[from];
    final toRate = rates[to];
    if (fromRate == null || toRate == null) return null;
    return amount / fromRate * toRate;
  }
}
