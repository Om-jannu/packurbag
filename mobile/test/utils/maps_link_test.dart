import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/utils/maps_link.dart';

void main() {
  group('mapsGeoUri', () {
    test('searches for the place and the destination together', () {
      final uri = mapsGeoUri('Louvre Museum', 'Paris');
      expect(uri.scheme, 'geo');
      expect(uri.path, '0,0');
      expect(uri.queryParameters['q'], 'Louvre Museum, Paris');
    });

    test('encodes & and # so they stay part of the name', () {
      final uri = mapsGeoUri('Tom & Jerry #1', 'Goa');
      expect(uri.queryParameters['q'], 'Tom & Jerry #1, Goa');
      expect(uri.toString(), isNot(contains('&Jerry')));
      expect(uri.toString(), isNot(contains('#1')));
    });

    test('keeps non-Latin names', () {
      final uri = mapsGeoUri('金閣寺', '京都');
      expect(uri.queryParameters['q'], '金閣寺, 京都');
      expect(Uri.parse(uri.toString()).queryParameters['q'], '金閣寺, 京都');
    });

    test('uses the place alone when there is no destination', () {
      expect(mapsGeoUri('Louvre', '  ').queryParameters['q'], 'Louvre');
    });
  });

  group('mapsWebUri', () {
    test('is an https Google Maps search with both parts', () {
      final uri = mapsWebUri('Tom & Jerry', 'New York');
      expect(uri.scheme, 'https');
      expect(uri.host, 'www.google.com');
      expect(uri.path, '/maps/search/');
      expect(uri.queryParameters['api'], '1');
      expect(uri.queryParameters['query'], 'Tom & Jerry, New York');
    });
  });

  group('openPlace', () {
    test('opens the geo link first', () async {
      final tried = <Uri>[];
      final ok = await openPlace('Louvre', 'Paris', launch: (uri) async {
        tried.add(uri);
        return true;
      });
      expect(ok, isTrue);
      expect(tried.single.scheme, 'geo');
    });

    test('falls back to the web link', () async {
      final tried = <Uri>[];
      final ok = await openPlace('Louvre', 'Paris', launch: (uri) async {
        tried.add(uri);
        return uri.scheme == 'https';
      });
      expect(ok, isTrue);
      expect(tried.map((u) => u.scheme), ['geo', 'https']);
    });

    test('falls back when the platform throws', () async {
      final ok = await openPlace('Louvre', 'Paris', launch: (uri) async {
        if (uri.scheme == 'geo') throw PlatformException(code: 'ACTIVITY_NOT_FOUND');
        return true;
      });
      expect(ok, isTrue);
    });

    test('returns false when nothing opens', () async {
      final ok = await openPlace('Louvre', 'Paris', launch: (_) async => false);
      expect(ok, isFalse);
    });
  });
}
