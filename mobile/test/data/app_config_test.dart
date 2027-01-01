import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/app_config.dart';

import '../helpers/fake_api.dart';

void main() {
  group('isBelowMinimum', () {
    test('lower is below, equal and higher are not', () {
      expect(isBelowMinimum('1.3.0', '1.4.0'), isTrue);
      expect(isBelowMinimum('1.4.0', '1.4.0'), isFalse);
      expect(isBelowMinimum('1.5.0', '1.4.0'), isFalse);
      expect(isBelowMinimum('1.9.0', '1.10.0'), isTrue);
    });

    test('short versions compare as padded', () {
      expect(isBelowMinimum('1.5', '1.5.0'), isFalse);
      expect(isBelowMinimum('1.5', '1.5.1'), isTrue);
    });

    test('garbage and null fail open', () {
      expect(isBelowMinimum('1.3.0', null), isFalse);
      expect(isBelowMinimum('1.3.0', 'abc'), isFalse);
      expect(isBelowMinimum('abc', '1.4.0'), isFalse);
      expect(isBelowMinimum(null, '1.4.0'), isFalse);
      expect(isBelowMinimum('', ''), isFalse);
    });
  });

  group('AppConfigRepository', () {
    AppConfigRepository repo(Future<ResponseBody> Function(RequestOptions) handler) {
      return AppConfigRepository(dio: Dio()..httpClientAdapter = FakeAdapter(handler));
    }

    test('reads the minimum version', () async {
      final r = repo((o) async => json(200, {
            'success': true,
            'data': {'minAppVersion': '1.4.0'},
          }));
      expect(await r.fetchMinVersion(), '1.4.0');
    });

    test('null minimum is a good answer with no minimum', () async {
      final r = repo((o) async => json(200, {
            'success': true,
            'data': {'minAppVersion': null},
          }));
      final answer = await r.fetch();
      expect(answer, isNotNull);
      expect(answer!.minVersion, isNull);
    });

    test('returns null on timeout, 500, bad JSON and bad values', () async {
      expect(await repo(unreachable).fetchMinVersion(), isNull);
      expect(await repo((o) async => json(500, {'success': false})).fetchMinVersion(), isNull);
      expect(
        await repo((o) async => ResponseBody.fromString('not json', 200)).fetch(),
        isNull,
      );
      expect(await repo((o) async => json(200, ['x'])).fetch(), isNull);
      expect(
        await repo((o) async => json(200, {
              'data': {'minAppVersion': '1.4.0; drop'},
            })).fetch(),
        isNull,
      );
      expect(
        await repo((o) async => json(200, {
              'data': {'minAppVersion': 5},
            })).fetch(),
        isNull,
      );
    });

    test('asks /app-config without credentials', () async {
      final adapter = FakeAdapter((o) async => json(200, {
            'data': {'minAppVersion': null},
          }));
      await AppConfigRepository(dio: Dio()..httpClientAdapter = adapter).fetch();
      expect(adapter.requests.single.path, '/app-config');
      expect(adapter.requests.single.authorization, isNull);
    });
  });
}
