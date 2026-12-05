import 'package:intl/intl.dart';

/// Example event class

int getHashCode(DateTime key) {
  return key.day * 1000000 + key.month * 10000 + key.year;
}

List<DateTime> daysInRange(DateTime first, DateTime last) {
  final dayCount = last.difference(first).inDays + 1;
  return List.generate(
    dayCount,
    (index) => DateTime.utc(first.year, first.month, first.day + index),
  );
}

// Map priority numbers to corresponding text labels
final Map<int, String> priorityLabels = {
  0: 'Trivial',
  1: 'low',
  2: 'Neutral',
  3: 'High',
  4: 'Critical',
};
String formattedDate(String? dateString) {
  if (dateString == null || dateString.isEmpty) return '';

  final DateTime dateTime = DateTime.parse(dateString).toLocal();
  final DateFormat formatter = DateFormat(' dd MMMM yyyy,E');
  return formatter.format(dateTime);
}

// Trip, itinerary and expense dates are calendar values with no timezone:
// "1 December", or "1 December, 20:15" for an expense. They are stored as
// the user's wall-clock value written in UTC fields, which is what the
// released app already produced because the server runs in UTC. Reading
// them back means taking the UTC fields as they are. Calling toLocal()
// would move a date to the previous or next day for anyone outside UTC.

/// A picked day as stored: that calendar date at midnight UTC.
DateTime toStoredDate(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// A wall-clock moment as stored: the same fields, marked UTC (expenses keep their time).
DateTime toStoredDateTime(DateTime d) =>
    DateTime.utc(d.year, d.month, d.day, d.hour, d.minute, d.second, d.millisecond);

/// The calendar day a stored date stands for, as UTC midnight. Never toLocal(): that moves it to another day outside UTC.
DateTime calendarDayOf(DateTime stored) {
  final u = stored.toUtc();
  return DateTime.utc(u.year, u.month, u.day);
}

/// Today on this phone, in the same form as calendarDayOf, so days compare and subtract exactly (no DST hours).
DateTime todayDate([DateTime? now]) {
  final n = now ?? DateTime.now();
  return DateTime.utc(n.year, n.month, n.day);
}

/// How long ago [then] was, for "last updated" notes: "just now", "5 min
/// ago", "3 h ago", "2 days ago", then the date ("4 Mar") from a week on.
String timeAgo(DateTime then, DateTime now) {
  final elapsed = now.difference(then);
  if (elapsed.inMinutes < 1) return 'just now';
  if (elapsed.inHours < 1) return '${elapsed.inMinutes} min ago';
  if (elapsed.inDays < 1) return '${elapsed.inHours} h ago';
  if (elapsed.inDays < 7) {
    return elapsed.inDays == 1 ? '1 day ago' : '${elapsed.inDays} days ago';
  }
  return DateFormat('d MMM').format(then.toLocal());
}

/// An amount for an edit field without losing decimals: 12.5 -> "12.5", 13 -> "13".
String formatAmountForInput(double amount) {
  final s = amount.toString();
  return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
}

/// Parses "12.50" and "12,50" (one comma followed by 1-2 digits is a decimal comma). "1,000" stays invalid, as today, rather than being read as 1.0.
double? parseAmount(String? input) {
  var text = (input ?? '').trim();
  if (RegExp(r'^\d+,\d{1,2}$').hasMatch(text)) text = text.replaceFirst(',', '.');
  return double.tryParse(text);
}

/// Capitalizes the first letter of each word, so freeform input like
/// "new york trip" is shown as "New York Trip" wherever it's displayed.
String capitalizeWords(String input) {
  final trimmed = input.trim();
  if (trimmed.isEmpty) return trimmed;
  return trimmed.split(RegExp(r'\s+')).map((word) {
    return word[0].toUpperCase() + word.substring(1);
  }).join(' ');
}

