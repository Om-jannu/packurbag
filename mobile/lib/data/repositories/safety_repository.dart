import '../../models/blocked_traveler.dart';
import '../api_client.dart';
import '../app_exception.dart';

/// Why a traveler is being reported. The names match the server's
/// REPORT_REASONS (server/src/models/reportSchema.ts).
enum ReportReason {
  spam('Spam'),
  harassment('Harassment or bullying'),
  inappropriate('Inappropriate content'),
  scam('Scam or fraud'),
  other('Something else');

  const ReportReason(this.label);

  final String label;
}

/// Blocking and reporting other travelers. See server/src/routes/users.routes.ts
/// (/users/blocks) and reports.routes.ts.
class SafetyRepository {
  SafetyRepository(this._client);

  final ApiClient _client;

  Future<List<BlockedTraveler>> fetchBlockedTravelers() async {
    final response = await _client.get('/users/blocks');
    final data = response['data'];
    if (response['success'] != true || data is! List) {
      throw AppException(response['message'] as String? ?? 'Couldn\'t load blocked travelers');
    }
    return data.map((json) => BlockedTraveler.fromJson(json as Map<String, dynamic>)).toList();
  }

  Future<void> block(String userId) async {
    final response = await _client.post('/users/blocks', data: {'userId': userId});
    if (response['success'] != true) {
      throw AppException(response['message'] as String? ?? 'Couldn\'t block this traveler');
    }
  }

  Future<void> unblock(String userId) async {
    final response = await _client.delete('/users/blocks/$userId');
    if (response['success'] != true) {
      throw AppException(response['message'] as String? ?? 'Couldn\'t unblock this traveler');
    }
  }

  /// The server keeps a copy of the last 20 messages with the report, for a
  /// person to review. Nothing happens to the reported traveler automatically.
  Future<void> report({
    required String userId,
    required ReportReason reason,
    String note = '',
  }) async {
    final response = await _client.post('/reports', data: {
      'reportedUserId': userId,
      'reason': reason.name,
      'note': note,
    });
    if (response['success'] != true) {
      throw AppException(response['message'] as String? ?? 'Couldn\'t send the report');
    }
  }
}
