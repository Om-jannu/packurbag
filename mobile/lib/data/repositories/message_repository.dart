import '../../models/traveler_message.dart';
import '../api_client.dart';
import '../app_exception.dart';

class MessageRepository {
  MessageRepository(this._client);

  final ApiClient _client;

  /// With [after], only messages newer than it come back (oldest first), so
  /// a chat poll usually downloads an empty list instead of the whole
  /// conversation.
  Future<List<TravelerMessage>> fetchConversation({
    required String userId,
    required String otherUserId,
    DateTime? after,
  }) async {
    final response = await _client.get(
      '/messages/$otherUserId',
      query: after == null ? null : {'after': after.toUtc().toIso8601String()},
    );
    final data = response['data'];
    if (data is! List) return [];
    return data
        .map((json) => TravelerMessage.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  /// Returns the message the server stored, so the chat can show it without
  /// downloading the conversation again. Null if the response has no data.
  Future<TravelerMessage?> sendMessage({
    required String senderId,
    required String receiverId,
    required String text,
    String? type,
    Map<String, dynamic>? payload,
  }) async {
    // senderId is intentionally not sent — the backend derives it from the
    // authenticated token, never from a client-supplied value.
    final response = await _client.post('/messages', data: {
      'receiverId': receiverId,
      'text': text,
      'type': ?type,
      'payload': ?payload,
    });
    if (response['success'] == false) {
      throw AppException(response['message'] as String? ?? 'Error sending message');
    }
    final data = response['data'];
    return data is Map<String, dynamic> ? TravelerMessage.fromJson(data) : null;
  }
}
