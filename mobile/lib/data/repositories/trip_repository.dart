import '../app_exception.dart';
import '../api_client.dart';
import '../../models/trip.dart';
import '../../utils.dart';

class TripRepository {
  TripRepository(this._client);

  final ApiClient _client;

  Future<List<Trip>> fetchTrips(String userId) async {
    final response = await _client.get('/trips');
    final data = response['data'];
    if (data is! List) return [];
    return data.map((json) => Trip.fromJson(json as Map<String, dynamic>)).toList();
  }

  /// Returns the new trip's id, or null if the server didn't send one.
  Future<String?> addTrip({
    required String userId,
    required String title,
    required String destination,
    required DateTime startDate,
    required DateTime endDate,
    String coverColor = 'FF6B4A',
    double? budgetAmount,
    String budgetCurrency = 'INR',
  }) async {
    final response = await _client.post('/trips', data: {
      'title': title,
      'destination': destination,
      'startDate': toStoredDate(startDate).toIso8601String(),
      'endDate': toStoredDate(endDate).toIso8601String(),
      'coverColor': coverColor,
      'budgetAmount': budgetAmount,
      'budgetCurrency': budgetCurrency,
    });
    if (response['success'] == false) {
      throw AppException(response['message'] as String? ?? 'Error adding trip');
    }
    final data = response['data'];
    final id = data is Map ? data['_id'] : null;
    return id is String && id.isNotEmpty ? id : null;
  }

  Future<void> updateTrip({
    required String userId,
    required String tripId,
    required String title,
    required String destination,
    required DateTime startDate,
    required DateTime endDate,
    String coverColor = 'FF6B4A',
    double? budgetAmount,
    String budgetCurrency = 'INR',
  }) async {
    final response = await _client.put('/trips/$tripId', data: {
      'title': title,
      'destination': destination,
      'startDate': toStoredDate(startDate).toIso8601String(),
      'endDate': toStoredDate(endDate).toIso8601String(),
      'coverColor': coverColor,
      'budgetAmount': budgetAmount,
      'budgetCurrency': budgetCurrency,
    });
    if (response['success'] == false) {
      throw AppException(response['message'] as String? ?? 'Error updating trip');
    }
  }

  Future<void> deleteTrip({required String userId, required String tripId}) async {
    final response = await _client.delete('/trips/$tripId');
    if (response['success'] == false) {
      throw AppException(response['message'] as String? ?? 'Error deleting trip');
    }
  }
}
