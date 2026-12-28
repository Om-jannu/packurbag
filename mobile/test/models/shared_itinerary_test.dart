import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/models/shared_itinerary.dart';

Map<String, dynamic> valid() => {
      'v': 1,
      'title': 'Goa',
      'destination': 'Goa, India',
      'startDate': '2026-12-01',
      'endDate': '2026-12-05',
      'items': [
        {'text': 'Fort', 'date': '2026-12-03', 'location': 'Aguada', 'priority': 2},
        {'text': 'Beach', 'date': '2026-12-02'},
      ],
    };

void main() {
  test('parses a valid payload', () {
    final shared = SharedItinerary.tryParse(valid())!;
    expect(shared.title, 'Goa');
    expect(shared.startDate, DateTime.utc(2026, 12, 1));
    expect(shared.endDate, DateTime.utc(2026, 12, 5));
    expect(shared.items, hasLength(2));
    expect(shared.items.first.location, 'Aguada');
    expect(shared.items.last.location, '');
    expect(shared.items.last.priority, 0);
    expect(shared.byDay.keys, [DateTime.utc(2026, 12, 2), DateTime.utc(2026, 12, 3)]);
  });

  test('accepts ISO timestamps for dates', () {
    final payload = valid()..['startDate'] = '2026-12-01T00:00:00.000Z';
    expect(SharedItinerary.tryParse(payload)!.startDate, DateTime.utc(2026, 12, 1));
  });

  test('returns null for anything invalid', () {
    final bad = <Object?>[
      null,
      'text',
      <String, dynamic>{},
      valid()..['v'] = 2,
      valid()..remove('v'),
      valid()..['title'] = '',
      valid()..['title'] = 5,
      valid()..['title'] = 'x' * 101,
      valid()..['destination'] = null,
      valid()..['startDate'] = 'banana',
      valid()..['startDate'] = '2026-02-31',
      valid()..['startDate'] = '0001-01-01',
      valid()..['endDate'] = '2026-11-01',
      valid()..['items'] = [],
      valid()..['items'] = 'nope',
      valid()..['items'] = [for (var i = 0; i < 101; i++) {'text': 'x', 'date': '2026-12-02'}],
      valid()..['items'] = ['nope'],
      valid()..['items'] = [{'text': '', 'date': '2026-12-02'}],
      valid()..['items'] = [{'text': 'x' * 501, 'date': '2026-12-02'}],
      valid()..['items'] = [{'text': 'x', 'date': 'soon'}],
      valid()..['items'] = [{'text': 'x', 'date': '2026-12-02', 'priority': 9}],
      valid()..['items'] = [{'text': 'x', 'date': '2026-12-02', 'priority': 'high'}],
      valid()..['items'] = [{'text': 'x', 'date': '2026-12-02', 'location': 3}],
    ];
    for (final payload in bad) {
      expect(SharedItinerary.tryParse(payload), isNull, reason: '$payload');
    }
  });
}
