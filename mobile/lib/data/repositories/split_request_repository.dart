import '../api_client.dart';
import '../app_exception.dart';
import '../../models/split_request.dart';
import '../../models/traveler_message.dart';

/// Payment requests between two Packurbag users, stored on the server. The
/// server decides who may do what; this only sends the intended fields.
class SplitRequestRepository {
  SplitRequestRepository(this._client);

  final ApiClient _client;

  static const _notAvailable = "Payment requests aren't available yet. Try again later.";

  /// A 404 with no backend message means the server doesn't have the route
  /// yet (the server deploys before the app, but be safe).
  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on AppException catch (error) {
      if (error.statusCode == 404 && !error.fromBackend) {
        throw const AppException(_notAvailable);
      }
      rethrow;
    }
  }

  /// Creates the request and its chat card in one call. [requesterUpiId] is
  /// only sent when the requester chose to include it.
  Future<({SplitRequest request, TravelerMessage? message})> create({
    required String payerId,
    required int amountMinor,
    required String currency,
    String note = '',
    String tripTitle = '',
    String? requesterUpiId,
    String? clientRequestId,
  }) {
    return _guard(() async {
      final response = await _client.post('/split-requests', data: {
        'payerId': payerId,
        'amountMinor': amountMinor,
        'currency': currency,
        if (note.isNotEmpty) 'note': note,
        if (tripTitle.isNotEmpty) 'tripTitle': tripTitle,
        'requesterUpiId': ?requesterUpiId,
        'clientRequestId': ?clientRequestId,
      });
      final data = _dataMap(response, 'Error sending the request');
      final request = data['request'];
      if (request is! Map<String, dynamic>) {
        throw const AppException('Error sending the request');
      }
      final message = data['message'];
      return (
        request: SplitRequest.fromJson(request),
        message: message is Map<String, dynamic> ? TravelerMessage.fromJson(message) : null,
      );
    });
  }

  /// [box] is 'sent' or 'received' (both when null); [status] is 'open',
  /// 'closed' or a comma list of statuses.
  Future<List<SplitRequest>> list({
    String? box,
    String? status,
    String? withUser,
    DateTime? updatedAfter,
    int? limit,
  }) {
    return _guard(() async {
      final response = await _client.get('/split-requests', query: {
        'box': ?box,
        'status': ?status,
        'withUser': ?withUser,
        if (updatedAfter != null) 'updatedAfter': updatedAfter.toUtc().toIso8601String(),
        'limit': ?limit,
      });
      final data = response['data'];
      if (data is! List) return const <SplitRequest>[];
      return [
        for (final json in data)
          if (json is Map<String, dynamic>) SplitRequest.fromJson(json),
      ];
    });
  }

  Future<SplitRequest> get(String id) {
    return _guard(() async {
      final response = await _client.get('/split-requests/$id');
      return SplitRequest.fromJson(_dataMap(response, 'Error fetching request'));
    });
  }

  Future<SplitRequest> transition(String id, SplitRequestAction action) {
    return _guard(() async {
      final response =
          await _client.post('/split-requests/$id/transition', data: {'action': action.apiName});
      return SplitRequest.fromJson(_dataMap(response, 'Error updating the request'));
    });
  }

  Map<String, dynamic> _dataMap(Map<String, dynamic> response, String fallback) {
    if (response['success'] == false) {
      throw AppException(response['message'] as String? ?? fallback);
    }
    final data = response['data'];
    if (data is! Map<String, dynamic>) throw AppException(fallback);
    return data;
  }
}
