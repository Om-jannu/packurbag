import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

// Opens an itinerary place in whichever maps app the phone has. The search
// text is "<place>, <destination>" so a common name ("Central Park") lands in
// the right city. Nothing is sent anywhere by the app itself: the link is
// handed to the maps app, and no API key is involved.

String _query(String place, String destination) {
  final p = place.trim();
  final d = destination.trim();
  if (d.isEmpty) return p;
  if (p.isEmpty) return d;
  return '$p, $d';
}

/// `geo:0,0?q=<place>, <destination>`, which any installed maps app can open.
Uri mapsGeoUri(String place, String destination) => Uri(
      scheme: 'geo',
      path: '0,0',
      queryParameters: {'q': _query(place, destination)},
    );

/// The same search on Google Maps in a browser, for phones with no maps app.
Uri mapsWebUri(String place, String destination) => Uri.https(
      'www.google.com',
      '/maps/search/',
      {'api': '1', 'query': _query(place, destination)},
    );

typedef UrlLauncher = Future<bool> Function(Uri uri);

Future<bool> _launchExternally(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// Tries the geo link, then the web link. Returns false when neither opens,
/// so the caller can say "No maps app found".
Future<bool> openPlace(
  String place,
  String destination, {
  UrlLauncher launch = _launchExternally,
}) async {
  for (final uri in [mapsGeoUri(place, destination), mapsWebUri(place, destination)]) {
    try {
      if (await launch(uri)) return true;
    } on PlatformException {
      // No app handles this kind of link; try the next one.
    }
  }
  return false;
}
