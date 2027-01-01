import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/data/app_exception.dart';
import 'package:packurbag/data/repositories/split_request_repository.dart';
import 'package:packurbag/models/split_request.dart';

import '../helpers/fake_api.dart';
import '../helpers/split_request_fixtures.dart';

void main() {
  late FakeAdapter adapter;
  late SplitRequestRepository repo;

  setUp(() {
    setUpStorage(secure: storedTokens());
    adapter = FakeAdapter((o) async => json(200, {'success': true}));
    repo = SplitRequestRepository(ApiClient.forTesting(adapter: adapter));
  });

  void answer(int status, Object body) => adapter.handler = (o) async => json(status, body);
  FakeRequest last() => adapter.requests.last;

  group('create', () {
    test('POSTs only the intended fields, without a UPI id unless given', () async {
      answer(201, {
        'success': true,
        'data': {
          'request': requestJson(),
          'message': {
            '_id': 'm1',
            'conversationId': 'u1_u2',
            'senderId': 'u1',
            'receiverId': 'u2',
            'text': 'asha asked you for INR 1,250.00',
            'createdAt': '2030-01-01T09:00:00.000Z',
            'type': 'split_request',
            'payload': {'v': 1},
          },
        },
      });
      final result = await repo.create(
        payerId: 'u2',
        amountMinor: 125000,
        currency: 'INR',
        note: 'Goa trip',
        tripTitle: 'Goa',
        clientRequestId: 'abc',
      );
      expect(last().method, 'POST');
      expect(last().path, '/split-requests');
      expect(last().data, {
        'payerId': 'u2',
        'amountMinor': 125000,
        'currency': 'INR',
        'note': 'Goa trip',
        'tripTitle': 'Goa',
        'clientRequestId': 'abc',
      });
      expect((last().data as Map).containsKey('requesterUpiId'), isFalse);
      expect(result.request.status, SplitRequestStatus.pending);
      expect(result.message?.type, 'split_request');
    });

    test('sends the UPI id when it is given and leaves blank fields out', () async {
      answer(201, {'success': true, 'data': {'request': requestJson()}});
      await repo.create(
        payerId: 'u2',
        amountMinor: 100,
        currency: 'INR',
        requesterUpiId: 'asha@okbank',
      );
      expect(last().data, {
        'payerId': 'u2',
        'amountMinor': 100,
        'currency': 'INR',
        'requesterUpiId': 'asha@okbank',
      });
    });

    test('shows the server message as it is', () async {
      answer(403, {'success': false, 'message': "This traveler isn't accepting new messages"});
      await expectLater(
        repo.create(payerId: 'u2', amountMinor: 100, currency: 'INR'),
        throwsA(isA<AppException>().having((e) => e.message, 'message', "This traveler isn't accepting new messages")),
      );
    });

    test('a 404 from a server without the route says payment requests are not available yet', () async {
      adapter.handler = (o) async => plainNotFound();
      await expectLater(
        repo.create(payerId: 'u2', amountMinor: 100, currency: 'INR'),
        throwsA(isA<AppException>().having(
          (e) => e.message,
          'message',
          "Payment requests aren't available yet. Try again later.",
        )),
      );
      await expectLater(
        repo.list(),
        throwsA(isA<AppException>().having(
          (e) => e.message,
          'message',
          "Payment requests aren't available yet. Try again later.",
        )),
      );
    });

    test('a 404 with a backend message keeps that message', () async {
      answer(404, {'success': false, 'message': 'That traveler no longer exists'});
      await expectLater(
        repo.create(payerId: 'u2', amountMinor: 100, currency: 'INR'),
        throwsA(isA<AppException>().having((e) => e.message, 'message', 'That traveler no longer exists')),
      );
    });
  });

  group('list', () {
    test('GETs with the filters and parses the requests', () async {
      answer(200, {
        'success': true,
        'data': [requestJson(), requestJson(id: '0123456789abcdef01234568', status: 'confirmed')],
      });
      final list = await repo.list(
        box: 'received',
        status: 'open',
        withUser: 'u1',
        updatedAfter: DateTime.utc(2030, 1, 1, 9),
        limit: 20,
      );
      expect(last().method, 'GET');
      expect(last().path, '/split-requests');
      expect(last().query, {
        'box': 'received',
        'status': 'open',
        'withUser': 'u1',
        'updatedAfter': '2030-01-01T09:00:00.000Z',
        'limit': 20,
      });
      expect(list.map((r) => r.status), [SplitRequestStatus.pending, SplitRequestStatus.confirmed]);
    });

    test('sends no query parameters by default', () async {
      answer(200, {'success': true, 'data': []});
      expect(await repo.list(), isEmpty);
      expect(last().query, isEmpty);
    });
  });

  group('transition and get', () {
    test('POSTs the action to the request path', () async {
      for (final a in SplitRequestAction.values) {
        answer(200, {'success': true, 'data': requestJson(status: 'cancelled')});
        final r = await repo.transition('0123456789abcdef01234567', a);
        expect(last().method, 'POST');
        expect(last().path, '/split-requests/0123456789abcdef01234567/transition');
        expect(last().data, {'action': a.apiName});
        expect(r.status, SplitRequestStatus.cancelled);
      }
      expect(SplitRequestAction.paid.apiName, 'paid');
      expect(SplitRequestAction.decline.apiName, 'decline');
      expect(SplitRequestAction.cancel.apiName, 'cancel');
      expect(SplitRequestAction.confirm.apiName, 'confirm');
    });

    test('a refused transition throws the server message', () async {
      answer(409, {'success': false, 'message': 'This request has already changed.'});
      await expectLater(
        repo.transition('0123456789abcdef01234567', SplitRequestAction.confirm),
        throwsA(isA<AppException>().having((e) => e.message, 'message', 'This request has already changed.')),
      );
    });

    test('get reads one request', () async {
      answer(200, {'success': true, 'data': requestJson(status: 'declined')});
      final r = await repo.get('0123456789abcdef01234567');
      expect(last().path, '/split-requests/0123456789abcdef01234567');
      expect(r.status, SplitRequestStatus.declined);
    });
  });
}

/// A plain-text 404, like Hono's answer for a route that doesn't exist.
ResponseBody plainNotFound() => ResponseBody.fromString('404 Not Found', 404);
