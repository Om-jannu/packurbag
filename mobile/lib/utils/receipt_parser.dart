import 'date_text_parser.dart';

// Reads the total, date, merchant and currency from the text of a receipt
// photo. Pure Dart: the text comes from on-device recognition and nothing is
// sent anywhere. Every value is a suggestion the user checks in the form.

class ParsedReceipt {
  const ParsedReceipt({
    this.amount,
    this.amountCandidates = const [],
    this.date,
    this.dateAmbiguous = false,
    this.merchant,
    this.currencyHint,
  });

  /// The most likely total.
  final double? amount;

  /// Other amounts seen on the receipt, best first (includes [amount]).
  final List<double> amountCandidates;
  final DateTime? date;
  final bool dateAmbiguous;
  final String? merchant;

  /// An ISO currency code when the receipt shows one (symbol or code).
  final String? currencyHint;

  bool get isEmpty => amount == null && date == null && merchant == null && currencyHint == null;
}

final _totalWords = RegExp(
  r'\b(grand\s*total|total\s*due|amount\s*due|balance\s*due|net\s*amount|amount\s*payable|total\s*amount|to\s*pay|total|montant|importe|summe|gesamt)\b',
  caseSensitive: false,
);
final _strongTotal = RegExp(
  r'\b(grand\s*total|total\s*due|amount\s*due|balance\s*due|amount\s*payable|net\s*amount|to\s*pay)\b',
  caseSensitive: false,
);
final _notTotal = RegExp(
  r'\b(sub\s*-?\s*total|tax|vat|gst|cgst|sgst|igst|cess|service\s*charge|change|cash|tendered|tip|discount|savings|round(?:ing)?\s*off|item\s*count|qty|quantity|points)\b',
  caseSensitive: false,
);

// 1,234.50 / 1.234,50 / 1234.50 / 1234,50. Two decimals required, so
// quantities, phone numbers and dates are not read as money. A plain space is
// not a thousands separator: "2 320.00" is a quantity and a price.
final _money = RegExp(r'(?<![\d.,])(\d{1,3}(?:[,.\u00A0]\d{3})+|\d+)([.,])(\d{2})(?![\d.,]*\d)');

const _symbols = {'₹': 'INR', r'$': 'USD', '€': 'EUR', '£': 'GBP', '¥': 'JPY', '฿': 'THB', '₩': 'KRW', '₫': 'VND'};
final _codes = RegExp(
  r'\b(INR|USD|EUR|GBP|JPY|AUD|CAD|SGD|AED|THB|CHF|CNY|NZD|MYR|IDR|LKR|NPR|VND|KRW|HKD)\b',
);
final _rupeeWords = RegExp(r'\b(Rs\.?|RS\.?|Rupees?)\s?\d', caseSensitive: false);

List<double> _amountsIn(String line) {
  final result = <double>[];
  for (final m in _money.allMatches(line)) {
    final whole = m[1]!.replaceAll(RegExp(r'[,.\u00A0]'), '');
    final value = double.tryParse('$whole.${m[3]}');
    if (value != null && value > 0) result.add(value);
  }
  return result;
}

String? _currencyIn(List<String> lines) {
  final text = lines.join('\n');
  final code = _codes.firstMatch(text);
  if (code != null) return code[1];
  if (_rupeeWords.hasMatch(text)) return 'INR';
  for (final entry in _symbols.entries) {
    if (text.contains(entry.key)) return entry.value;
  }
  return null;
}

String? _merchantIn(List<String> lines) {
  final skip = RegExp(
    r'\b(receipt|invoice|tax\s*invoice|bill|welcome|order|table|date|time|tel|phone|gst(?:in)?|vat|www\.|http|cashier|copy)\b',
    caseSensitive: false,
  );
  for (final raw in lines.take(5)) {
    final line = raw.trim();
    final letters = RegExp(r'\p{L}', unicode: true).allMatches(line).length;
    if (letters < 3) continue;
    if (skip.hasMatch(line)) continue;
    final digits = RegExp(r'\d').allMatches(line).length;
    if (digits > letters) continue;
    final cleaned = line.replaceAll(RegExp(r'\s+'), ' ');
    return cleaned.length > 60 ? cleaned.substring(0, 60).trim() : cleaned;
  }
  return null;
}

ParsedReceipt parseReceipt(List<String> lines, {bool dayFirst = true}) {
  final scored = <({double value, int score, int line})>[];
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final excluded = _notTotal.hasMatch(line) && !_strongTotal.hasMatch(line);
    var amounts = _amountsIn(line);
    var score = 0;
    if (!excluded && _totalWords.hasMatch(line)) {
      score = _strongTotal.hasMatch(line) ? 3 : 2;
      // "TOTAL" on its own line with the amount on the next one.
      if (amounts.isEmpty && i + 1 < lines.length) {
        final next = _amountsIn(lines[i + 1]);
        if (next.isNotEmpty && !_notTotal.hasMatch(lines[i + 1])) {
          scored.add((value: next.last, score: score, line: i + 1));
        }
        continue;
      }
    } else if (excluded) {
      score = -1;
    }
    for (final value in amounts) {
      scored.add((value: value, score: score, line: i));
    }
    amounts = const [];
  }

  double? amount;
  final candidates = <double>[];
  final totals = scored.where((s) => s.score >= 2).toList()
    ..sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      // Among equal labels the later line wins (the final total comes last),
      // then the larger value.
      final byLine = b.line.compareTo(a.line);
      return byLine != 0 ? byLine : b.value.compareTo(a.value);
    });
  if (totals.isNotEmpty) {
    amount = totals.first.value;
  } else {
    final plain = scored.where((s) => s.score == 0).map((s) => s.value).toList();
    if (plain.isNotEmpty) amount = plain.reduce((a, b) => a > b ? a : b);
  }
  for (final s in [...totals, ...scored.where((s) => s.score == 0)]) {
    if (!candidates.contains(s.value)) candidates.add(s.value);
  }

  final dates = findDates(lines, dayFirst: dayFirst).where((d) => !d.fromMrz).toList();
  final date = dates.isEmpty ? null : dates.first;
  return ParsedReceipt(
    amount: amount,
    amountCandidates: candidates.take(5).toList(),
    date: date?.date,
    dateAmbiguous: date?.ambiguous ?? false,
    merchant: _merchantIn(lines),
    currencyHint: _currencyIn(lines),
  );
}
