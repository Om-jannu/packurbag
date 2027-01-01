import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/split_models.dart';
import '../models/trip.dart';
import '../utils.dart';
import 'itinerary_pdf.dart';
import 'share_name.dart';
import 'split_settlement.dart';
import 'trip_recap.dart';

/// A category in the story: its converted total and share of the whole.
class StoryCategory {
  const StoryCategory({required this.name, required this.amount, required this.share});

  final String name;
  final double amount;

  /// 0..1 of the total spent.
  final double share;
}

/// One person's money in the split: what they paid and their share of the cost.
class StoryPerson {
  const StoryPerson({required this.name, required this.paid, required this.share});

  final String name;
  final double paid;
  final double share;
}

/// The spending of one trip told as a few facts, built from data already on
/// the phone. Every amount is in [currency], the trip's budget currency.
class ExpenseStory {
  const ExpenseStory({
    required this.title,
    required this.destination,
    required this.currency,
    required this.dayCount,
    required this.expenseCount,
    required this.totalSpent,
    required this.topCategories,
    required this.unconverted,
    required this.skippedExpenses,
    required this.daysWithSpending,
    required this.people,
    this.biggest,
    this.biggestTitle,
    this.averagePerDay,
    this.priciestDay,
    this.priciestDayAmount,
  });

  final String title;
  final String destination;
  final String currency;
  final int dayCount;
  final int expenseCount;
  final double totalSpent;
  final List<StoryCategory> topCategories;

  /// Currencies left out of the figures because no rate was available.
  final Set<String> unconverted;

  /// Titles of the expenses that could not be converted, so were not
  /// considered for the biggest expense.
  final List<String> skippedExpenses;
  final double? biggest;
  final String? biggestTitle;
  final double? averagePerDay;
  final DateTime? priciestDay;
  final double? priciestDayAmount;
  final int daysWithSpending;

  /// Empty when the trip has no split expenses.
  final List<StoryPerson> people;

  bool get isEmpty => expenseCount == 0;
}

double? _convert(double amount, String from, String to, Map<String, double> rates) {
  if (from == to) return amount;
  final fromRate = rates[from];
  final toRate = rates[to];
  if (fromRate == null || toRate == null || fromRate == 0) return null;
  return amount / fromRate * toRate;
}

/// Works out the story of [trip] with [computeRecap]. [split] and [summary]
/// (from `computeSettlement`) add the per-person block when expenses are
/// split; [usdRates] are USD-based rates.
ExpenseStory computeStory(
  Trip trip, {
  TripSplit? split,
  SplitSummary? summary,
  Map<String, double>? usdRates,
  String youName = shareFallbackName,
}) {
  final rates = usdRates ?? const <String, double>{};
  final recap = computeRecap(trip, usdRates: rates);

  final total = recap.totalSpent;
  final top = [
    for (final c in recap.categories.where((c) => (c.converted ?? 0) > 0).take(3))
      StoryCategory(name: c.category, amount: c.converted!, share: total <= 0 ? 0 : c.converted! / total),
  ];

  double? biggest;
  String? biggestTitle;
  final skipped = <String>[];
  final perDay = <DateTime, double>{};
  for (final e in trip.expenses) {
    final value = _convert(e.amount, e.currency, trip.budgetCurrency, rates);
    if (value == null) {
      skipped.add(e.title);
      continue;
    }
    if (biggest == null || value > biggest) {
      biggest = value;
      biggestTitle = e.title;
    }
    final day = calendarDayOf(e.date);
    perDay[day] = (perDay[day] ?? 0) + value;
  }

  DateTime? priciest;
  for (final entry in perDay.entries) {
    if (priciest == null || entry.value > perDay[priciest]!) priciest = entry.key;
  }

  final people = <StoryPerson>[];
  if (split != null && summary != null && split.splits.isNotEmpty) {
    for (final p in split.everyone) {
      final paid = summary.paid[p.id] ?? 0;
      final share = summary.owedShare[p.id] ?? 0;
      if (paid <= 0 && share <= 0) continue;
      people.add(StoryPerson(name: p.isYou ? youName : p.name, paid: paid, share: share));
    }
  }

  return ExpenseStory(
    title: trip.title,
    destination: trip.destination,
    currency: trip.budgetCurrency,
    dayCount: recap.dayCount,
    expenseCount: recap.expenseCount,
    totalSpent: total,
    topCategories: top,
    unconverted: recap.unconverted,
    skippedExpenses: skipped,
    biggest: biggest,
    biggestTitle: biggestTitle,
    averagePerDay: total > 0 ? total / recap.dayCount : null,
    priciestDay: priciest,
    priciestDayAmount: priciest == null ? null : perDay[priciest],
    daysWithSpending: perDay.length,
    people: people,
  );
}

final _amount = NumberFormat('#,##0.00', 'en_US');
String _m(double v, String currency) => '${_amount.format(v)} $currency';

/// The story as lines of plain text (also what the PDF prints).
List<String> storyLines(ExpenseStory s) {
  if (s.isEmpty) return ['No expenses yet.'];
  final c = s.currency;
  return [
    'Spent ${_m(s.totalSpent, c)} over ${s.dayCount} ${s.dayCount == 1 ? 'day' : 'days'}'
        '${s.averagePerDay == null ? '' : ', about ${_m(s.averagePerDay!, c)} a day'}.',
    if (s.topCategories.isNotEmpty) ...[
      'Top categories:',
      for (var i = 0; i < s.topCategories.length; i++)
        '${i + 1}. ${s.topCategories[i].name}: ${_m(s.topCategories[i].amount, c)} '
            '(${(s.topCategories[i].share * 100).round()}%)',
    ],
    if (s.biggest != null) 'Biggest expense: ${s.biggestTitle}, ${_m(s.biggest!, c)}.',
    if (s.priciestDay != null)
      'Priciest day: ${DateFormat('EEE d MMM').format(s.priciestDay!)}, ${_m(s.priciestDayAmount!, c)}.',
    'Spent something on ${s.daysWithSpending} of ${s.dayCount} ${s.dayCount == 1 ? 'day' : 'days'}.',
    if (s.people.isNotEmpty) ...[
      'Per person ($c):',
      for (final p in s.people) '${p.name} paid ${_amount.format(p.paid)}, share of cost ${_amount.format(p.share)}',
    ],
    if (s.unconverted.isNotEmpty || s.skippedExpenses.isNotEmpty)
      'Not included: expenses in ${(s.unconverted.toList()..sort()).join(', ')} (no exchange rate)'
          '${s.skippedExpenses.isEmpty ? '' : '; skipped: ${s.skippedExpenses.join(', ')}'}.',
  ];
}

/// The story as a message to share. It has no UPI ids or payment notes.
String storyText(ExpenseStory s) {
  return [
    '${s.title} · spending story',
    if (s.destination.trim().isNotEmpty) s.destination,
    '',
    ...storyLines(s),
    '',
    'Made with Packurbag',
  ].join('\n');
}

const _brand = PdfColor.fromInt(0xFF075E72);
const _muted = PdfColor.fromInt(0xFF5B6B72);

/// A one-page PDF of the story in the same style as the other PDFs.
Future<Uint8List> buildStoryPdf(ExpenseStory s, {AssetBundle? bundle}) async {
  final theme = await loadPdfTheme(bundle: bundle);
  final doc = pw.Document(title: '${s.title} spending story', creator: 'Packurbag');
  doc.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(44, 48, 44, 48),
        theme: theme,
      ),
      footer: (context) => pw.Container(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('Packurbag', style: const pw.TextStyle(fontSize: 9, color: _muted)),
      ),
      build: (context) => [
        pw.Text(s.title, style: const pw.TextStyle(fontSize: 26, fontWeight: pw.FontWeight.bold, color: _brand)),
        pw.SizedBox(height: 4),
        pw.Text(
          'Spending story${s.destination.trim().isEmpty ? '' : ' · ${s.destination}'}',
          style: const pw.TextStyle(fontSize: 12, color: _muted),
        ),
        pw.SizedBox(height: 6),
        pw.Divider(color: _brand, thickness: 1.5),
        pw.SizedBox(height: 8),
        for (final line in storyLines(s))
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 3),
            child: pw.Text(line, style: const pw.TextStyle(fontSize: 13)),
          ),
      ],
    ),
  );
  return doc.save();
}
