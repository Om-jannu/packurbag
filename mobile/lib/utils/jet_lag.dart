import 'package:timezone/timezone.dart' as tz;

enum JetLagDirection { none, east, west }

/// Home against destination on one day.
class ZoneComparison {
  const ZoneComparison({
    required this.homeOffset,
    required this.destinationOffset,
    required this.tips,
    required this.prepDays,
  });

  final Duration homeOffset;
  final Duration destinationOffset;

  /// Destination minus home. Positive: the destination clock is ahead.
  Duration get difference => destinationOffset - homeOffset;

  JetLagDirection get direction => difference == Duration.zero
      ? JetLagDirection.none
      : (difference.isNegative ? JetLagDirection.west : JetLagDirection.east);

  /// Under two hours apart: little or no jet lag is expected.
  bool get littleOrNoJetLag => difference.inMinutes.abs() < 120;

  final List<String> tips;

  /// Days of gradual sleep shifting that cover the gap at the guidance rate;
  /// 0 when the gap is small.
  final int prepDays;
}

const jetLagDisclaimer = 'General guidance, not medical advice.';

/// Rates used for the tips: about 1 hour per day eastward, 1.5 westward.
const _eastHoursPerDay = 1.0;
const _westHoursPerDay = 1.5;

Duration _offsetOn(tz.Location zone, DateTime day) =>
    tz.TZDateTime(zone, day.year, day.month, day.day, 12).timeZoneOffset;

/// Compares [home] and [destination] on [tripStart]'s calendar day, so the
/// offsets include daylight saving as it is on that day. [tripStart] is a
/// stored trip date: its UTC fields are the calendar day.
ZoneComparison compareZones({
  required tz.Location home,
  required tz.Location destination,
  required DateTime tripStart,
}) {
  final day = DateTime.utc(tripStart.toUtc().year, tripStart.toUtc().month, tripStart.toUtc().day);
  final homeOffset = _offsetOn(home, day);
  final destinationOffset = _offsetOn(destination, day);
  final difference = destinationOffset - homeOffset;
  final hours = difference.inMinutes.abs() / 60;

  if (hours < 2) {
    return ZoneComparison(
      homeOffset: homeOffset,
      destinationOffset: destinationOffset,
      prepDays: 0,
      tips: const ['Little or no jet lag expected. Keep your usual sleep times.', jetLagDisclaimer],
    );
  }

  final east = !difference.isNegative;
  final rate = east ? _eastHoursPerDay : _westHoursPerDay;
  final days = (hours / rate).ceil();
  final prepDays = days > 5 ? 5 : days;
  final shift = east ? 'earlier' : 'later';
  return ZoneComparison(
    homeOffset: homeOffset,
    destinationOffset: destinationOffset,
    prepDays: prepDays,
    tips: [
      'Flying ${east ? 'east' : 'west'}: the destination is ${_hours(hours)} ${east ? 'ahead of' : 'behind'} home, '
          'so your body clock has to move ${east ? 'forward' : 'back'}.',
      'Before you go, move your sleep and meals about ${_hours(rate)} $shift each day for up to $prepDays '
          '${prepDays == 1 ? 'day' : 'days'}.',
      'At the destination, get daylight in the morning and keep to local meal and sleep times.',
      'Drink water on the flight and go easy on caffeine and alcohol.',
      jetLagDisclaimer,
    ],
  );
}

String _hours(double hours) {
  final text = hours == hours.roundToDouble() ? hours.round().toString() : hours.toStringAsFixed(1);
  return text == '1' ? '1 hour' : '$text hours';
}

/// "3 h 30 min ahead", "5 h behind" or "same time", for destination against home.
String describeDifference(Duration difference) {
  if (difference == Duration.zero) return 'Same time as home';
  final minutes = difference.inMinutes.abs();
  final h = minutes ~/ 60;
  final m = minutes % 60;
  final parts = [if (h > 0) '$h h', if (m > 0) '$m min'].join(' ');
  return difference.isNegative ? '$parts behind home' : '$parts ahead of home';
}
