import 'repositories/weather_repository.dart';

// Packing suggestions from the destination's weather, by fixed rules (no AI).
// They are only suggestions: the packing tab shows them and the user adds the
// ones they want with a tap. Nothing is ever added automatically.

class PackingSuggestion {
  const PackingSuggestion({required this.text, required this.category, required this.reason});
  final String text;
  final String category;
  final String reason;

  @override
  String toString() => 'PackingSuggestion($text, $category, $reason)';
}

class PackingSuggestions {
  const PackingSuggestions({
    required this.items,
    required this.usedForecast,
    required this.basedOnCurrentWeather,
  });

  static const none = PackingSuggestions(items: [], usedForecast: false, basedOnCurrentWeather: false);

  final List<PackingSuggestion> items;

  /// Some trip days are inside the 5-day forecast.
  final bool usedForecast;

  /// Some (or all) trip days are beyond the forecast, so today's weather was
  /// used for them. The UI says so.
  final bool basedOnCurrentWeather;
}

class _Reading {
  const _Reading({required this.min, required this.max, required this.wet, required this.snow, this.day});
  final double min;
  final double max;
  final bool wet;
  final bool snow;

  /// Null for current weather.
  final DateTime? day;
}

const _wetConditions = {'rain', 'drizzle', 'thunderstorm'};
const rainChanceThreshold = 0.4;

String _day(DateTime d) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${months[d.month - 1]}';
}

String _deg(double c) => '${c.round()}°C';

/// Suggestions for a trip from [tripStart] to [tripEnd] (calendar days, UTC
/// midnight). Trip days inside [forecast] use it; days beyond it use
/// [current]. Items whose text is already in [existingTexts] (compared
/// trimmed and case-insensitive) are left out.
PackingSuggestions suggestPacking({
  required DateTime tripStart,
  required DateTime tripEnd,
  required List<ForecastDay> forecast,
  Weather? current,
  required DateTime today,
  required Set<String> existingTexts,
}) {
  final start = DateTime.utc(tripStart.year, tripStart.month, tripStart.day);
  final end = DateTime.utc(tripEnd.year, tripEnd.month, tripEnd.day);
  final todayDay = DateTime.utc(today.year, today.month, today.day);
  if (end.isBefore(todayDay) || end.isBefore(start)) return PackingSuggestions.none;
  final firstDay = start.isBefore(todayDay) ? todayDay : start;

  final byDate = {for (final d in forecast) DateTime.utc(d.date.year, d.date.month, d.date.day): d};
  final readings = <_Reading>[];
  var uncovered = false;
  final dayCount = end.difference(firstDay).inDays + 1;
  for (var i = 0; i < dayCount; i++) {
    final day = DateTime.utc(firstDay.year, firstDay.month, firstDay.day + i);
    final f = byDate[day];
    if (f == null) {
      uncovered = true;
      // Past the end of the forecast every later day is uncovered too.
      if (byDate.keys.every((d) => d.isBefore(day))) break;
      continue;
    }
    readings.add(_Reading(
      min: f.minC,
      max: f.maxC,
      wet: f.rainChance >= rainChanceThreshold || _wetConditions.contains(f.condition.toLowerCase()),
      snow: f.condition.toLowerCase() == 'snow',
      day: day,
    ));
  }
  final usedForecast = readings.isNotEmpty;
  var usedCurrent = false;
  if (uncovered && current != null) {
    final condition = current.condition.toLowerCase();
    final temps = [current.tempCelsius, current.feelsLikeCelsius];
    readings.add(_Reading(
      min: temps.reduce((a, b) => a < b ? a : b),
      max: temps.reduce((a, b) => a > b ? a : b),
      wet: _wetConditions.contains(condition),
      snow: condition == 'snow',
    ));
    usedCurrent = true;
  }
  if (readings.isEmpty) return PackingSuggestions.none;

  final out = <PackingSuggestion>[];
  final existing = {for (final t in existingTexts) t.trim().toLowerCase()};
  void add(String text, String category, String reason) {
    final key = text.toLowerCase();
    if (existing.contains(key) || out.any((s) => s.text.toLowerCase() == key)) return;
    out.add(PackingSuggestion(text: text, category: category, reason: reason));
  }

  String when(_Reading r) => r.day == null ? 'now' : 'on ${_day(r.day!)}';

  final wet = readings.where((r) => r.wet).toList();
  if (wet.isNotEmpty) {
    final reason = 'Rain likely ${when(wet.first)}';
    add('Umbrella', 'Accessories', reason);
    add('Rain jacket', 'Clothing', reason);
  }
  final coldest = readings.reduce((a, b) => a.min <= b.min ? a : b);
  if (coldest.min < 10) {
    final reason = 'Lows of ${_deg(coldest.min)} ${when(coldest)}';
    add('Warm jacket', 'Clothing', reason);
    add('Gloves', 'Accessories', reason);
  }
  if (coldest.min < 2) {
    add('Thermal layers', 'Clothing', 'Near freezing ${when(coldest)}');
  }
  final hottest = readings.reduce((a, b) => a.max >= b.max ? a : b);
  if (hottest.max >= 30) {
    final reason = 'Highs of ${_deg(hottest.max)} ${when(hottest)}';
    add('Sunscreen', 'Toiletries', reason);
    add('Hat', 'Clothing', reason);
    add('Water bottle', 'Gear', reason);
  }
  if (hottest.max >= 35) {
    add('Light cotton clothes', 'Clothing', 'Very hot: ${_deg(hottest.max)} ${when(hottest)}');
  }
  final snowy = readings.where((r) => r.snow).toList();
  if (snowy.isNotEmpty) {
    add('Waterproof boots', 'Clothing', 'Snow ${when(snowy.first)}');
  }
  return PackingSuggestions(items: out, usedForecast: usedForecast, basedOnCurrentWeather: usedCurrent);
}
