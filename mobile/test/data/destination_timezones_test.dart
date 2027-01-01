import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/destination_timezones.dart';
import 'package:packurbag/utils/time_zones.dart';

void main() {
  test('every mapped zone exists in the bundled time zone database', () {
    for (final entry in destinationZones.entries) {
      expect(locationOrNull(entry.value), isNotNull, reason: '${entry.key} -> ${entry.value}');
    }
  });

  test('the map has about 150 or more destinations', () {
    expect(destinationZones.length, greaterThanOrEqualTo(150));
  });

  test('known cities, countries and aliases', () {
    expect(lookupZone('Tokyo'), 'Asia/Tokyo');
    expect(lookupZone('Tokyo, Japan'), 'Asia/Tokyo');
    expect(lookupZone('  LONDON  '), 'Europe/London');
    expect(lookupZone('Bombay'), 'Asia/Kolkata');
    expect(lookupZone('UK'), 'Europe/London');
    expect(lookupZone('Goa, India'), 'Asia/Kolkata');
    expect(lookupZone('New York City'), 'America/New_York');
    expect(lookupZone('Bali, Indonesia'), 'Asia/Makassar');
    expect(lookupZone('Sydney, Australia'), 'Australia/Sydney');
    expect(lookupZone('São Paulo, Brazil'), 'America/Sao_Paulo');
    expect(lookupZone('Dubai'), 'Asia/Dubai');
    expect(lookupZone('Trip to Paris with friends'), 'Europe/Paris');
  });

  test('countries that span several zones are left unmapped', () {
    for (final name in ['USA', 'United States', 'Canada', 'Russia', 'Brazil', 'Australia', 'Indonesia', 'Mexico']) {
      expect(lookupZone(name), isNull, reason: name);
    }
    expect(lookupZone('Texas, USA'), isNull);
  });

  test('a city from another continent is not accepted next to a multi-zone country', () {
    expect(lookupZone('Paris, USA'), isNull);
    expect(lookupZone('Chicago, USA'), 'America/Chicago');
    expect(lookupZone('Vancouver, Canada'), 'America/Vancouver');
  });

  test('unknown and empty destinations return null, and names inside words do not match', () {
    expect(lookupZone(''), isNull);
    expect(lookupZone('   '), isNull);
    expect(lookupZone('Atlantis'), isNull);
    // "oman" sits inside "romania"; "goa" inside "bogoa". Whole words only.
    expect(lookupZone('Bogoa'), isNull);
    expect(lookupZone('Romania'), 'Europe/Bucharest');
  });
}
