import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/split_models.dart';
import '../models/trip.dart';
import '../utils.dart';
import 'csv_encoder.dart';
import 'expense_export.dart';
import 'itinerary_pdf.dart';
import 'share_name.dart';
import 'split_settlement.dart';

const _brand = PdfColor.fromInt(0xFF075E72);
const _muted = PdfColor.fromInt(0xFF5B6B72);

String _money(double v, String currency) => '${NumberFormat('#,##0.00', 'en_US').format(v)} $currency';

String _signed(double v, String currency) {
  if (v.abs() < 0.005) return '0.00 $currency';
  return '${v > 0 ? '+' : '-'}${_money(v.abs(), currency)}';
}

String _range(Trip trip) {
  final full = DateFormat('d MMM yyyy');
  final start = calendarDayOf(trip.startDate);
  final end = calendarDayOf(trip.endDate);
  return start == end ? full.format(start) : '${full.format(start)} – ${full.format(end)}';
}

/// A printable report of a trip's expenses and splits, in the style of the
/// itinerary PDF (A4, bundled Plus Jakarta Sans). It prints only what the user
/// entered: titles, names, amounts and notes; no UPI ids or receipts.
Future<Uint8List> buildExpensePdf({
  required Trip trip,
  required TripSplit split,
  required SplitSummary summary,
  String youName = shareFallbackName,
  AssetBundle? bundle,
}) async {
  final theme = await loadPdfTheme(bundle: bundle);
  final export = buildExpenseExport(trip: trip, split: split, youName: youName);
  final currency = summary.currency;
  String who(SplitPerson p) => p.isYou ? youName : p.name;
  final people = summary.balances.map((b) => b.person).toList();

  pw.Widget heading(String text) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 16, bottom: 6),
        child: pw.Text(text, style: const pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: _brand)),
      );

  pw.Widget table(List<String> headers, List<List<String>> rows, {Map<int, pw.Alignment>? align}) =>
      pw.TableHelper.fromTextArray(
        headers: headers,
        data: rows,
        headerStyle: const pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
        headerDecoration: const pw.BoxDecoration(color: _brand),
        cellStyle: const pw.TextStyle(fontSize: 9),
        cellAlignments: align,
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
        border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: PdfColors.grey300, width: 0.5)),
      );

  final doc = pw.Document(title: '${trip.title} expenses', creator: 'Packurbag');
  doc.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(40, 44, 40, 44),
        theme: theme,
      ),
      footer: (context) => pw.Container(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          'Packurbag · page ${context.pageNumber} of ${context.pagesCount}',
          style: const pw.TextStyle(fontSize: 9, color: _muted),
        ),
      ),
      build: (context) => [
        pw.Text(trip.title, style: const pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, color: _brand)),
        pw.SizedBox(height: 4),
        pw.Text(
          '${trip.destination} · ${_range(trip)}',
          style: const pw.TextStyle(fontSize: 12, color: _muted),
        ),
        pw.SizedBox(height: 6),
        pw.Divider(color: _brand, thickness: 1.5),
        pw.Text(
          'Split expenses total ${_money(summary.totalSplit, currency)}. '
          "Expense amounts are in each expense's own currency; balances are in $currency.",
          style: const pw.TextStyle(fontSize: 10, color: _muted),
        ),
        heading('Expenses'),
        if (trip.expenses.isEmpty)
          pw.Text('No expenses recorded.', style: const pw.TextStyle(fontSize: 11))
        else
          table(
            ['Date', 'Title', 'Category', 'Amount', 'Paid by', 'Split'],
            [
              for (final row in export.expenses.skip(1))
                [
                  '${row[0]}',
                  '${row[1]}',
                  '${row[2]}',
                  '${(row[3] as CsvRaw).text} ${row[4]}',
                  '${row[5]}',
                  [row[6], if ('${row[7]}'.isNotEmpty) row[7]].join(': '),
                ],
            ],
            align: {3: pw.Alignment.centerRight},
          ),
        if (summary.balances.isNotEmpty && split.splits.isNotEmpty) ...[
          heading('Each person ($currency)'),
          table(
            ['Person', 'Paid', 'Share of cost', 'Balance'],
            [
              for (final p in people)
                [
                  who(p),
                  _money(summary.paid[p.id] ?? 0, currency),
                  _money(summary.owedShare[p.id] ?? 0, currency),
                  _signed(summary.balances.firstWhere((b) => b.person.id == p.id).balance, currency),
                ],
            ],
            align: {1: pw.Alignment.centerRight, 2: pw.Alignment.centerRight, 3: pw.Alignment.centerRight},
          ),
          heading('To settle up'),
          if (summary.transfers.isEmpty)
            pw.Text('Everyone is settled up.', style: const pw.TextStyle(fontSize: 11))
          else
            for (final t in summary.transfers)
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 2),
                child: pw.Text(
                  '${who(t.from)} pays ${who(t.to)} ${_money(t.amount, currency)}',
                  style: const pw.TextStyle(fontSize: 11),
                ),
              ),
          if (summary.missingRates.isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 6),
              child: pw.Text(
                'Not included: ${summary.missingRates.entries.map((e) => '${e.value} in ${e.key}').join(', ')} '
                '(no exchange rate).',
                style: const pw.TextStyle(fontSize: 9, color: _muted),
              ),
            ),
        ],
        if (export.payments.length > 1) ...[
          heading('Payments recorded'),
          table(
            ['Date', 'From', 'To', 'Amount', 'Recorded as'],
            [
              for (final row in export.payments.skip(1))
                [
                  '${row[0]}',
                  '${row[1]}',
                  '${row[2]}',
                  '${(row[3] as CsvRaw).text} ${row[4]}',
                  '${row[5]}${'${row[6]}'.isEmpty ? '' : ' · ${row[6]}'}',
                ],
            ],
            align: {3: pw.Alignment.centerRight},
          ),
        ],
      ],
    ),
  );
  return doc.save();
}
