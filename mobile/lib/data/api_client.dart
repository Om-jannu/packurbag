import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import 'app_exception.dart';
import 'token_storage.dart';

/// Backend base URL. Override at build/run time with
/// `--dart-define=API_BASE_URL=https://your-server` (e.g. an ngrok URL when
/// running on a physical device against a local backend), or with
/// `--dart-define-from-file=config.json` (see config.json.example) once
/// there are enough build-time values that individual flags get unwieldy —
/// CI uses the latter.
const _defaultBaseUrl = 'http://localhost:5000';
const apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: _defaultBaseUrl,
);

/// Thin wrapper around [Dio] shared by every repository. Centralizes base
/// URL, timeouts, error mapping, and the access/refresh token lifecycle
/// instead of each screen hand-rolling `http.get`/`jsonDecode`/try-catch.
class ApiClient {
  ApiClient._internal({
    HttpClientAdapter? adapter,
    Duration slowAfter = const Duration(seconds: 4),
  })  : _adapter = adapter,
        _slowAfter = slowAfter,
        dio = Dio(_baseOptions()) {
    if (adapter != null) dio.httpClientAdapter = adapter;
    dio.interceptors.add(
      InterceptorsWrapper(onRequest: _onRequest, onError: _onError),
    );
  }

  static final ApiClient instance = ApiClient._internal();

  /// Lets tests answer requests with a fake [HttpClientAdapter] instead of
  /// the network. Production never passes one, so the app always uses
  /// Dio's default adapter.
  @visibleForTesting
  factory ApiClient.forTesting({
    required HttpClientAdapter adapter,
    Duration slowAfter = const Duration(seconds: 4),
  }) =>
      ApiClient._internal(adapter: adapter, slowAfter: slowAfter);

  /// The free Render instance spins down when idle and takes 30-60s to wake
  /// up. Render's proxy accepts the connection quickly, but the first
  /// response can take that long, so [BaseOptions.receiveTimeout] has to
  /// cover a cold start or the first request after idle would always fail.
  static BaseOptions _baseOptions() => BaseOptions(
        baseUrl: apiBaseUrl,
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 75),
      );

  final Dio dio;

  /// Only set by [ApiClient.forTesting]; null in the app.
  final HttpClientAdapter? _adapter;

  /// Called when the refresh token itself is invalid, expired, or revoked —
  /// there's no way back into this session short of logging in again.
  void Function()? onUnauthorized;

  Completer<_RefreshResult>? _refreshCompleter;

  /// True while at least one request has been waiting longer than
  /// [_slowAfter]. The free Render instance sleeps after 15 minutes idle and
  /// takes 30-60 s to wake, so a long wait usually means a cold start; the
  /// UI shows a "waking up" banner instead of an unexplained spinner.
  ///
  /// Known limit: the timer also runs while the connection is being set up,
  /// and Dio doesn't say when that has finished for a GET. On Wi-Fi with no
  /// internet the connect can hang for the whole 20 s connect timeout, so
  /// the banner shows before the "No internet" error. That's rare, so it's
  /// accepted and left for testing on a real phone.
  ValueListenable<bool> get serverSlow => _serverSlow;
  final ValueNotifier<bool> _serverSlow = ValueNotifier(false);
  final Duration _slowAfter;
  int _slowCount = 0;

  Future<void> _onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token = await TokenStorage.instance.accessToken;
    if (token != null) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  Future<void> _onError(DioException error, ErrorInterceptorHandler handler) async {
    final isUnauthorized = error.response?.statusCode == 401;
    final alreadyRetried = error.requestOptions.extra['retried'] == true;

    if (isUnauthorized && !alreadyRetried) {
      switch (await _refreshTokens()) {
        case _RefreshResult.refreshed:
          try {
            final retryOptions = error.requestOptions..extra['retried'] = true;
            final response = await dio.fetch(retryOptions);
            return handler.resolve(response);
          } catch (_) {
            // Fall through and surface the original error.
          }
        case _RefreshResult.rejected:
          onUnauthorized?.call();
        case _RefreshResult.unavailable:
          // Couldn't reach the server (offline, timeout, 5xx). The session
          // may still be valid, so keep it and just surface this error.
          break;
      }
    }
    handler.next(error);
  }

  /// Refreshes the access/refresh token pair. Concurrent callers (several
  /// requests failing with 401 at once) all await the same in-flight
  /// refresh instead of racing to hit `/refresh` independently.
  ///
  /// Tokens are only cleared when the server actually rejects the refresh
  /// token. A network failure, timeout or server error leaves them in place,
  /// so losing signal (common while traveling) doesn't log the user out.
  Future<_RefreshResult> _refreshTokens() async {
    final inFlight = _refreshCompleter;
    if (inFlight != null) return inFlight.future;

    final completer = Completer<_RefreshResult>();
    _refreshCompleter = completer;
    try {
      final result = await _performRefresh();
      if (result == _RefreshResult.rejected) {
        await TokenStorage.instance.clear();
      }
      completer.complete(result);
      return result;
    } finally {
      _refreshCompleter = null;
    }
  }

  Future<_RefreshResult> _performRefresh() async {
    try {
      final refreshToken = await TokenStorage.instance.refreshToken;
      if (refreshToken == null) return _RefreshResult.rejected;

      // A bare Dio instance — this must never go through our own
      // interceptors, or a failed refresh would recurse into itself.
      final refreshDio = Dio(_baseOptions());
      final adapter = _adapter;
      if (adapter != null) refreshDio.httpClientAdapter = adapter;
      try {
        final response = await refreshDio.post<Map<String, dynamic>>(
          '/refresh',
          data: {'refreshToken': refreshToken},
        );
        final body = response.data;
        final accessToken = body?['accessToken'];
        final newRefreshToken = body?['refreshToken'];
        if (body?['success'] == true &&
            accessToken is String &&
            newRefreshToken is String) {
          await TokenStorage.instance.saveTokens(
            accessToken: accessToken,
            refreshToken: newRefreshToken,
          );
          return _RefreshResult.refreshed;
        }
        return _RefreshResult.rejected;
      } finally {
        refreshDio.close();
      }
    } on DioException catch (error) {
      // 400 (missing token) and 401 (invalid, expired, revoked or reused)
      // mean this session is over. Anything else, including no response at
      // all, is treated as temporary.
      final status = error.response?.statusCode;
      if (status == 400 || status == 401) return _RefreshResult.rejected;
      return _RefreshResult.unavailable;
    } catch (_) {
      // e.g. secure storage failing to read or write.
      return _RefreshResult.unavailable;
    }
  }

  /// [mayBeSlow] marks requests that are slow even when the server is
  /// awake (AI replies, translations), so they don't trigger the
  /// "waking up" banner.
  Future<Map<String, dynamic>> get(String path,
      {Map<String, dynamic>? query, bool mayBeSlow = false}) {
    return _request(() => dio.get(path, queryParameters: query),
        mayBeSlow: mayBeSlow);
  }

  Future<Map<String, dynamic>> post(String path,
      {Object? data, bool mayBeSlow = false}) {
    return _request(() => dio.post(path, data: data), mayBeSlow: mayBeSlow);
  }

  Future<Map<String, dynamic>> put(String path,
      {Object? data, bool mayBeSlow = false}) {
    return _request(() => dio.put(path, data: data), mayBeSlow: mayBeSlow);
  }

  Future<Map<String, dynamic>> delete(String path,
      {Object? data, bool mayBeSlow = false}) {
    return _request(() => dio.delete(path, data: data), mayBeSlow: mayBeSlow);
  }

  /// Wakes the server without waiting for it. Called at app start so the
  /// free Render instance is already starting while the splash and the
  /// session restore run. Errors don't matter: the real requests that
  /// follow report their own.
  Future<void> ping() async {
    try {
      await _request(() => dio.get('/ping'));
    } catch (_) {
      // Nothing waits on the ping, so there is no one to tell.
    }
  }

  Future<Map<String, dynamic>> _request(
    Future<Response> Function() send, {
    bool mayBeSlow = false,
  }) async {
    var countedSlow = false;
    final slowTimer = mayBeSlow
        ? null
        : Timer(_slowAfter, () {
            countedSlow = true;
            _slowCount++;
            _serverSlow.value = _slowCount > 0;
          });
    try {
      final response = await send();
      final data = response.data;
      if (data is Map<String, dynamic>) return data;
      if (data is List) return {'success': true, 'data': data};
      return {'success': true, 'data': data};
    } on DioException catch (error) {
      throw AppException.fromDioError(error);
    } finally {
      slowTimer?.cancel();
      if (countedSlow) {
        _slowCount--;
        _serverSlow.value = _slowCount > 0;
      }
    }
  }
}

enum _RefreshResult {
  /// New tokens were saved; the failed request can be retried.
  refreshed,

  /// The server rejected the refresh token; the user must log in again.
  rejected,

  /// The server couldn't be reached or failed; keep the current session.
  unavailable,
}
