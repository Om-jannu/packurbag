import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/ai_chat_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_api.dart';

void main() {
  const legacyConversations = 'ai_chat_conversations_v2';
  const legacyLastContext = 'ai_chat_last_context_v2';

  test('the first account adopts the v1.1.0 history and the global keys go', () async {
    setUpStorage(prefs: {legacyConversations: '{"__general__":[]}', legacyLastContext: 'trip1'});
    final prefs = await SharedPreferences.getInstance();

    await adoptLegacyAiChatHistory(prefs, 'u1');

    expect(prefs.getString(aiChatConversationsKey('u1')), '{"__general__":[]}');
    expect(prefs.getString(aiChatLastContextKey('u1')), 'trip1');
    expect(prefs.containsKey(legacyConversations), isFalse);
    expect(prefs.containsKey(legacyLastContext), isFalse);

    await adoptLegacyAiChatHistory(prefs, 'u2');
    expect(prefs.containsKey(aiChatConversationsKey('u2')), isFalse);
    expect(prefs.containsKey(aiChatLastContextKey('u2')), isFalse);
  });

  test("an account's own history wins over the v1.1.0 one, which is dropped", () async {
    setUpStorage(prefs: {
      legacyConversations: '{"old":[]}',
      legacyLastContext: 'old',
      aiChatConversationsKey('u1'): '{"mine":[]}',
      aiChatLastContextKey('u1'): 'mine',
    });
    final prefs = await SharedPreferences.getInstance();

    await adoptLegacyAiChatHistory(prefs, 'u1');

    expect(prefs.getString(aiChatConversationsKey('u1')), '{"mine":[]}');
    expect(prefs.getString(aiChatLastContextKey('u1')), 'mine');
    expect(prefs.containsKey(legacyConversations), isFalse);
    expect(prefs.containsKey(legacyLastContext), isFalse);
  });

  test("deleting one account's history leaves other accounts' alone", () async {
    setUpStorage(prefs: {
      aiChatConversationsKey('u1'): '{}',
      aiChatLastContextKey('u1'): '__general__',
      aiChatConversationsKey('u2'): '{}',
      aiChatLastContextKey('u2'): '__general__',
    });

    await deleteAiChatHistory('u1');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(aiChatConversationsKey('u1')), isFalse);
    expect(prefs.containsKey(aiChatLastContextKey('u1')), isFalse);
    expect(prefs.getString(aiChatConversationsKey('u2')), '{}');
    expect(prefs.getString(aiChatLastContextKey('u2')), '__general__');
  });

  test('capAiChatMessages keeps the newest messages and leaves short lists alone', () {
    final short = List.generate(5, (i) => i);
    expect(identical(capAiChatMessages(short), short), isTrue);
    final long = List.generate(aiChatMaxMessagesPerConversation + 30, (i) => i);
    final capped = capAiChatMessages(long);
    expect(capped.length, aiChatMaxMessagesPerConversation);
    expect(capped.first, 30);
    expect(capped.last, long.last);
  });
}
