import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/models/nearby_traveler.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/screens/traveler_chat_screen.dart';
import 'package:packurbag/theme/app_theme.dart';

import '../helpers/fake_api.dart';

final _start = DateTime.utc(2026, 3, 1, 10);

Map<String, Object> _message(int i) => {
      '_id': 'm$i',
      'conversationId': 'u1_u2',
      'senderId': i.isEven ? 'u1' : 'u2',
      'receiverId': i.isEven ? 'u2' : 'u1',
      'text': 'message $i',
      'createdAt': _start.add(Duration(minutes: i)).toIso8601String(),
    };

/// Lets pending storage reads and requests finish. Some of that work runs on
/// the real event loop and some on fake timers, so it alternates between
/// the two. The fake clock moves 200 ms in total, well short of the first
/// 4 s poll.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await tester.pump(const Duration(milliseconds: 10));
  }
}

void main() {
  late FakeAdapter adapter;

  /// Requests for the conversation, in order.
  List<FakeRequest> conversationRequests() => adapter.to('/messages/u2');

  Future<void> openChat(WidgetTester tester) async {
    setUpStorage(
      secure: storedTokens(),
      prefs: {
        'session_user': jsonEncode({'_id': 'u1', 'username': 'asha', 'userEmail': 'asha@example.com'}),
      },
    );
    var served = false;
    adapter = FakeAdapter((o) async {
      // The first load gets 30 messages; polls after that find nothing new.
      if (!served) {
        served = true;
        return json(200, {'success': true, 'data': [for (var i = 0; i < 30; i++) _message(i)]});
      }
      return json(200, {'success': true, 'data': []});
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(ApiClient.forTesting(adapter: adapter)),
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

  // Unmounting the screen cancels its poll timer, which the test framework
  // requires before the test ends.
  Future<void> closeChat(WidgetTester tester) => tester.pumpWidget(const SizedBox());

  testWidgets('opens on the newest message', (tester) async {
    await openChat(tester);
    expect(find.text('message 29'), findsOneWidget);
    expect(find.text('message 0'), findsNothing);
    await closeChat(tester);
  });

  testWidgets('polls only for messages after the newest one', (tester) async {
    await openChat(tester);
    expect(conversationRequests(), hasLength(1));
    expect(conversationRequests().single.query.containsKey('after'), isFalse);

    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(conversationRequests(), hasLength(2));
    expect(
      conversationRequests().last.query['after'],
      _start.add(const Duration(minutes: 29)).toIso8601String(),
    );
    await closeChat(tester);
  });

  testWidgets('shows new messages from a poll', (tester) async {
    await openChat(tester);
    adapter.handler = (o) async => json(200, {'success': true, 'data': [_message(30)]});
    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(find.text('message 30'), findsOneWidget);
    await closeChat(tester);
  });

  testWidgets('a sent message shows at once and the next poll keeps the cursor', (tester) async {
    await openChat(tester);
    final sent = {..._message(30), 'senderId': 'u1', 'receiverId': 'u2', 'text': 'on my way'};
    adapter.handler = (o) async => o.method == 'POST'
        ? json(201, {'success': true, 'message': 'Message sent', 'data': sent})
        // The poll returns our own message too; it must not show twice.
        : json(200, {'success': true, 'data': [sent]});
    await tester.enterText(find.byType(TextField), 'on my way');
    await tester.tap(find.byIcon(LucideIcons.send));
    await settle(tester);
    expect(find.text('on my way'), findsOneWidget);
    // Shown from the POST response, without downloading the chat again.
    expect(conversationRequests(), hasLength(1));

    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(conversationRequests(), hasLength(2));
    // The cursor is still the last message from the server, so a message
    // the other person sent just before ours can't be skipped.
    expect(
      conversationRequests().last.query['after'],
      _start.add(const Duration(minutes: 29)).toIso8601String(),
    );
    expect(find.text('on my way'), findsOneWidget);
    await closeChat(tester);
  });

  testWidgets('a failed poll keeps the messages and shows no error', (tester) async {
    await openChat(tester);
    adapter.handler = (o) async => throw DioException(
          requestOptions: o,
          type: DioExceptionType.connectionError,
        );
    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(conversationRequests(), hasLength(2));
    expect(find.text('message 29'), findsOneWidget);
    expect(find.textContaining('internet'), findsNothing);
    expect(find.text("Couldn't load messages"), findsNothing);
    await closeChat(tester);
  });

  testWidgets('stops polling in the background and polls on return', (tester) async {
    await openChat(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 60));
    await settle(tester);
    expect(conversationRequests(), hasLength(1));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(conversationRequests(), hasLength(2));
    await closeChat(tester);
  });

  testWidgets('the notification shade (inactive, then resumed) does not poll', (tester) async {
    await openChat(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(conversationRequests(), hasLength(1));
    await closeChat(tester);
  });

  testWidgets('no poll while a slow first load is still running', (tester) async {
    setUpStorage(
      secure: storedTokens(),
      prefs: {
        'session_user': jsonEncode({'_id': 'u1', 'username': 'asha', 'userEmail': 'asha@example.com'}),
      },
    );
    // A cold server: the first load is answered only after the first poll is due.
    final firstLoad = Completer<ResponseBody>();
    var calls = 0;
    adapter = FakeAdapter((o) async {
      calls++;
      if (calls == 1) return firstLoad.future;
      return json(200, {'success': true, 'data': []});
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(ApiClient.forTesting(adapter: adapter)),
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
    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(conversationRequests(), hasLength(1));

    firstLoad.complete(json(200, {'success': true, 'data': [_message(0)]}));
    await settle(tester);
    expect(find.text('message 0'), findsOneWidget);
    expect(conversationRequests(), hasLength(1));
    // The skipped poll didn't count as quiet, so the next one is still 4 s
    // after it rather than 8.
    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(conversationRequests(), hasLength(2));
    await closeChat(tester);
  });

  testWidgets('a failed first load offers a retry', (tester) async {
    setUpStorage(
      secure: storedTokens(),
      prefs: {
        'session_user': jsonEncode({'_id': 'u1', 'username': 'asha', 'userEmail': 'asha@example.com'}),
      },
    );
    adapter = FakeAdapter(unreachable);
    await tester.pumpWidget(
      ProviderScope(
        // No automatic retry, so the error state shows straight away.
        retry: (_, _) => null,
        overrides: [
          apiClientProvider.overrideWithValue(ApiClient.forTesting(adapter: adapter)),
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
    expect(find.text("Couldn't load messages"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    await closeChat(tester);
  });
}
