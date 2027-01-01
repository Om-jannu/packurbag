import 'package:shared_preferences/shared_preferences.dart';

/// AI chat history is stored per account, so a second account signing in on
/// the same phone can't read the first one's conversations.
String aiChatConversationsKey(String userId) => 'ai_chat_conversations_v2_$userId';
String aiChatLastContextKey(String userId) => 'ai_chat_last_context_v2_$userId';

// v1.1.0 stored one history for the whole phone under these keys.
const _legacyConversationsKey = 'ai_chat_conversations_v2';
const _legacyLastContextKey = 'ai_chat_last_context_v2';

/// Moves the phone-wide history from v1.1.0 to [userId], once. The old keys
/// belonged to whoever used the phone, and on a single-account phone that is
/// this user, so their history survives the upgrade. If this user already has
/// their own history the old one is dropped rather than merged. The old keys
/// are removed either way, so no other account can pick them up later.
Future<void> adoptLegacyAiChatHistory(SharedPreferences prefs, String userId) async {
  final legacyConversations = prefs.getString(_legacyConversationsKey);
  final legacyLastContext = prefs.getString(_legacyLastContextKey);
  if (legacyConversations == null && legacyLastContext == null) return;
  if (!prefs.containsKey(aiChatConversationsKey(userId))) {
    if (legacyConversations != null) {
      await prefs.setString(aiChatConversationsKey(userId), legacyConversations);
    }
    if (legacyLastContext != null) {
      await prefs.setString(aiChatLastContextKey(userId), legacyLastContext);
    }
  }
  await prefs.remove(_legacyConversationsKey);
  await prefs.remove(_legacyLastContextKey);
}

/// Removes [userId]'s AI chat history from this phone; used when the account
/// is deleted.
Future<void> deleteAiChatHistory(String userId) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove(aiChatConversationsKey(userId));
  await prefs.remove(aiChatLastContextKey(userId));
}

/// Most messages kept per conversation on the phone. SharedPreferences
/// rewrites the whole file on every change, so an unbounded history makes each
/// save slower. The server only ever receives the last 20 as context.
const aiChatMaxMessagesPerConversation = 100;

/// Returns [messages] limited to the newest [aiChatMaxMessagesPerConversation].
List<T> capAiChatMessages<T>(List<T> messages) {
  if (messages.length <= aiChatMaxMessagesPerConversation) return messages;
  return messages.sublist(messages.length - aiChatMaxMessagesPerConversation);
}
