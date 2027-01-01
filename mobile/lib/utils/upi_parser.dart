import 'date_text_parser.dart';

// Reads the text of a UPI payment screenshot (Google Pay, PhonePe, Paytm,
// bank apps) that on-device text recognition returned, one entry per line.
// Pure Dart, no I/O. It only suggests: the confirm screen makes the user check
// every field, and the transaction reference is shown there but never saved.
//
// Layouts differ by app and version, so nothing here depends on one layout:
// labels have several spellings, the rupee sign is often misread, and the
// order of lines varies. Anything not found stays null.

enum UpiStatus { success, failed, pending, unknown }

/// What was read from a payment screenshot. Every field may be null.
class UpiPayment {
  const UpiPayment({
    this.amount,
    this.currency = 'INR',
    this.payeeName,
    this.payeeUpiId,
    this.payeePhone,
    this.dateTime,
    this.hasTime = false,
    this.reference,
    this.referenceLabel,
    this.status = UpiStatus.unknown,
  });

  final double? amount;
  final String currency;
  final String? payeeName;

  /// The payee's UPI id such as `name@bank`.
  final String? payeeUpiId;

  /// The payee's 10-digit mobile number, digits only.
  final String? payeePhone;

  /// The payment date, with the time when [hasTime]; local time.
  final DateTime? dateTime;
  final bool hasTime;

  /// The transaction reference (UTR, UPI Ref No, Transaction ID). Shown to the
  /// user on the confirm screen only; never stored or logged.
  final String? reference;

  /// The label the screenshot used for [reference], for display.
  final String? referenceLabel;
  final UpiStatus status;

  /// True when nothing at all was recognised as a payment.
  bool get isEmpty =>
      amount == null &&
      payeeName == null &&
      payeeUpiId == null &&
      payeePhone == null &&
      dateTime == null &&
      reference == null &&
      status == UpiStatus.unknown;
}

// ---- Patterns ---------------------------------------------------------------

final _upiId = RegExp(r'(?<![A-Za-z0-9._\-])([A-Za-z0-9._\-]{2,})@([A-Za-z]{2,})(?![A-Za-z0-9\-]|\.[A-Za-z])');
final _phone = RegExp(r'(?<!\d)(?:(?:\+|00)?91[ \-]?)?([6-9]\d{4}[ \-]?\d{5})(?!\d)');
final _markerBefore = RegExp(r'(?:₹|\brs\.?|\binr\b|\brupees?\b)\s*(\d[\d,]*(?:\.\d{1,2})?)', caseSensitive: false);
final _markerAfter = RegExp(r'(\d[\d,]*(?:\.\d{1,2})?)\s*(?:/-|\brs\b\.?|\binr\b|\brupees?\b)', caseSensitive: false);
final _amountLabel = RegExp(r'\bamount\b\s*(?:paid|sent|debited)?\s*[:\-]?\s*(\d[\d,]*(?:\.\d{1,2})?)\s*$', caseSensitive: false);
// "₹" is often read as one of these characters.
final _standalone = RegExp(r'^([₹?TtzZ%])?\s?(\d[\d,]*(?:\.\d{1,2})?)$');

final _notAmountLine = RegExp(
  r'cashback|reward|scratch|offer|balance|available|limit|convenience|\bfees?\b|charges|\bgst\b|earned|coupon|\bwin\b|\bpoints?\b',
  caseSensitive: false,
);
final _refLabelWords = RegExp(r'\b(?:id|ref|reference|utr|txn|rrn|transaction)\b', caseSensitive: false);

final _failedWords = RegExp(
  r'\b(?:failed|failure|declined|unsuccessful|reversed|rejected|not\s+successful)\b',
  caseSensitive: false,
);
final _pendingWords = RegExp(r'\b(?:pending|processing|in\s+progress|awaiting)\b', caseSensitive: false);
final _successWords = RegExp(
  r'(?:payment|transaction|transfer|paid|money\s+sent)\s*(?:was\s+)?(?:successful|completed|successfully)|paid\s+successfully|money\s+sent|\bcompleted\b|\bsuccessfully\b',
  caseSensitive: false,
);

// Lines that head the amount: "Payment successful", "Paid to", "Debited".
final _heading = RegExp(
  r'payment\s+(?:successful|completed|to)|paid\s+(?:to|successfully)|sent\s+to|money\s+sent|debited|paying|transferred|\bcompleted\b|successful',
  caseSensitive: false,
);

final _payeeLabel = RegExp(
  r'^(?:paid\s+to|sent\s+to|money\s+sent\s+to|sent\s+money\s+to|payment\s+to|paying|transferred\s+to|to|beneficiary(?:\s+name)?|payee(?:\s+name)?|banking\s+name)\b\s*:?\s*(.*)$',
  caseSensitive: false,
);
final _payerLabel = RegExp(
  r'^(?:from|debited\s+from|paid\s+from|paid\s+using|your\s+account|account|a/?c|sender|payer|credited\s+to)\b',
  caseSensitive: false,
);
// A masked account such as XXXX1234 or "A/c ending 1234".
final _maskedAccount = RegExp(r'x{2,}\s*\d{2,4}|\bending\s+(?:in\s+)?\d{3,4}|\ba/?c\b', caseSensitive: false);

final _refLabel = RegExp(
  r'\b(?:upi\s*(?:transaction|txn)\s*(?:id|no\.?|number)?|upi\s*ref(?:erence)?(?:\s*(?:no\.?|number|id))?|(?:transaction|txn|trans)\s*(?:id|no\.?|number|ref(?:erence)?)?|utr(?:\s*(?:no\.?|number))?|ref(?:erence)?\s*(?:no\.?|number|id)?|rrn)',
  caseSensitive: false,
);
final _refValue = RegExp(r'(?<![A-Za-z0-9])([A-Za-z0-9]{10,24})(?![A-Za-z0-9])');

final _otherLabel = RegExp(
  r'^(?:date|time|status|amount|upi|transaction|txn|utr|ref|reference|remarks?|note|message|bank|banking|account|debited|credited|to|from|paid|sent|payment|completed|success|share|split|details|powered|copy)\b',
  caseSensitive: false,
);

final _time = RegExp(r'(?<!\d)(\d{1,2})[:.](\d{2})(?:[:.](\d{2}))?\s*([AaPp])\.?\s?[Mm]\b|(?<![\d.])(\d{1,2}):(\d{2})(?::(\d{2}))?(?![\d:])');

// ---- Entry point --------------------------------------------------------------

/// Reads [lines] (one recognised line each) as a UPI payment screenshot.
/// [dayFirst] says how `11/12/2026` reads. [now] is only for tests.
UpiPayment parseUpiScreenshot(List<String> lines, {bool dayFirst = true, DateTime? now}) {
  final clean = [
    for (final raw in lines)
      raw.replaceAll(RegExp(r'\s+'), ' ').trim(),
  ].where((l) => l.isNotEmpty).toList();
  if (clean.isEmpty) return const UpiPayment();

  final status = _status(clean);
  final amount = _amount(clean);
  final reference = _reference(clean);
  final payee = _payee(clean);
  final when = _dateTime(clean, dayFirst, now ?? DateTime.now());

  return UpiPayment(
    amount: amount,
    payeeName: payee.name,
    payeeUpiId: payee.upiId,
    payeePhone: payee.phone,
    dateTime: when?.value,
    hasTime: when?.hasTime ?? false,
    reference: reference?.value,
    referenceLabel: reference?.label,
    status: status,
  );
}

// ---- Status -----------------------------------------------------------------

UpiStatus _status(List<String> lines) {
  var failed = false;
  var pending = false;
  var success = false;
  for (final line in lines) {
    if (_failedWords.hasMatch(line)) failed = true;
    if (_pendingWords.hasMatch(line)) pending = true;
    if (_successWords.hasMatch(line)) success = true;
  }
  if (failed) return UpiStatus.failed;
  if (pending) return UpiStatus.pending;
  if (success) return UpiStatus.success;
  return UpiStatus.unknown;
}

// ---- Amount -----------------------------------------------------------------

class _Candidate {
  _Candidate(this.value, this.line, {required this.tier, required this.hasMarker});

  final double value;
  final int line;

  /// 0 next to a currency marker (or a misread one), 1 a bare number.
  final int tier;
  final bool hasMarker;
}

double? _parseAmount(String token) {
  final digits = token.replaceAll(',', '');
  if (digits.isEmpty) return null;
  // Ten or more digits without a decimal part is a phone number or a reference.
  if (!digits.contains('.') && digits.length >= 10) return null;
  final value = double.tryParse(digits);
  if (value == null || value <= 0 || value >= 1e8) return null;
  return value;
}

double? _amount(List<String> lines) {
  final anchors = <int>[
    for (var i = 0; i < lines.length; i++)
      if (_heading.hasMatch(lines[i]) && !_failedWords.hasMatch(lines[i])) i,
  ];
  int distance(int i) {
    if (anchors.isEmpty) return 1000;
    var best = 1000;
    for (final a in anchors) {
      final d = (a - i).abs();
      if (d < best) best = d;
    }
    return best;
  }

  final candidates = <_Candidate>[];
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (_notAmountLine.hasMatch(line) || line.contains('@')) continue;
    // A reference line ("UPI Ref No 4123...") never holds the amount.
    if (_refLabel.hasMatch(line) && _refLabelWords.hasMatch(line) && !_markerBefore.hasMatch(line)) {
      continue;
    }

    var foundOnLine = false;
    for (final m in _markerBefore.allMatches(line)) {
      final v = _parseAmount(m[1]!);
      if (v != null) {
        candidates.add(_Candidate(v, i, tier: 0, hasMarker: true));
        foundOnLine = true;
      }
    }
    for (final m in _markerAfter.allMatches(line)) {
      final v = _parseAmount(m[1]!);
      if (v != null) {
        candidates.add(_Candidate(v, i, tier: 0, hasMarker: true));
        foundOnLine = true;
      }
    }
    final labelled = _amountLabel.firstMatch(line);
    if (labelled != null) {
      final v = _parseAmount(labelled[1]!);
      if (v != null) {
        candidates.add(_Candidate(v, i, tier: 0, hasMarker: true));
        foundOnLine = true;
      }
    }
    if (foundOnLine) continue;

    final standalone = _standalone.firstMatch(line);
    if (standalone != null) {
      final v = _parseAmount(standalone[2]!);
      if (v != null) {
        final stray = standalone[1] != null;
        candidates.add(_Candidate(v, i, tier: stray ? 0 : 1, hasMarker: false));
      }
    }
  }

  var pool = candidates.where((c) => c.tier == 0).toList();
  if (pool.isEmpty) {
    // Bare numbers only count close to a "Payment successful" or "Paid to"
    // line, and a year on its own is not an amount.
    pool = candidates.where((c) {
      if (distance(c.line) > 3) return false;
      final isYear = c.value == c.value.roundToDouble() && c.value >= 1990 && c.value <= 2100;
      return !isYear;
    }).toList();
  }
  if (pool.isEmpty) return null;

  pool.sort((a, b) {
    final byDistance = distance(a.line).compareTo(distance(b.line));
    if (byDistance != 0) return byDistance;
    if (a.hasMarker && b.hasMarker) return b.value.compareTo(a.value);
    return a.line.compareTo(b.line);
  });
  return pool.first.value;
}

// ---- Reference ----------------------------------------------------------------

({String value, String? label})? _reference(List<String> lines) {
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final label = _refLabel.firstMatch(line);
    if (label == null) continue;
    // The label has to start the line, or follow "UPI" and the like.
    if (label.start > 12) continue;
    final text = line.substring(label.end).replaceFirst(RegExp(r'^[\s:\-#]+'), '');
    final found = _refToken(text) ?? (text.isEmpty && i + 1 < lines.length ? _refToken(lines[i + 1]) : null);
    if (found != null) return (value: found, label: line.substring(label.start, label.end).trim());
  }
  // No label: a lone 12-digit number is a UPI reference.
  for (final line in lines) {
    final m = RegExp(r'^\d{12}$').firstMatch(line.replaceAll(' ', ''));
    if (m != null) return (value: m[0]!, label: null);
  }
  return null;
}

String? _refToken(String text) {
  for (final m in _refValue.allMatches(text)) {
    final token = m[1]!;
    final digits = RegExp(r'\d').allMatches(token).length;
    // A reference is mostly digits: "T2411..." or 12 digits or "SBIN5202...".
    if (digits >= 8 && digits * 2 >= token.length) return token;
  }
  return null;
}

// ---- Payee ------------------------------------------------------------------

({String? name, String? upiId, String? phone}) _payee(List<String> lines) {
  String? name;
  String? upiId;
  String? phone;

  for (var i = 0; i < lines.length && name == null; i++) {
    final label = _payeeLabel.firstMatch(lines[i]);
    if (label == null) continue;
    // "To" must be a label on its own line or followed by a colon or a name.
    final rest = label[1] ?? '';
    final window = <String>[
      if (rest.isNotEmpty) rest,
      for (var j = i + 1; j < lines.length && j <= i + 5; j++) lines[j],
    ];
    for (final raw in window) {
      if (_payerLabel.hasMatch(raw) || _maskedAccount.hasMatch(raw)) break;
      if (_payeeLabel.hasMatch(raw) && raw != rest) break;
      var line = raw;
      final id = _upiId.firstMatch(line);
      if (id != null) {
        upiId ??= id[0];
        line = line.replaceRange(id.start, id.end, ' ').trim();
      }
      final ph = _phone.firstMatch(line);
      if (ph != null) {
        phone ??= ph[1]!.replaceAll(RegExp(r'[ \-]'), '');
        line = line.replaceRange(ph.start, ph.end, ' ').trim();
      }
      line = line.replaceAll(RegExp(r'^[\s:\-]+|[\s:\-]+$'), '');
      if (name == null && _looksLikeName(line)) name = line;
      if (name != null && (upiId != null || phone != null)) break;
      if (_isStopLine(raw)) break;
    }
  }

  if (upiId == null) {
    // No label, or the id sat outside the window: a UPI id that is not in a
    // "from / debited from" part of the screenshot.
    var payer = false;
    for (final line in lines) {
      if (_payerLabel.hasMatch(line)) {
        payer = true;
        continue;
      }
      if (_payeeLabel.hasMatch(line)) payer = false;
      if (payer) continue;
      final id = _upiId.firstMatch(line);
      if (id != null) {
        upiId = id[0];
        break;
      }
    }
  }
  return (name: name, upiId: upiId, phone: phone);
}

bool _isStopLine(String line) =>
    _refLabel.hasMatch(line) && _refLabelWords.hasMatch(line) ||
    RegExp(r'^(?:date|time|status|amount|remarks?|note|message)\b', caseSensitive: false).hasMatch(line);

bool _looksLikeName(String line) {
  if (line.length < 2 || line.length > 60) return false;
  if (!RegExp(r'[A-Za-z]{2}').hasMatch(line)) return false;
  if (_otherLabel.hasMatch(line) && line.split(' ').length <= 3) return false;
  if (RegExp(r'\bbank\b|\bupi\b|\bpay(?:ment)?\b|successful|completed|failed|pending', caseSensitive: false).hasMatch(line)) {
    return false;
  }
  if (_markerBefore.hasMatch(line) || RegExp(r'\d{4,}').hasMatch(line)) return false;
  if (findDates([line]).isNotEmpty) return false;
  return true;
}

// ---- Date and time --------------------------------------------------------------

({DateTime value, bool hasTime})? _dateTime(List<String> lines, bool dayFirst, DateTime now) {
  final latest = now.add(const Duration(days: 1));
  for (final found in findDates(lines, dayFirst: dayFirst)) {
    final d = found.date;
    final timeOnLine = _timeIn(lines, found.lineIndex);
    final value = timeOnLine == null
        ? DateTime(d.year, d.month, d.day)
        : DateTime(d.year, d.month, d.day, timeOnLine.$1, timeOnLine.$2);
    if (value.isAfter(latest)) continue;
    return (value: value, hasTime: timeOnLine != null);
  }
  return null;
}

/// The time of day on [index] or the next line, as (hour, minute).
(int, int)? _timeIn(List<String> lines, int index) {
  for (final i in [index, index + 1]) {
    if (i >= lines.length) continue;
    final line = lines[i];
    for (final m in _time.allMatches(line)) {
      if (m[4] != null) {
        var hour = int.parse(m[1]!);
        final minute = int.parse(m[2]!);
        if (hour < 1 || hour > 12 || minute > 59) continue;
        final pm = m[4]!.toLowerCase() == 'p';
        hour = hour % 12 + (pm ? 12 : 0);
        return (hour, minute);
      }
      final hour = int.parse(m[5]!);
      final minute = int.parse(m[6]!);
      if (hour > 23 || minute > 59) continue;
      return (hour, minute);
    }
  }
  return null;
}
