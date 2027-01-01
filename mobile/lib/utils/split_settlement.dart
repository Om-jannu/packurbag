import '../data/split_models.dart';
import '../models/trip.dart';

/// What one person is owed (positive) or owes (negative), in [SplitSummary.currency].
class PersonBalance {
  const PersonBalance({required this.person, required this.balance});

  final SplitPerson person;
  final double balance;
}

/// One payment that helps settle up.
class Transfer {
  const Transfer({required this.from, required this.to, required this.amount});

  final SplitPerson from;
  final SplitPerson to;
  final double amount;
}

class SplitSummary {
  const SplitSummary({
    required this.currency,
    required this.balances,
    required this.transfers,
    required this.unsplitCount,
    required this.missingRates,
    required this.totalSplit,
    this.paid = const {},
  });

  /// The trip's budget currency; every amount here is in it.
  final String currency;
  final List<PersonBalance> balances;
  final List<Transfer> transfers;

  /// Expenses with no split, which are not part of the settlement.
  final int unsplitCount;

  /// Split expenses left out because no exchange rate was available:
  /// currency code to number of expenses.
  final Map<String, int> missingRates;

  /// Total of the expenses that are part of the settlement.
  final double totalSplit;

  /// What each person paid for the split expenses, by person id, in
  /// [currency]. Only people who paid something are listed.
  final Map<String, double> paid;

  bool get isSettled => transfers.isEmpty;
}

/// Works out who owes whom for the split expenses of [trip].
///
/// Each split expense is converted to the trip's budget currency with the same
/// `amount / fromRate * toRate` as the recap and the Budget tab. One without a
/// rate is left out and reported in [SplitSummary.missingRates]. Everything is
/// counted in whole hundredths so totals are exact: the payer is credited the
/// whole amount, each person taking part is charged their share, and the
/// rounding remainder goes to the largest fractional parts, so the balances
/// always add up to zero.
SplitSummary computeSettlement({
  required Trip trip,
  required TripSplit split,
  required Map<String, double> usdRates,
}) {
  final currency = trip.budgetCurrency;
  final cents = <String, int>{for (final p in split.everyone) p.id: 0};
  final missing = <String, int>{};
  var unsplit = 0;
  var totalCents = 0;
  final paidCents = <String, int>{};

  for (final expense in trip.expenses) {
    final entry = split.splits[expense.id];
    if (entry == null) {
      unsplit++;
      continue;
    }
    final converted = _convert(expense.amount, expense.currency, currency, usdRates);
    if (converted == null) {
      missing[expense.currency] = (missing[expense.currency] ?? 0) + 1;
      continue;
    }
    final total = (converted * 100).round();
    if (total <= 0) continue;
    final participants = [
      for (final p in split.everyone)
        if ((entry.shares[p.id] ?? 0) > 0) p.id,
    ];
    if (participants.isEmpty || !cents.containsKey(entry.paidById)) continue;

    totalCents += total;
    cents[entry.paidById] = cents[entry.paidById]! + total;
    paidCents[entry.paidById] = (paidCents[entry.paidById] ?? 0) + total;
    final shareSum = participants.fold<double>(0, (sum, id) => sum + entry.shares[id]!);
    final owed = <String, int>{};
    final fractions = <String, double>{};
    var assigned = 0;
    for (final id in participants) {
      final exact = total * entry.shares[id]! / shareSum;
      final whole = exact.floor();
      owed[id] = whole;
      fractions[id] = exact - whole;
      assigned += whole;
    }
    final order = {for (var i = 0; i < participants.length; i++) participants[i]: i};
    final byFraction = [...participants]..sort((a, b) {
        final c = fractions[b]!.compareTo(fractions[a]!);
        return c != 0 ? c : order[a]!.compareTo(order[b]!);
      });
    for (var i = 0; i < total - assigned; i++) {
      final id = byFraction[i % byFraction.length];
      owed[id] = owed[id]! + 1;
    }
    for (final id in participants) {
      cents[id] = cents[id]! - owed[id]!;
    }
  }

  return SplitSummary(
    currency: currency,
    balances: [
      for (final p in split.everyone)
        // A removed person is listed only while they still owe or are owed.
        if (cents[p.id] != 0 || !split.former.contains(p)) PersonBalance(person: p, balance: cents[p.id]! / 100),
    ],
    transfers: _settle(split.everyone, cents),
    unsplitCount: unsplit,
    missingRates: missing,
    totalSplit: totalCents / 100,
    paid: {for (final e in paidCents.entries) e.key: e.value / 100},
  );
}

/// Greedy settle-up: the person who owes most pays the person owed most, until
/// everyone is square. That needs at most n - 1 payments. The true minimum
/// number of payments is NP-hard to find, and this is the standard answer.
List<Transfer> _settle(List<SplitPerson> people, Map<String, int> cents) {
  final balance = [for (final p in people) cents[p.id]!];
  final transfers = <Transfer>[];
  while (true) {
    var debtor = -1;
    var creditor = -1;
    for (var i = 0; i < balance.length; i++) {
      if (balance[i] < 0 && (debtor < 0 || balance[i] < balance[debtor])) debtor = i;
      if (balance[i] > 0 && (creditor < 0 || balance[i] > balance[creditor])) creditor = i;
    }
    if (debtor < 0 || creditor < 0) break;
    final amount = balance[creditor] < -balance[debtor] ? balance[creditor] : -balance[debtor];
    balance[debtor] += amount;
    balance[creditor] -= amount;
    transfers.add(Transfer(from: people[debtor], to: people[creditor], amount: amount / 100));
  }
  return transfers;
}

/// The same USD-based maths as the recap and `CurrencyRepository.convert`.
double? _convert(double amount, String from, String to, Map<String, double> rates) {
  if (from == to) return amount;
  final fromRate = rates[from];
  final toRate = rates[to];
  if (fromRate == null || toRate == null || fromRate == 0) return null;
  return amount / fromRate * toRate;
}
