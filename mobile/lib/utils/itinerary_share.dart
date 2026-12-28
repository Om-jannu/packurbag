import 'dart:convert';

import 'package:intl/intl.dart';

import '../models/itinerary_item.dart';
import '../models/trip.dart';
import '../utils.dart';

// Everything here reads only the title, destination, dates and itinerary of a
// trip. Budget, expenses, packing and documents never enter a share.

/// What the user chose to share: the whole trip, or one day of it.
class ItineraryShareSelection {
  const ItineraryShareSelection(this.trip, {this.day});

  final Trip trip;

  /// A calendar day as stored (UTC midnight, see [calendarDayOf]); null means
  /// the whole trip.
  final DateTime? day;
}

/// The server's message length limit (messages.routes.ts).
const chatMessageMaxLength = 1000;

/// The most messages one share sends, well under the server's 60 per 10 minutes.
const chatShareMaxParts = 4;

const _moreActivitiesNote = 'Open Packurbag to see all.';

/// The items to share, by date, then higher priority first, then the order
/// they were added in. With [day], only that calendar day.
List<ItineraryItem> selectItems(Trip trip, DateTime? day) {
  final wanted = day == null ? null : calendarDayOf(day);
  final indexed = <(int, ItineraryItem)>[];
  for (var i = 0; i < trip.itinerary.length; i++) {
    final item = trip.itinerary[i];
    if (wanted != null && calendarDayOf(item.date) != wanted) continue;
    indexed.add((i, item));
  }
  indexed.sort((a, b) {
    final byDay = calendarDayOf(a.$2.date).compareTo(calendarDayOf(b.$2.date));
    if (byDay != 0) return byDay;
    final byPriority = b.$2.priority.compareTo(a.$2.priority);
    if (byPriority != 0) return byPriority;
    return a.$1.compareTo(b.$1);
  });
  return [for (final entry in indexed) entry.$2];
}

/// The days that have at least one item, oldest first.
List<DateTime> daysWithItems(Trip trip) {
  final days = {for (final item in trip.itinerary) calendarDayOf(item.date)};
  return days.toList()..sort();
}

String _dateRange(Trip trip) {
  final start = calendarDayOf(trip.startDate);
  final end = calendarDayOf(trip.endDate);
  final short = DateFormat('d MMM');
  final full = DateFormat('d MMM yyyy');
  if (start == end) return full.format(start);
  if (start.year == end.year) return '${short.format(start)} – ${full.format(end)}';
  return '${full.format(start)} – ${full.format(end)}';
}

String _itemLine(ItineraryItem item) {
  final place = item.location.trim();
  final title = item.text.trim();
  return place.isEmpty ? '- $title' : '- $title ($place)';
}

String _dayHeading(Trip trip, DateTime day) {
  final number = day.difference(calendarDayOf(trip.startDate)).inDays + 1;
  final date = DateFormat('EEE d MMM').format(day);
  return number >= 1 ? 'Day $number · $date' : date;
}

String _compose(Trip trip, List<ItineraryItem> items, {String? note}) {
  final blocks = <String>[
    '${trip.title.trim()}\n${trip.destination.trim()} · ${_dateRange(trip)}',
  ];
  if (items.isEmpty) {
    blocks.add('No activities planned.');
  } else {
    var index = 0;
    while (index < items.length) {
      final day = calendarDayOf(items[index].date);
      final lines = [_dayHeading(trip, day)];
      while (index < items.length && calendarDayOf(items[index].date) == day) {
        lines.add(_itemLine(items[index]));
        index++;
      }
      blocks.add(lines.join('\n'));
    }
  }
  if (note != null) blocks.add(note);
  blocks.add('Shared from Packurbag');
  return blocks.join('\n\n');
}

/// A clean plain-text version of the itinerary: title, destination and
/// dates, then each day with its activities and places.
String buildItineraryText(Trip trip, {DateTime? day}) =>
    _compose(trip, selectItems(trip, day));

/// Cuts [text] to at most [max] UTF-16 units (what the server counts),
/// ending in an ellipsis, without splitting a surrogate pair.
String _hardTrim(String text, int max) {
  if (text.length <= max) return text;
  var end = max - 1;
  if (end > 0 && (text.codeUnitAt(end - 1) & 0xFC00) == 0xD800) end--;
  return '${text.substring(0, end)}…';
}

/// Splits [text] into messages of at most [max] characters. It breaks between
/// day blocks first, then between lines, and only cuts inside a line (with an
/// ellipsis) when that one line alone is longer than [max].
List<String> splitForChat(String text, {int max = chatMessageMaxLength}) {
  final parts = <String>[];
  var current = '';

  void flush() {
    if (current.isNotEmpty) parts.add(current);
    current = '';
  }

  void add(String piece, String separator) {
    if (current.isEmpty) {
      current = piece;
    } else if (current.length + separator.length + piece.length <= max) {
      current = '$current$separator$piece';
    } else {
      flush();
      current = piece;
    }
  }

  for (final block in text.split('\n\n')) {
    if (block.isEmpty) continue;
    if (block.length <= max) {
      add(block, '\n\n');
      continue;
    }
    // A block too long for one message: go line by line.
    flush();
    for (final line in block.split('\n')) {
      if (line.isEmpty) continue;
      add(_hardTrim(line, max), '\n');
    }
    flush();
  }
  flush();
  return parts;
}

/// The messages to send for a chat share, and how many activities did not fit
/// in [maxParts] messages (the last message then says so).
({List<String> parts, int omittedItems}) chatParts(
  Trip trip, {
  DateTime? day,
  int maxParts = chatShareMaxParts,
}) {
  final items = selectItems(trip, day);
  final whole = splitForChat(_compose(trip, items));
  if (whole.length <= maxParts) return (parts: whole, omittedItems: 0);
  for (var keep = items.length - 1; keep >= 0; keep--) {
    final omitted = items.length - keep;
    final noun = omitted == 1 ? 'activity' : 'activities';
    final text = _compose(
      trip,
      items.sublist(0, keep),
      note: '+$omitted more $noun. $_moreActivitiesNote',
    );
    final parts = splitForChat(text);
    if (parts.length <= maxParts) return (parts: parts, omittedItems: omitted);
  }
  return (parts: splitForChat(_compose(trip, const [])), omittedItems: items.length);
}

// ---- Calendar file ---------------------------------------------------------

String _icsEscape(String value) => value
    .replaceAll('\\', '\\\\')
    .replaceAll(';', '\\;')
    .replaceAll(',', '\\,')
    .replaceAll('\r\n', '\\n')
    .replaceAll('\n', '\\n')
    .replaceAll('\r', '\\n');

/// Folds a content line to 75 octets per line (RFC 5545 section 3.1): the
/// next lines start with a space, and a multi-byte character is never split.
String _icsFold(String line) {
  if (utf8.encode(line).length <= 75) return line;
  final out = StringBuffer();
  var octets = 0;
  var limit = 75;
  for (final rune in line.runes) {
    final char = String.fromCharCode(rune);
    final size = utf8.encode(char).length;
    if (octets + size > limit) {
      out.write('\r\n ');
      octets = 1;
      limit = 75;
    }
    out.write(char);
    octets += size;
  }
  return out.toString();
}

String _icsDate(DateTime day) => DateFormat('yyyyMMdd').format(day);

/// An iCalendar (.ics) file with one all-day event per activity. Activities
/// have a date but no time, so no time is invented.
String buildIcs(Trip trip, {DateTime? day, DateTime? now}) {
  final stamp = DateFormat("yyyyMMdd'T'HHmmss'Z'").format((now ?? DateTime.now()).toUtc());
  final description = _icsEscape('${trip.title.trim()} · ${trip.destination.trim()}');
  final lines = <String>[
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Packurbag//Itinerary//EN',
    'CALSCALE:GREGORIAN',
  ];
  for (final item in selectItems(trip, day)) {
    final start = calendarDayOf(item.date);
    final end = DateTime.utc(start.year, start.month, start.day + 1);
    lines.addAll([
      'BEGIN:VEVENT',
      'UID:${item.id}@packurbag',
      'DTSTAMP:$stamp',
      'DTSTART;VALUE=DATE:${_icsDate(start)}',
      'DTEND;VALUE=DATE:${_icsDate(end)}',
      'SUMMARY:${_icsEscape(item.text.trim())}',
      if (item.location.trim().isNotEmpty) 'LOCATION:${_icsEscape(item.location.trim())}',
      'DESCRIPTION:$description',
      'END:VEVENT',
    ]);
  }
  lines.add('END:VCALENDAR');
  return '${lines.map(_icsFold).join('\r\n')}\r\n';
}

/// A file name for a share: letters and digits of [title], else "itinerary".
String shareFileName(String title, String extension) {
  final slug = title
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  final base = slug.isEmpty ? 'itinerary' : slug;
  return 'itinerary-${base.length > 40 ? base.substring(0, 40) : base}.$extension';
}

// ---- Itinerary card payload ------------------------------------------------

/// The most activities a card carries (the server accepts up to 100).
const cardMaxItems = 100;

// The server stores up to 40 KB; stay a little under it.
const _cardMaxBytes = 38 * 1024;

String _isoDay(DateTime stored) => DateFormat('yyyy-MM-dd').format(calendarDayOf(stored));

String _clip(String value, int max) => value.length <= max ? value : _hardTrim(value, max);

/// The structured payload of an itinerary card message: title, destination,
/// dates and activities (text, date, place, priority) only. No ids, completed
/// state, budget, expenses or documents. Activities beyond what fits are left
/// out and counted in `omittedItems`.
({Map<String, dynamic> payload, int omittedItems}) buildSharePayload(Trip trip, {DateTime? day}) {
  final items = selectItems(trip, day);
  final title = day == null
      ? trip.title.trim()
      : '${trip.title.trim()} · ${DateFormat('EEE d MMM').format(calendarDayOf(day))}';

  Map<String, dynamic> build(int count) => {
        'v': 1,
        'title': _clip(title, 100),
        'destination': _clip(trip.destination.trim(), 100),
        'startDate': _isoDay(day ?? trip.startDate),
        'endDate': _isoDay(day ?? trip.endDate),
        'items': [
          for (final item in items.take(count))
            {
              'text': _clip(item.text.trim(), 500),
              'date': _isoDay(item.date),
              if (item.location.trim().isNotEmpty) 'location': _clip(item.location.trim(), 200),
              'priority': item.priority.clamp(0, 4),
            },
        ],
      };

  var count = items.length > cardMaxItems ? cardMaxItems : items.length;
  var payload = build(count);
  while (count > 1 && utf8.encode(jsonEncode(payload)).length > _cardMaxBytes) {
    count--;
    payload = build(count);
  }
  return (payload: payload, omittedItems: items.length - count);
}

/// An itinerary card message: the structured [payload] and the plain-text
/// [text] that apps without card support show instead.
///
/// [text] is the same text as the chat share (item "Send in chat") whenever
/// that fits in one message. Otherwise it lists the first activities that fit
/// and ends with a "+N more" line. It never lists an activity the card leaves
/// out. [omittedItems] counts activities missing from the card.
({String text, Map<String, dynamic> payload, int omittedItems}) buildCardShare(
  Trip trip, {
  DateTime? day,
}) {
  final items = selectItems(trip, day);
  final card = buildSharePayload(trip, day: day);
  final inCard = items.length - card.omittedItems;
  for (var keep = inCard; keep >= 0; keep--) {
    final omitted = items.length - keep;
    final noun = omitted == 1 ? 'activity' : 'activities';
    final text = _compose(
      trip,
      items.sublist(0, keep),
      note: omitted == 0 ? null : '+$omitted more $noun. $_moreActivitiesNote',
    );
    if (text.length <= chatMessageMaxLength || keep == 0) {
      return (
        text: text.length <= chatMessageMaxLength ? text : _hardTrim(text, chatMessageMaxLength),
        payload: card.payload,
        omittedItems: card.omittedItems,
      );
    }
  }
  throw StateError('unreachable');
}
