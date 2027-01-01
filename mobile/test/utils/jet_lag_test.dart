import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/utils/jet_lag.dart';
import 'package:packurbag/utils/time_zones.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  tz.Location zone(String name) {
    final location = locationOrNull(name);
    expect(location, isNotNull, reason: name);
    return location!;
  }

  test('India to London: 4 h 30 min behind in summer, 5 h 30 min in winter, so DST shows', () {
    final summer = compareZones(
      home: zone('Asia/Kolkata'),
      destination: zone('Europe/London'),
      tripStart: DateTime.utc(2026, 7, 10),
    );
    expect(summer.difference, const Duration(hours: -4, minutes: -30));
    final winter = compareZones(
      home: zone('Asia/Kolkata'),
      destination: zone('Europe/London'),
      tripStart: DateTime.utc(2026, 12, 10),
    );
    expect(winter.difference, const Duration(hours: -5, minutes: -30));
  });

  test('the day the clocks change in London (25 Oct 2026) uses the offset of that noon', () {
    final before = compareZones(
      home: zone('Asia/Kolkata'),
      destination: zone('Europe/London'),
      tripStart: DateTime.utc(2026, 10, 24),
    );
    final after = compareZones(
      home: zone('Asia/Kolkata'),
      destination: zone('Europe/London'),
      tripStart: DateTime.utc(2026, 10, 25),
    );
    expect(before.difference, const Duration(hours: -4, minutes: -30));
    expect(after.difference, const Duration(hours: -5, minutes: -30));
  });

  test('India to Tokyo is 3 h 30 min ahead, flying east', () {
    final result = compareZones(
      home: zone('Asia/Kolkata'),
      destination: zone('Asia/Tokyo'),
      tripStart: DateTime.utc(2026, 3, 1),
    );
    expect(result.difference, const Duration(hours: 3, minutes: 30));
    expect(result.direction, JetLagDirection.east);
    expect(result.littleOrNoJetLag, isFalse);
    expect(describeDifference(result.difference), '3 h 30 min ahead of home');
    expect(result.tips.join(' '), contains('Flying east'));
    expect(result.tips.last, jetLagDisclaimer);
    expect(result.prepDays, 4);
  });

  test('west: 10 h 30 min at 1.5 h per day is 7 days, capped at 5', () {
    final result = compareZones(
      home: zone('Asia/Kolkata'),
      destination: zone('America/New_York'),
      tripStart: DateTime.utc(2026, 1, 15),
    );
    expect(result.direction, JetLagDirection.west);
    expect(result.difference, const Duration(hours: -10, minutes: -30));
    expect(result.prepDays, 5);
    expect(result.tips.join(' '), contains('later'));
  });

  test('same zone and small differences say little or no jet lag', () {
    final same = compareZones(
      home: zone('Asia/Kolkata'),
      destination: zone('Asia/Kolkata'),
      tripStart: DateTime.utc(2026, 3, 1),
    );
    expect(same.direction, JetLagDirection.none);
    expect(same.littleOrNoJetLag, isTrue);
    expect(describeDifference(same.difference), 'Same time as home');
    expect(same.tips.first, contains('Little or no jet lag expected'));

    final small = compareZones(
      home: zone('Asia/Kolkata'),
      destination: zone('Asia/Dubai'),
      tripStart: DateTime.utc(2026, 3, 1),
    );
    expect(small.difference, const Duration(hours: -1, minutes: -30));
    expect(small.littleOrNoJetLag, isTrue);
    expect(describeDifference(small.difference), '1 h 30 min behind home');
  });

  test('exactly two hours is no longer "little or no jet lag"', () {
    final two = compareZones(
      home: zone('Asia/Dubai'),
      destination: zone('Asia/Dhaka'),
      tripStart: DateTime.utc(2026, 3, 1),
    );
    expect(two.difference, const Duration(hours: 2));
    expect(two.littleOrNoJetLag, isFalse);
    final under = compareZones(
      home: zone('Asia/Dubai'),
      destination: zone('Asia/Tashkent'),
      tripStart: DateTime.utc(2026, 3, 1),
    );
    expect(under.difference, const Duration(hours: 1));
    expect(under.littleOrNoJetLag, isTrue);
  });
}
