import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:packurbag/widgets/weather_icon.dart';

void main() {
  test('every OpenWeatherMap icon code maps to a bundled icon', () {
    final expected = {
      '01d': LucideIcons.sun,
      '01n': LucideIcons.moon,
      '02d': LucideIcons.cloudSun,
      '02n': LucideIcons.cloudMoon,
      '03d': LucideIcons.cloud,
      '03n': LucideIcons.cloud,
      '04d': LucideIcons.cloudy,
      '04n': LucideIcons.cloudy,
      '09d': LucideIcons.cloudDrizzle,
      '09n': LucideIcons.cloudDrizzle,
      '10d': LucideIcons.cloudSunRain,
      '10n': LucideIcons.cloudMoonRain,
      '11d': LucideIcons.cloudLightning,
      '11n': LucideIcons.cloudLightning,
      '13d': LucideIcons.snowflake,
      '13n': LucideIcons.snowflake,
      '50d': LucideIcons.cloudFog,
      '50n': LucideIcons.cloudFog,
    };
    expected.forEach((code, icon) {
      expect(weatherIcon(code), icon, reason: code);
    });
  });

  test('an empty or unknown code falls back to partly cloudy', () {
    expect(weatherIcon(''), LucideIcons.cloudSun);
    expect(weatherIcon('zz'), LucideIcons.cloudSun);
  });
}
