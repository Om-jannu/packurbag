/// A built-in map from common destinations to IANA time zone names. It is
/// static data: nothing is fetched. The bundled database keeps one name per
/// set of identical rules, so a few places (Amsterdam, Oslo, Muscat, ...)
/// point at a zone with the same offset and daylight saving, such as
/// Europe/Brussels for Amsterdam.
///
/// Countries that span several zones (USA, Canada, Russia, Brazil, Australia,
/// Indonesia, Mexico) are deliberately not mapped on their own. A wrong zone
/// would give wrong jet-lag advice, so the user picks one. Cities in them are
/// mapped.
const destinationZones = <String, String>{
  // India and neighbours
  'india': 'Asia/Kolkata',
  'mumbai': 'Asia/Kolkata',
  'bombay': 'Asia/Kolkata',
  'delhi': 'Asia/Kolkata',
  'new delhi': 'Asia/Kolkata',
  'bangalore': 'Asia/Kolkata',
  'bengaluru': 'Asia/Kolkata',
  'chennai': 'Asia/Kolkata',
  'madras': 'Asia/Kolkata',
  'kolkata': 'Asia/Kolkata',
  'calcutta': 'Asia/Kolkata',
  'hyderabad': 'Asia/Kolkata',
  'pune': 'Asia/Kolkata',
  'goa': 'Asia/Kolkata',
  'jaipur': 'Asia/Kolkata',
  'ahmedabad': 'Asia/Kolkata',
  'kochi': 'Asia/Kolkata',
  'cochin': 'Asia/Kolkata',
  'agra': 'Asia/Kolkata',
  'varanasi': 'Asia/Kolkata',
  'udaipur': 'Asia/Kolkata',
  'sri lanka': 'Asia/Colombo',
  'colombo': 'Asia/Colombo',
  'nepal': 'Asia/Kathmandu',
  'kathmandu': 'Asia/Kathmandu',
  'bhutan': 'Asia/Thimphu',
  'thimphu': 'Asia/Thimphu',
  'bangladesh': 'Asia/Dhaka',
  'dhaka': 'Asia/Dhaka',
  'maldives': 'Indian/Maldives',
  'pakistan': 'Asia/Karachi',
  'karachi': 'Asia/Karachi',
  'lahore': 'Asia/Karachi',
  'islamabad': 'Asia/Karachi',
  // East and South-East Asia
  'thailand': 'Asia/Bangkok',
  'bangkok': 'Asia/Bangkok',
  'phuket': 'Asia/Bangkok',
  'pattaya': 'Asia/Bangkok',
  'chiang mai': 'Asia/Bangkok',
  'vietnam': 'Asia/Ho_Chi_Minh',
  'hanoi': 'Asia/Ho_Chi_Minh',
  'ho chi minh': 'Asia/Ho_Chi_Minh',
  'saigon': 'Asia/Ho_Chi_Minh',
  'da nang': 'Asia/Ho_Chi_Minh',
  'singapore': 'Asia/Singapore',
  'malaysia': 'Asia/Singapore',
  'kuala lumpur': 'Asia/Singapore',
  'penang': 'Asia/Singapore',
  'jakarta': 'Asia/Jakarta',
  'bali': 'Asia/Makassar',
  'denpasar': 'Asia/Makassar',
  'philippines': 'Asia/Manila',
  'manila': 'Asia/Manila',
  'cebu': 'Asia/Manila',
  'hong kong': 'Asia/Hong_Kong',
  'macau': 'Asia/Macau',
  'china': 'Asia/Shanghai',
  'beijing': 'Asia/Shanghai',
  'shanghai': 'Asia/Shanghai',
  'guangzhou': 'Asia/Shanghai',
  'shenzhen': 'Asia/Shanghai',
  'taiwan': 'Asia/Taipei',
  'taipei': 'Asia/Taipei',
  'japan': 'Asia/Tokyo',
  'tokyo': 'Asia/Tokyo',
  'osaka': 'Asia/Tokyo',
  'kyoto': 'Asia/Tokyo',
  'south korea': 'Asia/Seoul',
  'korea': 'Asia/Seoul',
  'seoul': 'Asia/Seoul',
  'busan': 'Asia/Seoul',
  'cambodia': 'Asia/Bangkok',
  'phnom penh': 'Asia/Bangkok',
  'siem reap': 'Asia/Bangkok',
  'laos': 'Asia/Bangkok',
  'vientiane': 'Asia/Bangkok',
  'myanmar': 'Asia/Yangon',
  'yangon': 'Asia/Yangon',
  'mongolia': 'Asia/Ulaanbaatar',
  'ulaanbaatar': 'Asia/Ulaanbaatar',
  'uzbekistan': 'Asia/Tashkent',
  'tashkent': 'Asia/Tashkent',
  'almaty': 'Asia/Almaty',
  // Middle East
  'uae': 'Asia/Dubai',
  'united arab emirates': 'Asia/Dubai',
  'dubai': 'Asia/Dubai',
  'abu dhabi': 'Asia/Dubai',
  'qatar': 'Asia/Qatar',
  'doha': 'Asia/Qatar',
  'saudi arabia': 'Asia/Riyadh',
  'riyadh': 'Asia/Riyadh',
  'jeddah': 'Asia/Riyadh',
  'oman': 'Asia/Dubai',
  'muscat': 'Asia/Dubai',
  'kuwait': 'Asia/Riyadh',
  'bahrain': 'Asia/Qatar',
  'jordan': 'Asia/Amman',
  'amman': 'Asia/Amman',
  'israel': 'Asia/Jerusalem',
  'tel aviv': 'Asia/Jerusalem',
  'jerusalem': 'Asia/Jerusalem',
  'lebanon': 'Asia/Beirut',
  'beirut': 'Asia/Beirut',
  'iran': 'Asia/Tehran',
  'tehran': 'Asia/Tehran',
  'turkey': 'Europe/Istanbul',
  'turkiye': 'Europe/Istanbul',
  'istanbul': 'Europe/Istanbul',
  'ankara': 'Europe/Istanbul',
  'egypt': 'Africa/Cairo',
  'cairo': 'Africa/Cairo',
  // Europe
  'uk': 'Europe/London',
  'united kingdom': 'Europe/London',
  'england': 'Europe/London',
  'scotland': 'Europe/London',
  'wales': 'Europe/London',
  'london': 'Europe/London',
  'edinburgh': 'Europe/London',
  'manchester': 'Europe/London',
  'ireland': 'Europe/Dublin',
  'dublin': 'Europe/Dublin',
  'france': 'Europe/Paris',
  'paris': 'Europe/Paris',
  'germany': 'Europe/Berlin',
  'berlin': 'Europe/Berlin',
  'munich': 'Europe/Berlin',
  'frankfurt': 'Europe/Berlin',
  'netherlands': 'Europe/Brussels',
  'amsterdam': 'Europe/Brussels',
  'belgium': 'Europe/Brussels',
  'brussels': 'Europe/Brussels',
  'switzerland': 'Europe/Zurich',
  'zurich': 'Europe/Zurich',
  'geneva': 'Europe/Zurich',
  'austria': 'Europe/Vienna',
  'vienna': 'Europe/Vienna',
  'italy': 'Europe/Rome',
  'rome': 'Europe/Rome',
  'milan': 'Europe/Rome',
  'venice': 'Europe/Rome',
  'florence': 'Europe/Rome',
  'spain': 'Europe/Madrid',
  'madrid': 'Europe/Madrid',
  'barcelona': 'Europe/Madrid',
  'portugal': 'Europe/Lisbon',
  'lisbon': 'Europe/Lisbon',
  'greece': 'Europe/Athens',
  'athens': 'Europe/Athens',
  'czech republic': 'Europe/Prague',
  'czechia': 'Europe/Prague',
  'prague': 'Europe/Prague',
  'hungary': 'Europe/Budapest',
  'budapest': 'Europe/Budapest',
  'poland': 'Europe/Warsaw',
  'warsaw': 'Europe/Warsaw',
  'denmark': 'Europe/Berlin',
  'copenhagen': 'Europe/Berlin',
  'sweden': 'Europe/Berlin',
  'stockholm': 'Europe/Berlin',
  'norway': 'Europe/Berlin',
  'oslo': 'Europe/Berlin',
  'finland': 'Europe/Helsinki',
  'helsinki': 'Europe/Helsinki',
  'iceland': 'Africa/Abidjan',
  'reykjavik': 'Africa/Abidjan',
  'croatia': 'Europe/Belgrade',
  'zagreb': 'Europe/Belgrade',
  'romania': 'Europe/Bucharest',
  'bucharest': 'Europe/Bucharest',
  'moscow': 'Europe/Moscow',
  'st petersburg': 'Europe/Moscow',
  'saint petersburg': 'Europe/Moscow',
  // Africa and Indian Ocean
  'morocco': 'Africa/Casablanca',
  'casablanca': 'Africa/Casablanca',
  'marrakech': 'Africa/Casablanca',
  'kenya': 'Africa/Nairobi',
  'nairobi': 'Africa/Nairobi',
  'tanzania': 'Africa/Nairobi',
  'zanzibar': 'Africa/Nairobi',
  'south africa': 'Africa/Johannesburg',
  'cape town': 'Africa/Johannesburg',
  'johannesburg': 'Africa/Johannesburg',
  'nigeria': 'Africa/Lagos',
  'lagos': 'Africa/Lagos',
  'ethiopia': 'Africa/Nairobi',
  'addis ababa': 'Africa/Nairobi',
  'mauritius': 'Indian/Mauritius',
  'seychelles': 'Asia/Dubai',
  // North America (cities only; the bare countries are left unmapped)
  'new york': 'America/New_York',
  'boston': 'America/New_York',
  'washington dc': 'America/New_York',
  'miami': 'America/New_York',
  'atlanta': 'America/New_York',
  'chicago': 'America/Chicago',
  'houston': 'America/Chicago',
  'dallas': 'America/Chicago',
  'new orleans': 'America/Chicago',
  'denver': 'America/Denver',
  'phoenix': 'America/Phoenix',
  'los angeles': 'America/Los_Angeles',
  'san francisco': 'America/Los_Angeles',
  'seattle': 'America/Los_Angeles',
  'las vegas': 'America/Los_Angeles',
  'san diego': 'America/Los_Angeles',
  'honolulu': 'Pacific/Honolulu',
  'hawaii': 'Pacific/Honolulu',
  'anchorage': 'America/Anchorage',
  'toronto': 'America/Toronto',
  'ottawa': 'America/Toronto',
  'montreal': 'America/Toronto',
  'vancouver': 'America/Vancouver',
  'calgary': 'America/Edmonton',
  'mexico city': 'America/Mexico_City',
  'cancun': 'America/Cancun',
  // Central and South America
  'cuba': 'America/Havana',
  'havana': 'America/Havana',
  'jamaica': 'America/Jamaica',
  'costa rica': 'America/Costa_Rica',
  'panama': 'America/Panama',
  'colombia': 'America/Bogota',
  'bogota': 'America/Bogota',
  'peru': 'America/Lima',
  'lima': 'America/Lima',
  'argentina': 'America/Argentina/Buenos_Aires',
  'buenos aires': 'America/Argentina/Buenos_Aires',
  'chile': 'America/Santiago',
  'santiago': 'America/Santiago',
  'sao paulo': 'America/Sao_Paulo',
  'rio de janeiro': 'America/Sao_Paulo',
  'rio': 'America/Sao_Paulo',
  // Oceania
  'sydney': 'Australia/Sydney',
  'melbourne': 'Australia/Melbourne',
  'canberra': 'Australia/Sydney',
  'brisbane': 'Australia/Brisbane',
  'perth': 'Australia/Perth',
  'adelaide': 'Australia/Adelaide',
  'new zealand': 'Pacific/Auckland',
  'auckland': 'Pacific/Auckland',
  'wellington': 'Pacific/Auckland',
  'fiji': 'Pacific/Fiji',
};

/// Countries that span several zones and so have no entry of their own. When
/// the destination text names one, a match must come from that country's
/// side of the world (the listed zone prefixes), so "Paris, USA" is not
/// answered with Paris, France.
const _multiZoneCountries = <String, List<String>>{
  'usa': ['America/', 'Pacific/'],
  'us': ['America/', 'Pacific/'],
  'united states': ['America/', 'Pacific/'],
  'united states of america': ['America/', 'Pacific/'],
  'america': ['America/', 'Pacific/'],
  'canada': ['America/'],
  'mexico': ['America/'],
  'brazil': ['America/'],
  'russia': ['Europe/', 'Asia/'],
  'australia': ['Australia/'],
  'indonesia': ['Asia/'],
};

const _folds = <String, String>{
  'áàâãäå': 'a',
  'éèêë': 'e',
  'íìîïı': 'i',
  'óòôõö': 'o',
  'úùûü': 'u',
  'ç': 'c',
  'ñ': 'n',
};

String _normalise(String text) {
  var lower = text.toLowerCase();
  _folds.forEach((accented, plain) {
    for (final ch in accented.split('')) {
      lower = lower.replaceAll(ch, plain);
    }
  });
  return lower.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}

bool _hasWords(String text, String key) => ' $text '.contains(' $key ');

/// The IANA zone for a destination such as "Tokyo, Japan" or "Goa", or null
/// when it is not in the built-in map (or only names a multi-zone country).
///
/// Order: the whole text, then each comma-separated part from the last (the
/// country) to the first, then the longest known name appearing as whole
/// words anywhere in the text.
String? lookupZone(String destination) {
  final text = _normalise(destination);
  if (text.isEmpty) return null;
  final allowedPrefixes = <String>[];
  for (final entry in _multiZoneCountries.entries) {
    if (_hasWords(text, entry.key)) allowedPrefixes.addAll(entry.value);
  }
  String? accept(String? zone) {
    if (zone == null) return null;
    if (allowedPrefixes.isNotEmpty && !allowedPrefixes.any(zone.startsWith)) return null;
    return zone;
  }

  final whole = accept(destinationZones[text]);
  if (whole != null) return whole;
  for (final part in destination.split(',').reversed) {
    final zone = accept(destinationZones[_normalise(part)]);
    if (zone != null) return zone;
  }
  final keys = destinationZones.keys.toList()..sort((a, b) => b.length.compareTo(a.length));
  for (final key in keys) {
    if (_hasWords(text, key)) {
      final zone = accept(destinationZones[key]);
      if (zone != null) return zone;
    }
  }
  return null;
}
