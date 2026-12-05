import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/data/app_exception.dart';
import 'package:packurbag/data/token_storage.dart';

import '../helpers/fake_api.dart';

void main() {
  late FakeAdapter adapter;
  late ApiClient client;
  late int unauthorizedCalls;

  /// /trips answers 401 unless it carries the new access token; /refresh
  /// is answered by [refresh].
  void serve(Future<ResponseBody> Function(RequestOptions o) refresh) {
    adapter.handler = (o) async {
      if (o.path == '/refresh') return refresh(o);
      if (o.headers['Authorization'] == 'Bearer new-access') {
        return json(200, {'success': true, 'data': ['trip']});
      }
      return json(401, {'success': false, 'message': 'Token expired'});
    };
  }

  setUp(() {
    setUpStorage(secure: storedTokens());
    adapter = FakeAdapter((o) async => json(200, {'success': true}));
    client = ApiClient.forTesting(adapter: adapter);
    unauthorizedCalls = 0;
    client.onUnauthorized = () => unauthorizedCalls++;
  });

  Future<(String?, String?)> tokens() async =>
      (await TokenStorage.instance.accessToken, await TokenStorage.instance.refreshToken);

  test('sends the stored access token as a Bearer token', () async {
    await client.get('/trips');
    expect(adapter.requests.single.authorization, 'Bearer old-access');
  });

  test('refreshes on 401, saves the new pair and retries the request', () async {
    serve((o) async => json(200, {
          'success': true,
          'accessToken': 'new-access',
          'refreshToken': 'new-refresh',
        }));

    final response = await client.get('/trips');

    expect(response['data'], ['trip']);
    expect(await tokens(), ('new-access', 'new-refresh'));
    expect(adapter.to('/refresh').single.data, {'refreshToken': 'old-refresh'});
    expect(adapter.to('/trips').map((r) => r.authorization),
        ['Bearer old-access', 'Bearer new-access']);
    expect(unauthorizedCalls, 0);
  });

  for (final status in [401, 400]) {
    test('/refresh $status logs out: onUnauthorized once, tokens cleared', () async {
      serve((o) async => json(status, {'success': false, 'message': 'Invalid refresh token'}));

      await expectLater(client.get('/trips'), throwsA(isA<AppException>()));

      expect(unauthorizedCalls, 1);
      expect(await tokens(), (null, null));
    });
  }

  final unavailable = <String, Future<ResponseBody> Function(RequestOptions)>{
    'a connection error': unreachable,
    'a 500': (o) async => json(500, {'success': false, 'message': 'Server error'}),
  };
  unavailable.forEach((name, refresh) {
    test('/refresh with $name keeps the session and surfaces the error', () async {
      serve(refresh);

      await expectLater(
        client.get('/trips'),
        throwsA(isA<AppException>().having((e) => e.message, 'message', 'Token expired')),
      );

      expect(unauthorizedCalls, 0);
      expect(await tokens(), ('old-access', 'old-refresh'));
    });
  });

  final badBodies = <String, Map<String, Object>>{
    'success:false': {'success': false, 'accessToken': 'new-access', 'refreshToken': 'new-refresh'},
    'missing tokens': {'success': true},
  };
  badBodies.forEach((name, body) {
    test('/refresh 200 with $name is treated as rejected', () async {
      serve((o) async => json(200, body));

      await expectLater(client.get('/trips'), throwsA(isA<AppException>()));

      expect(unauthorizedCalls, 1);
      expect(await tokens(), (null, null));
      expect(adapter.to('/trips'), hasLength(1));
    });
  });

  test('with no refresh token stored, rejects without calling /refresh', () async {
    setUpStorage(secure: {accessTokenKey: 'old-access'});
    serve((o) async => json(200, {'success': true}));

    await expectLater(client.get('/trips'), throwsA(isA<AppException>()));

    expect(adapter.to('/refresh'), isEmpty);
    expect(unauthorizedCalls, 1);
  });

  test('three concurrent 401s share a single /refresh call', () async {
    serve((o) async {
      // Hold the refresh open long enough for all three 401s to arrive.
      await Future<void>.delayed(const Duration(milliseconds: 100));
      return json(200, {
        'success': true,
        'accessToken': 'new-access',
        'refreshToken': 'new-refresh',
      });
    });

    final results = await Future.wait([
      client.get('/trips'),
      client.get('/trips'),
      client.get('/trips'),
    ]);

    expect(results.map((r) => r['data']), everyElement(['trip']));
    expect(adapter.to('/refresh'), hasLength(1));
    expect(adapter.to('/trips'), hasLength(6));
  });

  test('a retried request that is 401 again does not refresh a second time', () async {
    adapter.handler = (o) async {
      if (o.path == '/refresh') {
        return json(200, {
          'success': true,
          'accessToken': 'new-access',
          'refreshToken': 'new-refresh',
        });
      }
      return json(401, {'success': false, 'message': 'Token expired'});
    };

    await expectLater(client.get('/trips'), throwsA(isA<AppException>()));

    expect(adapter.to('/refresh'), hasLength(1));
    expect(adapter.to('/trips'), hasLength(2));
    expect(unauthorizedCalls, 0);
  });

  test('a failed login (400) shows the backend message and never refreshes', () async {
    adapter.handler = (o) async =>
        json(400, {'success': false, 'message': 'Incorrect Password or Email'});

    await expectLater(
      client.post('/login', data: {'userEmail': 'a@b.co', 'password': 'wrong-password'}),
      throwsA(isA<AppException>()
          .having((e) => e.message, 'message', 'Incorrect Password or Email')),
    );

    expect(adapter.to('/refresh'), isEmpty);
    expect(unauthorizedCalls, 0);
  });

  group('saveErrorMessage', () {
    test('an offline failure says the change was not saved', () {
      final message = saveErrorMessage(
        const AppException('No internet connection.', kind: AppErrorKind.offline),
      );
      expect(message, contains("You're offline"));
      expect(message, contains("wasn't saved"));
    });

    test('any other failure keeps its own message', () {
      expect(saveErrorMessage(const AppException('Enter a valid amount')), 'Enter a valid amount');
      expect(
        saveErrorMessage(const AppException('Waking up', kind: AppErrorKind.serverWaking)),
        'Waking up',
      );
    });
  });

  group('AppException.fromDioError', () {
    AppException fromType(DioExceptionType type) => AppException.fromDioError(
          DioException(requestOptions: RequestOptions(path: '/trips'), type: type),
        );

    test('no connection, a connect or send timeout is offline', () {
      for (final type in [
        DioExceptionType.connectionError,
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.transformTimeout,
      ]) {
        final e = fromType(type);
        expect(e.kind, AppErrorKind.offline, reason: '$type');
        expect(e.isOffline, isTrue);
        expect(e.message, contains('No internet'));
      }
    });

    test('a receive timeout is the server waking up, not "No internet"', () {
      final e = fromType(DioExceptionType.receiveTimeout);
      expect(e.kind, AppErrorKind.serverWaking);
      expect(e.isOffline, isFalse);
      expect(e.message, isNot(contains('No internet')));
      expect(e.message, contains('wake up'));
    });

    test('other failures keep kind other', () {
      for (final type in [
        DioExceptionType.badCertificate,
        DioExceptionType.cancel,
        DioExceptionType.badResponse,
        DioExceptionType.unknown,
      ]) {
        expect(fromType(type).kind, AppErrorKind.other, reason: '$type');
      }
    });

    test("the backend's own message still wins", () {
      final options = RequestOptions(path: '/trips');
      final e = AppException.fromDioError(DioException(
        requestOptions: options,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: options,
          statusCode: 400,
          data: {'success': false, 'message': 'Enter a valid amount'},
        ),
      ));
      expect(e.message, 'Enter a valid amount');
      expect(e.kind, AppErrorKind.other);
    });

    test('a plain AppException defaults to kind other', () {
      expect(const AppException('x').kind, AppErrorKind.other);
    });
  });

  group('serverSlow', () {
    late Completer<ResponseBody> pending;

    setUp(() {
      pending = Completer<ResponseBody>();
      adapter.handler = (o) => pending.future;
      client = ApiClient.forTesting(
        adapter: adapter,
        slowAfter: const Duration(milliseconds: 50),
      );
    });

    test('turns on while a request is slow and off when it completes', () async {
      final request = client.get('/trips');
      expect(client.serverSlow.value, isFalse);

      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(client.serverSlow.value, isTrue);

      pending.complete(json(200, {'success': true}));
      await request;
      expect(client.serverSlow.value, isFalse);
    });

    test('stays off for a request that finishes in time', () async {
      pending.complete(json(200, {'success': true}));
      await client.get('/trips');
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(client.serverSlow.value, isFalse);
    });

    test('turns off when a slow request fails', () async {
      final request = client.get('/trips');
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(client.serverSlow.value, isTrue);

      pending.completeError(DioException(
        requestOptions: RequestOptions(path: '/trips'),
        type: DioExceptionType.receiveTimeout,
      ));
      await expectLater(request, throwsA(isA<AppException>()));
      expect(client.serverSlow.value, isFalse);
    });

    test('a mayBeSlow request never turns it on', () async {
      final request = client.post('/ai/chat', data: {'message': 'hi'}, mayBeSlow: true);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(client.serverSlow.value, isFalse);

      pending.complete(json(200, {'success': true}));
      await request;
      expect(client.serverSlow.value, isFalse);
    });
  });

  group('ping', () {
    test('sends GET /ping', () async {
      await client.ping();
      expect(adapter.requests.single.method, 'GET');
      expect(adapter.requests.single.path, '/ping');
    });

    test('swallows errors when the server is unreachable', () async {
      adapter.handler = unreachable;
      await expectLater(client.ping(), completes);
    });
  });
}
