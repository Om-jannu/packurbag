import 'package:intl/intl.dart';

// Finds dates in text read from a photo (a passport page, a receipt). Pure
// Dart, no I/O: the on-device text recognition lives in
// services/text_recognizer_service.dart. Dates come back as UTC midnight
// (the same "calendar day" form the rest of the app stores).

/// One date found in the text.
class ParsedDate {
  const ParsedDate({
    required this.date,
    required this.lineIndex,
    this.ambiguous = false,
    this.fromMrz = false,
  });

  final DateTime date;
  final int lineIndex;

  /// True when day and month are both 12 or less and the text alone cannot say
  /// which comes first. The other reading is returned as a separate entry.
  final bool ambiguous;

  /// Read from a passport's machine-readable zone, with a valid check digit.
  final bool fromMrz;

  @override
  bool operator ==(Object other) =>
      other is ParsedDate &&
      other.date == date &&
      other.lineIndex == lineIndex &&
      other.ambiguous == ambiguous &&
      other.fromMrz == fromMrz;

  @override
  int get hashCode => Object.hash(date, lineIndex, ambiguous, fromMrz);

  @override
  String toString() => 'ParsedDate($date, line $lineIndex'
      '${ambiguous ? ', ambiguous' : ''}${fromMrz ? ', mrz' : ''})';
}

const _months = {
  'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
  'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  // Common non-English abbreviations that differ from English.
  'janv': 1, 'févr': 2, 'fevr': 2, 'mars': 3, 'avr': 4, 'mai': 5, 'juin': 6,
  'juil': 7, 'août': 8, 'aout': 8, 'sept': 9, 'déc': 12, 'ene': 1, 'abr': 4,
  'ago': 8, 'dic': 12, 'okt': 10, 'dez': 12, 'mär': 3,
};

int? _monthNumber(String name) {
  final lower = name.toLowerCase();
  return _months[lower] ?? _months[lower.length >= 3 ? lower.substring(0, 3) : lower];
}

int _fullYear(String raw) {
  final n = int.parse(raw);
  return raw.length <= 2 ? 2000 + n : n;
}

DateTime? _validDate(int year, int month, int day) {
  if (year < 1990 || year > 2100) return null;
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final date = DateTime.utc(year, month, day);
  return date.month == month && date.day == day ? date : null;
}

final _ymd = RegExp(r'(?<!\d)(\d{4})[/.\-](\d{1,2})[/.\-](\d{1,2})(?!\d)');
final _numeric = RegExp(r'(?<!\d)(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{4}|\d{2})(?!\d)');
// "12 MAR 2031", "12-Mar-31", and passports' "12 MAR/MARS 31".
final _dayMonthYear = RegExp(
  r'(?<!\d)(\d{1,2})(?:st|nd|rd|th)?[ \-/.,]*([A-Za-zÀ-ÿ]{3,9})\.?(?:\s*/\s*[A-Za-zÀ-ÿ]{3,9})?[ \-/.,]*(\d{4}|\d{2})(?!\d)',
);
// "Mar 12, 2031".
final _monthDayYear = RegExp(
  r'(?<![A-Za-zÀ-ÿ])([A-Za-zÀ-ÿ]{3,9})\.?[ \-/.]*(\d{1,2})(?:st|nd|rd|th)?,?[ \-/.]*(\d{4})(?!\d)',
);

/// Every date found in [lines], in reading order. Numeric dates whose day and
/// month are both 12 or less come back twice, flagged `ambiguous`, with the
/// reading that matches [dayFirst] first.
List<ParsedDate> findDates(List<String> lines, {bool dayFirst = true}) {
  final found = <ParsedDate>[];
  for (var i = 0; i < lines.length; i++) {
    final mrz = _mrzExpiry(lines[i]);
    if (mrz != null) {
      found.add(ParsedDate(date: mrz, lineIndex: i, fromMrz: true));
      continue;
    }
    found.addAll(_datesInLine(lines[i], i, dayFirst));
  }
  return found;
}

List<ParsedDate> _datesInLine(String line, int index, bool dayFirst) {
  final result = <({int start, int end, List<ParsedDate> dates})>[];

  bool overlaps(RegExpMatch m) => result.any((r) => m.start < r.end && m.end > r.start);

  for (final m in _ymd.allMatches(line)) {
    final date = _validDate(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
    if (date == null || overlaps(m)) continue;
    result.add((start: m.start, end: m.end, dates: [ParsedDate(date: date, lineIndex: index)]));
  }

  for (final m in _dayMonthYear.allMatches(line)) {
    final month = _monthNumber(m[2]!);
    if (month == null || overlaps(m)) continue;
    final date = _validDate(_fullYear(m[3]!), month, int.parse(m[1]!));
    if (date == null) continue;
    result.add((start: m.start, end: m.end, dates: [ParsedDate(date: date, lineIndex: index)]));
  }

  for (final m in _monthDayYear.allMatches(line)) {
    final month = _monthNumber(m[1]!);
    if (month == null || overlaps(m)) continue;
    final date = _validDate(int.parse(m[3]!), month, int.parse(m[2]!));
    if (date == null) continue;
    result.add((start: m.start, end: m.end, dates: [ParsedDate(date: date, lineIndex: index)]));
  }

  for (final m in _numeric.allMatches(line)) {
    if (overlaps(m)) continue;
    final a = int.parse(m[1]!);
    final b = int.parse(m[2]!);
    final year = _fullYear(m[3]!);
    final dayFirstDate = _validDate(year, b, a);
    final monthFirstDate = _validDate(year, a, b);
    final ambiguous = dayFirstDate != null && monthFirstDate != null && a != b;
    final readings = <DateTime?>[
      if (dayFirst) dayFirstDate,
      monthFirstDate,
      if (!dayFirst) dayFirstDate,
    ].whereType<DateTime>().toList();
    final dates = <ParsedDate>[];
    for (final date in readings) {
      if (dates.any((d) => d.date == date)) continue;
      dates.add(ParsedDate(date: date, lineIndex: index, ambiguous: ambiguous));
    }
    if (dates.isEmpty) continue;
    result.add((start: m.start, end: m.end, dates: dates));
  }

  result.sort((a, b) => a.start.compareTo(b.start));
  return [for (final r in result) ...r.dates];
}

// ---- Passport machine-readable zone ---------------------------------------

final _mrzLine = RegExp(r'^[A-Z0-9<]{44}$');

int _mrzValue(String ch) {
  final code = ch.codeUnitAt(0);
  if (code >= 48 && code <= 57) return code - 48;
  if (code >= 65 && code <= 90) return code - 55;
  return 0; // '<'
}

/// The ICAO 9303 check digit: weights 7, 3, 1 repeating, sum modulo 10.
bool mrzCheckDigitValid(String field, String digit) {
  if (digit.length != 1 || !RegExp(r'^[0-9]$').hasMatch(digit)) return false;
  const weights = [7, 3, 1];
  var sum = 0;
  for (var i = 0; i < field.length; i++) {
    sum += _mrzValue(field[i]) * weights[i % 3];
  }
  return sum % 10 == int.parse(digit);
}

/// The expiry date from line 2 of a passport's MRZ (44 characters), or null
/// when the line is not one or its check digit does not match. A wrong digit
/// usually means a misread character, so a date from it is not offered.
DateTime? _mrzExpiry(String line) {
  final compact = line.replaceAll(RegExp(r'\s'), '').toUpperCase();
  if (!_mrzLine.hasMatch(compact)) return null;
  final field = compact.substring(21, 27);
  if (!mrzCheckDigitValid(field, compact[27])) return null;
  if (!RegExp(r'^[0-9]{6}$').hasMatch(field)) return null;
  return _validDate(
    2000 + int.parse(field.substring(0, 2)),
    int.parse(field.substring(2, 4)),
    int.parse(field.substring(4, 6)),
  );
}

// ---- Expiry suggestions ----------------------------------------------------

/// A date that may be the document's expiry.
class ExpiryCandidate {
  const ExpiryCandidate({required this.date, this.ambiguous = false});

  final DateTime date;
  final bool ambiguous;

  @override
  bool operator ==(Object other) =>
      other is ExpiryCandidate && other.date == date && other.ambiguous == ambiguous;

  @override
  int get hashCode => Object.hash(date, ambiguous);

  @override
  String toString() => 'ExpiryCandidate($date${ambiguous ? ', ambiguous' : ''})';
}

final _expiryKeyword = RegExp(
  r'\bexp(?:iry|ires|ire|iration|iracion|iración)?\b\.?|valid\s*(?:until|till|thru|through|to)|valable|caducidad|vence|good\s*until|date\s*d.expiration|ablauf|g[üu]ltig\s*bis',
  caseSensitive: false,
);
final _otherDateLabel = RegExp(
  r'\b(?:birth|dob|born|issue|issued|issuance|date\s*of\s*issue)\b|naissance|nacimiento|geburt|emisi[oó]n|d[ée]livr',
  caseSensitive: false,
);

/// Up to three dates that may be the expiry date, best first. A passport's
/// machine-readable zone (check digit verified) ranks first, then dates on or
/// just below a line that says "expiry", "valid until" and the like, then the
/// latest of the remaining dates that are not in the past. Dates next to
/// "birth" or "issue" labels are left out. This only suggests: the caller must
/// have the user confirm.
List<ExpiryCandidate> suggestExpiry(
  List<String> lines,
  DateTime today, {
  bool dayFirst = true,
}) {
  final todayDay = DateTime.utc(today.year, today.month, today.day);
  final dates = findDates(lines, dayFirst: dayFirst);
  final keywordLines = <int>{
    for (var i = 0; i < lines.length; i++)
      if (_expiryKeyword.hasMatch(lines[i])) i,
  };

  bool nearKeyword(ParsedDate d) =>
      keywordLines.contains(d.lineIndex) || keywordLines.contains(d.lineIndex - 1);

  bool otherLabel(ParsedDate d) {
    if (keywordLines.contains(d.lineIndex)) return false;
    return _otherDateLabel.hasMatch(lines[d.lineIndex]) ||
        (d.lineIndex > 0 &&
            !keywordLines.contains(d.lineIndex - 1) &&
            _otherDateLabel.hasMatch(lines[d.lineIndex - 1]) &&
            !lines[d.lineIndex].contains(RegExp(r'[A-Za-z]{4,}')));
  }

  final ranked = <ExpiryCandidate>[];
  void add(ParsedDate d) {
    if (ranked.any((c) => c.date == d.date)) return;
    ranked.add(ExpiryCandidate(date: d.date, ambiguous: d.ambiguous));
  }

  for (final d in dates.where((d) => d.fromMrz)) {
    add(d);
  }
  for (final d in dates.where((d) => !d.fromMrz && nearKeyword(d) && !otherLabel(d))) {
    add(d);
  }
  final rest = dates
      .where((d) => !d.fromMrz && !nearKeyword(d) && !otherLabel(d) && !d.date.isBefore(todayDay))
      .toList()
    ..sort((a, b) => b.date.compareTo(a.date));
  for (final d in rest) {
    add(d);
  }
  return ranked.take(3).toList();
}

/// Whether the phone's language writes the day before the month (most of the
/// world), used to order ambiguous readings.
bool isDayFirstLocale(String localeName) {
  try {
    final pattern = DateFormat.yMd(localeName).pattern ?? '';
    final d = pattern.indexOf('d');
    final m = pattern.indexOf('M');
    if (d < 0 || m < 0) return true;
    return d < m;
  } on Object {
    return true;
  }
}
