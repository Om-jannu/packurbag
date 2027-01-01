import 'package:dio/dio.dart';

/// What kind of failure an [AppException] is, so screens can react to it
/// (e.g. say "offline" or "the server is waking up") without matching on
/// message text.
enum AppErrorKind {
  /// The request never got an answer: no signal, DNS failure, or the
  /// connection couldn't be opened or the request sent in time.
  offline,

  /// The connection opened but no response came in time. On Render's free
  /// plan that almost always means the server is still waking up.
  serverWaking,

  /// Anything else, including every error the backend answered with.
  other,
}

/// Uniform error surfaced by the data layer, replacing the copy-pasted
/// try/catch-per-screen pattern the app used before.
class AppException implements Exception {
  final String message;
  final AppErrorKind kind;

  const AppException(
    this.message, {
    this.kind = AppErrorKind.other,
    this.statusCode,
    this.fromBackend = false,
  });

  /// The HTTP status of the response, when there was one.
  final int? statusCode;

  /// True when [message] is the backend's own text. A 404 without it means
  /// the route doesn't exist (an older server), not "that item is missing".
  final bool fromBackend;

  bool get isOffline => kind == AppErrorKind.offline;

  /// Prefers the backend's own `{ success: false, message: "..." }` body
  /// (every route in the API replies with one on failure) over a generic
  /// message, so users see e.g. "Incorrect Password or Email" or "Enter a
  /// valid amount" instead of "Something went wrong" for every failure.
  factory AppException.fromDioError(DioException error) {
    final backendMessage = _backendMessage(error.response?.data);
    final status = error.response?.statusCode;
    if (backendMessage != null) {
      return AppException(backendMessage, statusCode: status, fromBackend: true);
    }
    final kind = _kindForType(error.type);
    return AppException(_messageForType(error.type), kind: kind, statusCode: status);
  }

  static String? _backendMessage(Object? data) {
    if (data is Map && data['message'] is String) {
      final message = (data['message'] as String).trim();
      if (message.isNotEmpty) return message;
    }
    return null;
  }

  static AppErrorKind _kindForType(DioExceptionType type) {
    switch (type) {
      case DioExceptionType.connectionError:
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.transformTimeout:
        return AppErrorKind.offline;
      case DioExceptionType.receiveTimeout:
        return AppErrorKind.serverWaking;
      case DioExceptionType.badCertificate:
      case DioExceptionType.cancel:
      case DioExceptionType.badResponse:
      case DioExceptionType.unknown:
        return AppErrorKind.other;
    }
  }

  static String _messageForType(DioExceptionType type) {
    switch (type) {
      case DioExceptionType.connectionError:
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.transformTimeout:
        return 'No internet connection. Please check your network and try again.';
      // Render's proxy answers the connection quickly even while the free
      // instance is asleep, so a missing response is a cold start, not a
      // lost connection. Calling it "No internet" sent people checking
      // their Wi-Fi.
      case DioExceptionType.receiveTimeout:
        return 'The server is taking a while to wake up. Free hosting can '
            'take up to a minute, so please try again.';
      case DioExceptionType.badCertificate:
        return 'Could not establish a secure connection to the server.';
      case DioExceptionType.cancel:
        return 'Request cancelled.';
      case DioExceptionType.badResponse:
      case DioExceptionType.unknown:
        return 'Something went wrong. Please try again.';
    }
  }

  @override
  String toString() => message;
}

/// What to tell the user when a change couldn't be saved. Trips can be
/// viewed offline from the copy on the phone, so a failed edit there has to
/// say plainly that it needs a connection and wasn't kept.
String saveErrorMessage(AppException error) {
  if (error.isOffline) {
    return "You're offline, so this change wasn't saved. Try again when "
        "you're back online.";
  }
  return error.message;
}
