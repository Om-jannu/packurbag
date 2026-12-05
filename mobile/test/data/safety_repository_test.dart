import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/data/app_exception.dart';
import 'package:packurbag/data/repositories/safety_repository.dart';

import '../helpers/fake_api.dart';

Matcher throwsAppException(String message) =>
    throwsA(isA<AppException>().having((e) => e.message, 'message', message));

void main() {
  late FakeAdapter adapter;
  late SafetyRepository repo;

  setUp(() {
    setUpStorage(secure: storedTokens());
    adapter = FakeAdapter((o) async => json(200, {'success': true}));
    repo = SafetyRepository(ApiClient.forTesting(adapter: adapter));
  });

  void answer(int status, Object body) => adapter.handler = (o) async => json(status, body);
  FakeRequest last() => adapter.requests.last;

  group('fetchBlockedTravelers', () {
    test('GETs /users/blocks and parses the list', () async {
      answer(200, {
        'success': true,
        'data': [
          {'userId': 'u2', 'username': 'ben'},
          {'userId': 'u3', 'username': 'cal'},
        ],
      });
      final blocked = await repo.fetchBlockedTravelers();
      expect(last().method, 'GET');
      expect(last().path, '/users/blocks');
      expect(blocked.map((b) => b.userId), ['u2', 'u3']);
      expect(blocked.map((b) => b.username), ['ben', 'cal']);
    });

    test('throws the backend message on failure', () async {
      answer(404, {'success': false, 'message': 'User not found'});
      await expectLater(repo.fetchBlockedTravelers(), throwsAppException('User not found'));
    });
  });

  group('block', () {
    test('POSTs the user id', () async {
      await repo.block('u2');
      expect(last().method, 'POST');
      expect(last().path, '/users/blocks');
      expect(last().data, {'userId': 'u2'});
    });

    test('throws the backend message on failure', () async {
      answer(400, {'success': false, 'message': "You can't block yourself"});
      await expectLater(repo.block('u1'), throwsAppException("You can't block yourself"));
    });
  });

  group('unblock', () {
    test('DELETEs /users/blocks/:userId', () async {
      await repo.unblock('u2');
      expect(last().method, 'DELETE');
      expect(last().path, '/users/blocks/u2');
    });

    test('throws when success is false', () async {
      answer(200, {'success': false, 'message': 'Error unblocking traveler'});
      await expectLater(repo.unblock('u2'), throwsAppException('Error unblocking traveler'));
    });
  });

  group('report', () {
    test('POSTs the reported user, the reason name and the note', () async {
      answer(201, {'success': true, 'message': 'Report sent. Thanks for letting us know.'});
      await repo.report(userId: 'u2', reason: ReportReason.harassment, note: 'rude');
      expect(last().method, 'POST');
      expect(last().path, '/reports');
      expect(last().data, {'reportedUserId': 'u2', 'reason': 'harassment', 'note': 'rude'});
    });

    test('sends an empty note by default', () async {
      await repo.report(userId: 'u2', reason: ReportReason.other);
      expect(last().data, {'reportedUserId': 'u2', 'reason': 'other', 'note': ''});
    });

    test('throws the backend message, e.g. the daily limit', () async {
      answer(429, {'success': false, 'message': 'Too many requests. Try again later.'});
      await expectLater(
        repo.report(userId: 'u2', reason: ReportReason.spam),
        throwsAppException('Too many requests. Try again later.'),
      );
    });
  });

  test('reason names match the server and every reason has a label', () {
    expect(ReportReason.values.map((r) => r.name),
        ['spam', 'harassment', 'inappropriate', 'scam', 'other']);
    expect(ReportReason.values.map((r) => r.label), [
      'Spam',
      'Harassment or bullying',
      'Inappropriate content',
      'Scam or fraud',
      'Something else',
    ]);
  });
}
