import 'package:intl/intl.dart';

import '../data/split_models.dart';
import '../models/expense.dart';
import '../models/trip.dart';
import 'csv_encoder.dart';
import 'share_name.dart';
import 'split_settlement.dart';

/// The rows of the two CSV files of a trip's expense export. Each list starts
/// with its header row. Everything comes from what the user entered on this
/// phone.
class ExpenseExport {
  const ExpenseExport({required this.expenses, required this.payments});

  final List<List<Object?>> expenses;
  final List<List<Object?>> payments;
}

const expensesHeader = ['Date', 'Title', 'Category', 'Amount', 'Currency', 'Paid by', 'Split type', 'Shared with'];
const paymentsHeader = ['Date', 'From', 'To', 'Amount', 'Currency', 'Recorded as', 'Note'];

/// A file name like `goa-trip-expenses.csv` from a trip title.
String exportFileName(String title, String suffix, String extension) {
  final slug = title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  final base = slug.isEmpty ? 'trip' : slug;
  return '${base.length > 40 ? base.substring(0, 40) : base}-$suffix.$extension';
}

String splitModeLabel(SplitMode mode) => switch (mode) {
      SplitMode.equal => 'Equal',
      SplitMode.shares => 'Shares',
      SplitMode.percent => 'Percent',
      SplitMode.exact => 'Exact amounts',
    };

String settlementSourceLabel(SettlementSource source) =>
    source == SettlementSource.upiPrompt ? 'Marked by you after paying with UPI' : 'Recorded by you';

/// Who paid and who shares each expense, as text, in the expense's own
/// currency (no exchange rate needed): "Asha 600.00; You 400.00".
({String paidBy, String sharedWith}) describeSplit(
  Expense expense,
  ExpenseSplit split,
  Map<String, String> names,
) {
  final cents = (expense.amount * 100).round();
  String name(String id) => names[id] ?? 'Unknown';
  String list(Map<String, int> parts) =>
      parts.entries.where((e) => e.value > 0).map((e) => '${name(e.key)} ${(e.value / 100).toStringAsFixed(2)}').join('; ');
  final payers = split.payers;
  final paidBy = payers == null
      ? name(split.paidById)
      : list(allocateCents(cents, {for (final e in payers.entries) e.key: e.value}));
  final shares = {
    for (final e in split.shares.entries)
      if (e.value > 0) e.key: e.value,
  };
  return (paidBy: paidBy, sharedWith: list(allocateCents(cents, shares)));
}

Map<String, String> _names(TripSplit split, String youName) => {
      for (final p in split.everyone) p.id: p.isYou ? youName : p.name,
    };

/// The expenses and recorded payments of [trip] as CSV rows, oldest first.
/// [youName] replaces "You" because other people read the file.
ExpenseExport buildExpenseExport({required Trip trip, required TripSplit split, String youName = shareFallbackName}) {
  final day = DateFormat('yyyy-MM-dd');
  final names = _names(split, youName);
  final expenses = [...trip.expenses]..sort((a, b) => a.date.compareTo(b.date));
  final payments = [...split.settlements]..sort((a, b) => a.date.compareTo(b.date));
  return ExpenseExport(
    expenses: [
      expensesHeader,
      for (final e in expenses)
        () {
          final s = split.splits[e.id];
          final d = s == null ? null : describeSplit(e, s, names);
          return <Object?>[
            day.format(e.date),
            e.title,
            e.category,
            csvMoney(e.amount),
            e.currency,
            d?.paidBy ?? '',
            s == null ? 'Not split' : splitModeLabel(s.mode),
            d?.sharedWith ?? '',
          ];
        }(),
    ],
    payments: [
      paymentsHeader,
      for (final x in payments)
        [
          day.format(x.date),
          names[x.fromId] ?? 'Unknown',
          names[x.toId] ?? 'Unknown',
          csvMoney(x.amount),
          x.currency,
          settlementSourceLabel(x.source),
          x.note ?? '',
        ],
    ],
  );
}

/// The Budget tab's CSV: Date, Title, Category, Amount, Currency, oldest first.
String budgetCsv(Trip trip) {
  final day = DateFormat('yyyy-MM-dd');
  final expenses = [...trip.expenses]..sort((a, b) => a.date.compareTo(b.date));
  return encodeCsv([
    ['Date', 'Title', 'Category', 'Amount', 'Currency'],
    for (final e in expenses) [day.format(e.date), e.title, e.category, e.amount, e.currency],
  ]);
}

/// Every piece of user text the expense PDF prints, for the check that the
/// PDF font has all the characters.
String expenseReportText({required Trip trip, required TripSplit split, String youName = shareFallbackName}) {
  return [
    trip.title,
    trip.destination,
    youName,
    for (final e in trip.expenses) ...[e.title, e.category],
    for (final p in split.everyone) p.name,
    for (final x in split.settlements) x.note ?? '',
  ].join('\n');
}
