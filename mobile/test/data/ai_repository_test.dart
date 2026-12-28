import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/data/app_exception.dart';
import 'package:packurbag/data/repositories/ai_repository.dart';
import '../helpers/fake_api.dart';

void main() {
  late FakeAdapter adapter;
  late AiRepository repo;

  setUp(() {
    setUpStorage(secure: storedTokens());
    adapter = FakeAdapter((o) async => json(200, {'success': true}));
    repo = AiRepository(ApiClient.forTesting(adapter: adapter));
  });

  void answer(int status, Object body) => adapter.handler = (o) async => json(status, body);

  group('planTrip', () {
    test('sends plain days and only the filled-in fields, and reads the days', () async {
      answer(200, {
        'success': true,
        'data': {
          'days': [
            {
              'date': '2026-03-10',
              'items': [
                {'text': 'Beach', 'location': 'Baga', 'priority': 9},
                {'text': '', 'location': 'x'},
              ],
            },
            {'date': 'bad', 'items': [{'text': 'Skipped'}]},
            {'date': '2026-03-11', 'items': []},
          ],
        },
      });
      final days = await repo.planTrip(
        destination: 'Goa',
        startDate: DateTime.utc(2026, 3, 10),
        endDate: DateTime.utc(2026, 3, 11),
        interests: const ['Food'],
      );
      final request = adapter.to('/ai/plan-trip').single;
      expect(request.method, 'POST');
      expect(request.data, {
        'destination': 'Goa',
        'startDate': '2026-03-10',
        'endDate': '2026-03-11',
        'interests': ['Food'],
      });
      expect(days, hasLength(1));
      expect(days.single.date, DateTime.utc(2026, 3, 10));
      expect(days.single.items.single.text, 'Beach');
      expect(days.single.items.single.priority, 4);
    });

    test('sends the budget and currency when given', () async {
      answer(200, {'success': true, 'data': {'days': []}});
      await repo.planTrip(
        destination: 'Goa',
        startDate: DateTime.utc(2026, 3, 10),
        endDate: DateTime.utc(2026, 3, 10),
        budget: 500,
        budgetCurrency: 'USD',
      );
      final data = adapter.to('/ai/plan-trip').single.data as Map;
      expect(data['budget'], 500);
      expect(data['budgetCurrency'], 'USD');
      expect(data.containsKey('interests'), isFalse);
    });

    test('surfaces the server message, including "not configured"', () async {
      answer(503, {'success': false, 'message': 'AI is not configured on this server'});
      await expectLater(
        repo.planTrip(destination: 'Goa', startDate: DateTime.utc(2026, 3, 10), endDate: DateTime.utc(2026, 3, 10)),
        throwsA(isA<AppException>().having((e) => e.message, 'message', contains('not configured'))),
      );
    });
  });

  group('parseBooking', () {
    test('posts only the text and reads valid drafts', () async {
      answer(200, {
        'success': true,
        'data': {
          'items': [
            {'kind': 'train', 'text': '09:10 Train 12951', 'date': '2026-03-10', 'location': 'Mumbai Central'},
            {'kind': 'weird', 'text': 'Thing', 'date': '2026-03-11'},
            {'kind': 'hotel', 'text': 'No date'},
          ],
        },
      });
      final drafts = await repo.parseBooking('my booking');
      expect(adapter.to('/ai/parse-booking').single.data, {'text': 'my booking'});
      expect(drafts, hasLength(2));
      expect(drafts[0].kind, BookingKind.train);
      expect(drafts[0].date, DateTime.utc(2026, 3, 10));
      expect(drafts[1].kind, BookingKind.other);
      expect(drafts[1].location, '');
    });

    test('throws the server message on failure', () async {
      answer(502, {'success': false, 'message': "Couldn't read that booking, try again"});
      await expectLater(
        repo.parseBooking('x'),
        throwsA(isA<AppException>().having((e) => e.message, 'message', contains("Couldn't read"))),
      );
    });
  });
}
