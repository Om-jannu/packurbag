import 'package:dio/dio.dart';
import 'api_client.dart';
import 'update_checker.dart';

/// True when [installed] is older than [minimum]. Anything that cannot be
/// read as a version, on either side, counts as not below, so bad data never
/// locks anyone out.
bool isBelowMinimum(String? installed, String? minimum) {
  if (minimum == null) return false;
  final a = parseVersion(installed);
  final b = parseVersion(minimum);
  if (a == null || b == null) return false;
  return isNewerVersion(minimum, installed);
}

class AppConfigAnswer {
  const AppConfigAnswer(this.minVersion);
  final String? minVersion;
}

/// Asks our server for the oldest app version still allowed (`GET
/// /app-config`). Uses its own bare [Dio]: no tokens, no refresh handling and
/// no "server waking" banner, so it can never sign anyone out or slow the
/// app's first screen. The request carries no account data.
class AppConfigRepository {
  AppConfigRepository({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: apiBaseUrl,
              connectTimeout: const Duration(seconds: 8),
              sendTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 8),
              headers: const {'Accept': 'application/json'},
            ));

  final Dio _dio;

  /// The minimum version, or null for "no minimum". Also null on any error
  /// (offline, timeout, server asleep, bad answer): the app fails open.
  Future<String?> fetchMinVersion() async => (await fetch())?.minVersion;

  /// A good answer (whose [AppConfigAnswer.minVersion] may be null for "no
  /// minimum"), or null when the server could not be read.
  Future<AppConfigAnswer?> fetch() async {
    try {
      final response = await _dio.get<Object?>('/app-config');
      final body = response.data;
      if (response.statusCode != 200 || body is! Map) return null;
      final data = body['data'];
      if (data is! Map) return null;
      final value = data['minAppVersion'];
      if (value == null) return const AppConfigAnswer(null);
      if (value is! String) return null;
      // Only a plain three-part version counts; anything else is ignored.
      if (!RegExp(r'^\d{1,4}\.\d{1,4}\.\d{1,4}$').hasMatch(value)) return null;
      return AppConfigAnswer(value);
    } catch (_) {
      return null;
    }
  }
}
