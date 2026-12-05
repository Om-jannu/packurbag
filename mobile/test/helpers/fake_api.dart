import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What a request looked like when it reached the adapter. Copied at that
/// moment, because Dio reuses the same RequestOptions object when
/// ApiClient retries after a refresh.
class FakeRequest {
  FakeRequest(RequestOptions o)
      : method = o.method,
        path = o.path,
        data = o.data,
        query = Map.of(o.queryParameters),
        headers = Map.of(o.headers);

  final String method;
  final String path;
  final Object? data;
  final Map<String, dynamic> query;
  final Map<String, dynamic> headers;

  String? get authorization => headers['Authorization'] as String?;
}

/// Answers every request with [handler] instead of the network, so tests
/// can drive [ApiClient.forTesting] without a server or a mocking package.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);

  Future<ResponseBody> Function(RequestOptions options) handler;
  final requests = <FakeRequest>[];

  /// Requests made to [path], in order.
  List<FakeRequest> to(String path) =>
      requests.where((r) => r.path == path).toList();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(FakeRequest(options));
    return handler(options);
  }

  // ApiClient closes its throwaway refresh Dio, which closes this shared
  // adapter too; there's nothing to release.
  @override
  void close({bool force = false}) {}
}

/// A JSON response with [status].
ResponseBody json(int status, Object body) => ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

/// Behaves like a phone with no signal: no response at all.
Future<ResponseBody> unreachable(RequestOptions o) => throw DioException(
      requestOptions: o,
      type: DioExceptionType.connectionError,
    );

/// In-memory secure storage and SharedPreferences, reset for each test.
void setUpStorage({
  Map<String, String> secure = const {},
  Map<String, Object> prefs = const {},
}) {
  TestWidgetsFlutterBinding.ensureInitialized();
  FlutterSecureStorage.setMockInitialValues(Map.of(secure));
  SharedPreferences.setMockInitialValues(Map.of(prefs));
}

/// Secure-storage keys used by TokenStorage.
const accessTokenKey = 'packurbag_access_token';
const refreshTokenKey = 'packurbag_refresh_token';

Map<String, String> storedTokens({String access = 'old-access', String refresh = 'old-refresh'}) =>
    {accessTokenKey: access, refreshTokenKey: refresh};
