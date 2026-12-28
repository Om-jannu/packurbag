import '../app_exception.dart';
import '../api_client.dart';
import '../../utils.dart';

/// Itinerary items are nested inside a [Trip], fetched via [TripRepository].
/// This repository only handles mutations, each followed by re-fetching the
/// owning trip.
class ItineraryRepository {
  ItineraryRepository(this._client);

  final ApiClient _client;

  String _base(String userId, String tripId) => '/trips/$tripId/itinerary';

  Future<void> addItem({
    required String userId,
    required String tripId,
    required String text,
    required DateTime date,
    int priority = 0,
    String location = '',
  }) async {
    final response = await _client.post(_base(userId, tripId), data: {
      'text': text,
      'date': toStoredDate(date).toIso8601String(),
      'priority': priority,
      'location': location,
    });
    if (response['success'] == false) {
      throw AppException(response['message'] as String? ?? 'Error adding itinerary item');
    }
  }

  /// Adds several activities, 50 per request (the server's limit). The
  /// server rejects a whole request that would not fit, so a failure part way
  /// leaves the earlier requests' items added.
  Future<void> addItems({
    required String userId,
    required String tripId,
    required List<({String text, DateTime date, int priority, String location})> items,
  }) async {
    const chunkSize = 50;
    for (var i = 0; i < items.length; i += chunkSize) {
      final chunk = items.sublist(i, i + chunkSize > items.length ? items.length : i + chunkSize);
      final response = await _client.post(_base(userId, tripId), data: [
        for (final item in chunk)
          {
            'text': item.text,
            'date': toStoredDate(item.date).toIso8601String(),
            'priority': item.priority,
            'location': item.location,
          },
      ]);
      if (response['success'] == false) {
        throw AppException(response['message'] as String? ?? 'Error adding itinerary items');
      }
    }
  }

  Future<void> updateItem({
    required String userId,
    required String tripId,
    required String itemId,
    required String text,
    required DateTime date,
    required int priority,
    required String location,
  }) async {
    final response = await _client.put('${_base(userId, tripId)}/$itemId', data: {
      'text': text,
      'date': toStoredDate(date).toIso8601String(),
      'priority': priority,
      'location': location,
    });
    if (response['success'] == false) {
      throw AppException(response['message'] as String? ?? 'Error updating itinerary item');
    }
  }

  Future<void> deleteItem({
    required String userId,
    required String tripId,
    required String itemId,
  }) async {
    final response = await _client.delete('${_base(userId, tripId)}/$itemId');
    if (response['success'] == false) {
      throw AppException(response['message'] as String? ?? 'Error deleting itinerary item');
    }
  }

  Future<void> setCompleted({
    required String userId,
    required String tripId,
    required String itemId,
    required bool completed,
  }) async {
    final response = await _client
        .put('${_base(userId, tripId)}/$itemId/completedStatus', data: {
      'completed': completed,
    });
    if (response['success'] == false) {
      throw AppException(response['message'] as String? ?? 'Error updating itinerary item');
    }
  }
}
