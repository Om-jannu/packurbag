import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/models/nearby_traveler.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/screens/traveler_chat_screen.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/widgets/chat_bubble_tile.dart';
import 'package:packurbag/widgets/split_request_card_bubble.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_notifications.dart';
import '../helpers/split_request_fixtures.dart';

const _id = '0123456789abcdef01234567';

Map<String, Object?> _message(int i, String text, {String? type, Object? payload}) => {
      '_id': 'm$i',
      'conversationId': 'u1_u2',
      'senderId': 'u2',
      'receiverId': 'u1',
      'text': text,
      'createdAt': DateTime.utc(2026, 3, 1, 10).add(Duration(minutes: i)).toIso8601String(),
      'type': ?type,
      'payload': ?payload,
    };

Map<String, Object> _card() => {'v': 1, 'requestId': _id, 'amountMinor': 125000, 'currency': 'INR', 'note': 'Dinner'};

Future<void> settle(WidgetTester tester, {int rounds = 20}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await tester.pump(const Duration(milliseconds: 10));
  }
}

void main() {
  late FakeAdapter adapter;

  /// Opens the chat as u1 (the payer in [requestJson] with requester u2).
  Future<void> openChat(
    WidgetTester tester,
    List<Map<String, Object?>> messages, {
    String status = 'pending',
    List<Map<String, Object?>>? requests,
  }) async {
    setUpStorage(
      secure: storedTokens(),
      prefs: {
        'session_user': jsonEncode({'_id': 'u1', 'username': 'asha', 'userEmail': 'asha@example.com'}),
      },
    );
    var servedMessages = false;
    adapter = FakeAdapter((o) async {
      if (o.path == '/split-requests') {
        return json(200, {
          'success': true,
          'data': requests ??
              [
                requestJson(id: _id, requesterId: 'u2', payerId: 'u1', requesterName: 'bob', payerName: 'asha', status: status),
              ],
        });
      }
      if (o.path.startsWith('/split-requests/')) {
        return json(404, {'success': false, 'message': 'Request not found'});
      }
      if (o.path.startsWith('/messages/')) {
        if (!servedMessages) {
          servedMessages = true;
          return json(200, {'success': true, 'data': messages});
        }
        return json(200, {'success': true, 'data': []});
      }
      return json(200, {'success': true});
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(ApiClient.forTesting(adapter: adapter)),
          notificationServiceProvider.overrideWithValue(RecordingNotifications()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const TravelerChatScreen(
            traveler: NearbyTraveler(userId: 'u2', username: 'bob', distanceKm: 1),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> closeChat(WidgetTester tester) => tester.pumpWidget(const SizedBox());

  testWidgets('a split_request message shows as a live card with the payer actions', (tester) async {
    await openChat(tester, [_message(1, 'bob asked you for INR 1,250.00', type: 'split_request', payload: _card())]);
    expect(find.byType(SplitRequestCardBubble), findsOneWidget);
    expect(find.text('bob asked you for INR 1,250.00'), findsNothing);
    expect(find.text('INR 1,250.00'), findsOneWidget);
    expect(find.text('Waiting for you'), findsOneWidget);
    expect(find.byKey(const Key('requestIPaid')), findsOneWidget);
    expect(find.byKey(const Key('requestDecline')), findsOneWidget);
    expect(find.byKey(const Key('requestPayWithUpi')), findsNothing);
    final gets = adapter.to('/split-requests');
    expect(gets, hasLength(1));
    expect(gets.single.query['withUser'], 'u2');
    await closeChat(tester);
  });

  testWidgets('a broken card payload or an unknown type shows the text (the old-client view)', (tester) async {
    await openChat(tester, [
      _message(1, 'text of a broken card', type: 'split_request', payload: {'v': 9}),
      _message(2, 'card without payload', type: 'split_request'),
      _message(3, 'text of a future type', type: 'poll', payload: {'a': 1}),
      _message(4, 'an ordinary message'),
    ]);
    expect(find.byType(SplitRequestCardBubble), findsNothing);
    expect(find.text('text of a broken card'), findsOneWidget);
    expect(find.text('card without payload'), findsOneWidget);
    expect(find.text('text of a future type'), findsOneWidget);
    expect(find.text('an ordinary message'), findsOneWidget);
    expect(find.byType(ChatBubbleTile), findsNWidgets(4));
    // No cards, so no request for requests.
    expect(adapter.to('/split-requests'), isEmpty);
    await closeChat(tester);
  });

  testWidgets('an open card is refreshed on every poll, with the cursor', (tester) async {
    await openChat(tester, [_message(1, 'text', type: 'split_request', payload: _card())]);
    expect(adapter.to('/split-requests'), hasLength(1));
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    expect(adapter.to('/split-requests').length, greaterThan(1));
    expect(adapter.to('/split-requests').last.query['updatedAfter'], isNotNull);
    await closeChat(tester);
  });

  testWidgets('a settled card costs no extra requests on later polls', (tester) async {
    await openChat(tester, [_message(1, 'text', type: 'split_request', payload: _card())], status: 'confirmed');
    expect(find.text('Confirmed by bob'), findsOneWidget);
    expect(find.byKey(const Key('requestIPaid')), findsNothing);
    expect(adapter.to('/split-requests'), hasLength(1));
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    await tester.pump(const Duration(seconds: 10));
    await settle(tester);
    expect(adapter.to('/split-requests'), hasLength(1));
    await closeChat(tester);
  });

  testWidgets('a request the server no longer has shows "Request removed"', (tester) async {
    await openChat(
      tester,
      [_message(1, 'text', type: 'split_request', payload: _card())],
      requests: const [],
    );
    expect(find.byType(SplitRequestCardBubble), findsOneWidget);
    expect(find.text('Request removed'), findsOneWidget);
    expect(find.byKey(const Key('requestIPaid')), findsNothing);
    await closeChat(tester);
  });
}
