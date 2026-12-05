import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Maps an OpenWeatherMap icon code (for example `10n`) to a bundled Lucide
/// icon. The app used to load OpenWeatherMap's own icon images, which meant
/// the phone contacted openweathermap.org directly; drawing a bundled icon
/// keeps every weather request going through our backend, as the privacy
/// page says.
///
/// The first two characters are the condition and the last one is `d` for
/// day or `n` for night. Unknown codes fall back to the partly-cloudy icon.
IconData weatherIcon(String code) {
  final condition = code.length >= 2 ? code.substring(0, 2) : code;
  final isNight = code.endsWith('n');
  switch (condition) {
    case '01':
      return isNight ? LucideIcons.moon : LucideIcons.sun;
    case '02':
      return isNight ? LucideIcons.cloudMoon : LucideIcons.cloudSun;
    case '03':
      return LucideIcons.cloud;
    case '04':
      return LucideIcons.cloudy;
    case '09':
      return LucideIcons.cloudDrizzle;
    case '10':
      return isNight ? LucideIcons.cloudMoonRain : LucideIcons.cloudSunRain;
    case '11':
      return LucideIcons.cloudLightning;
    case '13':
      return LucideIcons.snowflake;
    case '50':
      return LucideIcons.cloudFog;
    default:
      return LucideIcons.cloudSun;
  }
}
