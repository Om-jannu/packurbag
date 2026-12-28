/// An itinerary received in a chat card. The payload comes from another
/// person's phone, so [tryParse] checks every field and returns null for
/// anything unexpected; it is only ever displayed or copied into a new trip,
/// never executed.
class SharedItinerary {
  const SharedItinerary({
    required this.title,
    required this.destination,
    required this.startDate,
    required this.endDate,
    required this.items,
  });

  final String title;
  final String destination;

  /// Calendar days, as UTC midnight.
  final DateTime startDate;
  final DateTime endDate;
  final List<SharedItem> items;

  static const version = 1;
  static const maxItems = 100;

  static SharedItinerary? tryParse(Object? payload) {
    if (payload is! Map) return null;
    if (payload['v'] != version) return null;
    final title = _text(payload['title'], 100);
    final destination = _text(payload['destination'], 100);
    final start = _day(payload['startDate']);
    final end = _day(payload['endDate']);
    final rawItems = payload['items'];
    if (title == null || destination == null || start == null || end == null) return null;
    if (end.isBefore(start)) return null;
    if (rawItems is! List || rawItems.isEmpty || rawItems.length > maxItems) return null;
    final items = <SharedItem>[];
    for (final raw in rawItems) {
      if (raw is! Map) return null;
      final text = _text(raw['text'], 500);
      final date = _day(raw['date']);
      final location = raw['location'] == null ? '' : _text(raw['location'], 200, allowEmpty: true);
      final priority = raw['priority'] ?? 0;
      if (text == null || date == null || location == null) return null;
      if (priority is! int || priority < 0 || priority > 4) return null;
      items.add(SharedItem(text: text, date: date, location: location, priority: priority));
    }
    return SharedItinerary(
      title: title,
      destination: destination,
      startDate: start,
      endDate: end,
      items: items,
    );
  }

  /// The activities grouped by day, oldest day first.
  Map<DateTime, List<SharedItem>> get byDay {
    final grouped = <DateTime, List<SharedItem>>{};
    for (final item in items) {
      grouped.putIfAbsent(item.date, () => []).add(item);
    }
    return Map.fromEntries(grouped.entries.toList()..sort((a, b) => a.key.compareTo(b.key)));
  }

  static String? _text(Object? value, int max, {bool allowEmpty = false}) {
    if (value is! String) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty && !allowEmpty) return null;
    return trimmed.length > max ? null : trimmed;
  }

  static DateTime? _day(Object? value) {
    if (value is! String) return null;
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(value);
    if (match == null) return null;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    if (year < 1900 || year > 2200) return null;
    final date = DateTime.utc(year, month, day);
    // Rejects 2026-02-31, which DateTime would roll into March.
    if (date.month != month || date.day != day) return null;
    return date;
  }
}

class SharedItem {
  const SharedItem({
    required this.text,
    required this.date,
    this.location = '',
    this.priority = 0,
  });

  final String text;
  final DateTime date;
  final String location;
  final int priority;
}
