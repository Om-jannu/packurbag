import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/emergency_numbers.dart';

void main() {
  test('every entry has at least one number, digits only', () {
    for (final entry in emergencyNumbers) {
      expect(entry.allNumbers, isNotEmpty, reason: entry.country);
      for (final number in entry.allNumbers) {
        expect(RegExp(r'^\d{2,5}$').hasMatch(number), isTrue, reason: '${entry.country} $number');
      }
    }
  });

  test('no duplicate countries or region codes', () {
    final countries = emergencyNumbers.map((e) => e.country).toList();
    expect(countries.toSet().length, countries.length);
    final regions = [for (final e in emergencyNumbers) ...e.regions];
    expect(regions.toSet().length, regions.length);
  });

  test('the source and the date checked are stated', () {
    expect(emergencyNumbersSource, isNotEmpty);
    expect(emergencyNumbersChecked, matches(RegExp(r'^\d{1,2} \w{3} \d{4}$')));
  });

  test('spot checks of well-known numbers', () {
    EmergencyNumberEntry byRegion(String code) => emergencyNumbers.firstWhere((e) => e.regions.contains(code));
    expect(byRegion('DE').general, '112');
    expect(byRegion('GB').general, '999');
    expect(byRegion('US').general, '911');
    expect(byRegion('CA').general, '911');
    expect(byRegion('AU').general, '000');
    expect(byRegion('NZ').general, '111');
    expect(byRegion('JP').police, '110');
    expect(byRegion('JP').ambulance, '119');
    expect(byRegion('SG').ambulance, '995');
    expect(byRegion('ZA').police, '10111');
    expect(byRegion('IN').general, '112');
  });
}
