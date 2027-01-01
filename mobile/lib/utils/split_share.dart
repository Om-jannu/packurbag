import 'package:intl/intl.dart';

import '../data/split_models.dart';
import 'share_name.dart';
import '../models/trip.dart';
import 'split_settlement.dart';
import 'upi_id.dart';

export 'upi_id.dart';

/// Amount for people to read: "1,250" or "1,250.50".
String formatShareAmount(double amount) {
  final whole = (amount * 100).round() % 100 == 0;
  return NumberFormat(whole ? '#,##0' : '#,##0.00', 'en_US').format(amount);
}

/// A standard `upi://pay` link asking for [amount] to be paid to [upiId], or
/// null unless the user saved a valid [upiId], the [currency] is INR and the
/// amount is positive. Nothing else goes into the link.
String? buildUpiLink({
  required String? upiId,
  required String? payeeName,
  required double amount,
  required String currency,
  required String note,
}) {
  final pa = upiId == null ? null : normalizeUpiId(upiId);
  if (pa == null || currency != 'INR' || !amount.isFinite || amount <= 0) return null;
  final params = <String>[
    'pa=$pa',
    if (payeeName != null && payeeName.trim().isNotEmpty) 'pn=${Uri.encodeComponent(payeeName.trim())}',
    'am=${amount.toStringAsFixed(2)}',
    'cu=INR',
    if (note.trim().isNotEmpty) 'tn=${Uri.encodeComponent(_cap(note.trim(), 50))}',
  ];
  return 'upi://pay?${params.join('&')}';
}

String _cap(String s, int max) {
  final runes = s.runes.toList();
  return runes.length <= max ? s : String.fromCharCodes(runes.take(max));
}

/// The payment note for a trip: "Goa trip" (a title already ending in
/// "trip" is kept as it is).
String tripPaymentNote(Trip trip) => _tripLabel(trip);

String _tripLabel(Trip trip) {
  final title = trip.title.trim();
  return title.toLowerCase().endsWith('trip') ? title : '$title trip';
}

/// "Asha pays Ravi INR 1,250". [youName] replaces "You" because other people
/// read the text; without it the user is "Me".
String transferShareLine(Transfer t, String currency, {String? youName}) {
  String who(SplitPerson p) => p.isYou ? (youName ?? shareFallbackName) : p.name;
  return '${who(t.from)} pays ${who(t.to)} $currency ${formatShareAmount(t.amount)}';
}

/// The link for a transfer that pays the user, or null.
String? upiLinkForTransfer(
  Transfer t,
  String currency, {
  required Trip trip,
  required String? upiId,
  String? youName,
}) {
  if (!t.to.isYou) return null;
  return buildUpiLink(
    upiId: upiId,
    payeeName: youName == shareFallbackName ? null : youName,
    amount: t.amount,
    currency: currency,
    note: _tripLabel(trip),
  );
}

/// One line for "Request via UPI": the transfer and its pay link.
String requestLine(
  Transfer t,
  String currency, {
  required Trip trip,
  required String? upiId,
  String? youName,
}) {
  final line = transferShareLine(t, currency, youName: youName);
  final link = upiLinkForTransfer(t, currency, trip: trip, upiId: upiId, youName: youName);
  return link == null ? line : '$line\n$link';
}

/// Plain-text summary: who paid what and who owes whom. Holds only the trip
/// title, the names the user typed and amounts. A pay link follows each line
/// that pays the user, only when [upiId] is saved and the currency is INR.
String splitSummaryText({
  required Trip trip,
  required TripSplit split,
  required SplitSummary summary,
  String? upiId,
  String? youName,
}) {
  final currency = summary.currency;
  String who(SplitPerson p) => p.isYou ? (youName ?? shareFallbackName) : p.name;
  final buffer = StringBuffer()
    ..writeln('${_tripLabel(trip)}: who paid what and who owes whom')
    ..writeln('Amounts in $currency');

  final payers = [
    for (final p in split.everyone)
      if ((summary.paid[p.id] ?? 0) > 0) p,
  ];
  if (payers.isNotEmpty) {
    buffer
      ..writeln()
      ..writeln('Who paid what');
    for (final p in payers) {
      buffer.writeln('${who(p)} paid $currency ${formatShareAmount(summary.paid[p.id]!)}');
    }
  }

  buffer
    ..writeln()
    ..writeln('Who owes whom');
  if (summary.transfers.isEmpty) {
    buffer.writeln('Everyone is settled up.');
  } else {
    for (final t in summary.transfers) {
      buffer.writeln(requestLine(t, currency, trip: trip, upiId: upiId, youName: youName));
    }
  }
  if (summary.settlements.isNotEmpty) {
    buffer
      ..writeln()
      ..writeln('Payments recorded by the sender are already subtracted.');
  }
  if (summary.missingRates.isNotEmpty) {
    final codes = summary.missingRates.keys.toList()..sort();
    final parts = [
      for (final c in codes)
        '${summary.missingRates[c]} ${summary.missingRates[c] == 1 ? 'expense' : 'expenses'} in $c',
    ];
    buffer
      ..writeln()
      ..writeln('Not included: ${parts.join(', ')} (no exchange rate).');
  }
  return buffer.toString().trimRight();
}
