import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/models/itinerary_item.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/utils/itinerary_pdf.dart';

ItineraryItem item(String id, String text, int day, {String location = ''}) => ItineraryItem(
      id: id,
      text: text,
      date: DateTime.utc(2026, 12, day),
      location: location,
    );

Trip trip(List<ItineraryItem> items) => Trip(
      id: 't1',
      title: 'Goa Escape',
      destination: 'Goa',
      startDate: DateTime.utc(2026, 12, 1),
      endDate: DateTime.utc(2026, 12, 5),
      itinerary: items,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('buildItineraryPdf', () {
    final items = [
      item('a', 'Beach morning', 1, location: 'Baga Beach'),
      item('b', 'Fort visit', 2, location: 'Aguada Fort'),
      for (var i = 0; i < 60; i++) item('x$i', 'Long list activity $i', 3),
    ];

    test('produces a PDF for the whole trip', () async {
      final bytes = await buildItineraryPdf(trip(items));
      expect(bytes, isNotEmpty);
      expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
    });

    test('a single day is smaller than the whole trip', () async {
      final whole = await buildItineraryPdf(trip(items));
      final one = await buildItineraryPdf(trip(items), day: DateTime.utc(2026, 12, 1));
      expect(latin1.decode(one.sublist(0, 5)), '%PDF-');
      expect(one.length, lessThan(whole.length));
    });

    test('characters the font lacks do not stop the PDF ("Share anyway")', () async {
      final bytes = await buildItineraryPdf(trip([item('a', 'लाल किला 京都 🎉', 1)]));
      expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
    });

    test('a trip with no activities still produces a PDF', () async {
      final bytes = await buildItineraryPdf(trip(const []));
      expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
    });
  });

  group('unsupportedCharacters', () {
    test('accepts Latin text with accents and punctuation', () async {
      expect(await unsupportedCharacters('Café Zürich – Đà Nẵng, 12:30 (Gate #4)'), isEmpty);
    });

    test('reports characters the font does not have', () async {
      final missing = await unsupportedCharacters('Red Fort लाल किला 京都 Ж');
      expect(missing, containsAll(['ल', '京', '都']));
      expect(missing, isNot(contains('R')));
      expect(missing, isNot(contains(' ')));
    });
  });

  group('itineraryPdfText', () {
    test('covers the trip header and the chosen items only', () {
      final t = trip([item('a', 'Beach', 1, location: 'Baga'), item('b', 'Fort', 2)]);
      final text = itineraryPdfText(t, day: DateTime.utc(2026, 12, 1));
      expect(text, contains('Goa Escape'));
      expect(text, contains('Beach'));
      expect(text, contains('Baga'));
      expect(text, isNot(contains('Fort')));
    });
  });
}
