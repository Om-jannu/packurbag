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
    this.settlements = const [],
    this.totalSettled = 0,
    this.owedShare = const {},
    this.missingSettlementRates = const {},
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

  /// The payments the user recorded, newest first. They are already netted
  /// into [balances] and [transfers].
  final List<Settlement> settlements;

  /// Total of the counted [settlements] in [currency].
  final double totalSettled;

  /// Each person's share of the cost of the split expenses, by person id, in
  /// [currency]. Adds up to [totalSplit].
  final Map<String, double> owedShare;

  /// Recorded payments left out because no exchange rate was available:
  /// currency code to number of payments.
  final Map<String, int> missingSettlementRates;

  bool get isSettled => transfers.isEmpty;
}

/// Works out who owes whom for the split expenses of [trip].
///
/// Each split expense is converted to the trip's budget currency with the same
/// `amount / fromRate * toRate` as the recap and the Budget tab. One without a
/// rate is left out and reported in [SplitSummary.missingRates]. Everything is
/// counted in whole hundredths so totals are exact: the payers are credited
/// what they paid, each person taking part is charged their share (both with
/// [allocateCents], the rounding remainder going to the largest fractional
/// parts), so the balances always add up to zero. Recorded payments are then
/// netted: a payment raises the payer's balance and lowers the receiver's.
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
  final owedCents = <String, int>{};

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
    final multi = entry.payers;
    final payerWeights = <String, double>{
      for (final p in split.everyone)
        if (multi == null ? p.id == entry.paidById : (multi[p.id] ?? 0) > 0) p.id: multi == null ? 1.0 : multi[p.id]!,
    };
    if (participants.isEmpty || payerWeights.isEmpty) continue;
    totalCents += total;
    for (final e in allocateCents(total, payerWeights).entries) {
      cents[e.key] = cents[e.key]! + e.value;
      paidCents[e.key] = (paidCents[e.key] ?? 0) + e.value;
    }
    final owed = allocateCents(total, {for (final id in participants) id: entry.shares[id]!});
    for (final e in owed.entries) {
      cents[e.key] = cents[e.key]! - e.value;
      owedCents[e.key] = (owedCents[e.key] ?? 0) + e.value;
    }
  }
  // Recorded payments: paying moves the payer's balance toward zero; paying
  // more than owed flips the direction.
  final missingSettlements = <String, int>{};
  var settledCents = 0;
  for (final x in split.settlements) {
    if (!cents.containsKey(x.fromId) || !cents.containsKey(x.toId)) continue;
    final converted = _convert(x.amount, x.currency, currency, usdRates);
    if (converted == null) {
      missingSettlements[x.currency] = (missingSettlements[x.currency] ?? 0) + 1;
      continue;
    }
    final amount = (converted * 100).round();
    if (amount <= 0) continue;
    cents[x.fromId] = cents[x.fromId]! + amount;
    cents[x.toId] = cents[x.toId]! - amount;
    settledCents += amount;
  }
  // Newest first; on the same day the one recorded last comes first.
  final order = {for (var i = 0; i < split.settlements.length; i++) split.settlements[i]: i};
  final newestFirst = [...split.settlements]..sort((a, b) {
      final c = b.date.compareTo(a.date);
      return c != 0 ? c : order[b]!.compareTo(order[a]!);
    });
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
    settlements: newestFirst,
    totalSettled: settledCents / 100,
    owedShare: {for (final e in owedCents.entries) e.key: e.value / 100},
    missingSettlementRates: missingSettlements,
  );
}

/// Splits [totalCents] between the keys of [weights] (each above 0) in
/// proportion to their weights. Everything is whole cents: each part is
/// rounded down and the leftover cents go to the largest fractional parts
/// (ties to the earlier key), so the parts always add up to [totalCents].
/// Settle-up and the expense form's preview both use it.
Map<String, int> allocateCents(int totalCents, Map<String, double> weights) {
  final ids = weights.keys.toList();
  if (ids.isEmpty || totalCents <= 0) return {for (final id in ids) id: 0};
  final weightSum = weights.values.fold<double>(0, (sum, w) => sum + w);
  final owed = <String, int>{};
  final fractions = <String, double>{};
  var assigned = 0;
  for (final id in ids) {
    final exact = totalCents * weights[id]! / weightSum;
    final whole = exact.floor();
    owed[id] = whole;
    fractions[id] = exact - whole;
    assigned += whole;
  }
  final order = {for (var i = 0; i < ids.length; i++) ids[i]: i};
  final byFraction = [...ids]..sort((a, b) {
      final c = fractions[b]!.compareTo(fractions[a]!);
      return c != 0 ? c : order[a]!.compareTo(order[b]!);
    });
  for (var i = 0; i < totalCents - assigned; i++) {
    final id = byFraction[i % byFraction.length];
    owed[id] = owed[id]! + 1;
  }
  return owed;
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
  // Greedy pairing finds lines in order of size, so a partial payment could
  // move a line from second to fourth. Show them by person instead: the
  // payer's place in [people] (You first, then the order people were added),
  // then the receiver's. The order then depends only on who is in the lines,
  // never on the amounts.
  final rank = {for (var i = 0; i < people.length; i++) people[i].id: i};
  transfers.sort((a, b) {
    final c = rank[a.from.id]!.compareTo(rank[b.from.id]!);
    return c != 0 ? c : rank[a.to.id]!.compareTo(rank[b.to.id]!);
  });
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
