import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/models/nearby_traveler.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/screens/traveler_chat_screen.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/widgets/itinerary_card_bubble.dart';

import '../helpers/fake_api.dart';

final _start = DateTime.utc(2026, 3, 1, 10);

Map<String, Object?> _message(int i, String text, {String? type, Object? payload}) => {
      '_id': 'm$i',
      'conversationId': 'u1_u2',
      'senderId': 'u2',
      'receiverId': 'u1',
      'text': text,
      'createdAt': _start.add(Duration(minutes: i)).toIso8601String(),
      'type': ?type,
      'payload': ?payload,
    };

Map<String, Object> _card() => {
      'v': 1,
      'title': 'Goa Escape',
      'destination': 'Goa',
      'startDate': '2026-12-01',
      'endDate': '2026-12-05',
      'items': [
        {'text': 'Beach', 'date': '2026-12-02', 'location': 'Baga'},
      ],
    };

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await tester.pump(const Duration(milliseconds: 10));
  }
}

Future<void> openChat(WidgetTester tester, List<Map<String, Object?>> messages) async {
  setUpStorage(
    secure: storedTokens(),
    prefs: {
      'session_user': jsonEncode({'_id': 'u1', 'username': 'asha', 'userEmail': 'asha@example.com'}),
    },
  );
  var served = false;
  final adapter = FakeAdapter((o) async {
    if (!served) {
      served = true;
      return json(200, {'success': true, 'data': messages});
    }
    return json(200, {'success': true, 'data': []});
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [apiClientProvider.overrideWithValue(ApiClient.forTesting(adapter: adapter))],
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

void main() {
  testWidgets('a valid itinerary message shows as a card that opens a save sheet', (tester) async {
    await openChat(tester, [
      _message(1, 'Goa Escape\nGoa · 1 Dec', type: 'itinerary', payload: _card()),
    ]);
    expect(find.byType(ItineraryCardBubble), findsOneWidget);
    expect(find.text('Goa Escape\nGoa · 1 Dec'), findsNothing);

    await tester.tap(find.text('View'));
    await settle(tester);
    expect(find.text('Save as my trip'), findsOneWidget);
    expect(find.text('Beach'), findsOneWidget);
    expect(find.text('Baga'), findsOneWidget);
    await closeChat(tester);
  });

  testWidgets('an invalid card or an unknown type shows the plain text', (tester) async {
    await openChat(tester, [
      _message(1, 'text of a broken card', type: 'itinerary', payload: {'v': 9}),
      _message(2, 'text of a future type', type: 'poll', payload: {'a': 1}),
      _message(3, 'card without payload', type: 'itinerary'),
      _message(4, 'an ordinary message'),
    ]);
    expect(find.byType(ItineraryCardBubble), findsNothing);
    expect(find.text('text of a broken card'), findsOneWidget);
    expect(find.text('text of a future type'), findsOneWidget);
    expect(find.text('card without payload'), findsOneWidget);
    expect(find.text('an ordinary message'), findsOneWidget);
    await closeChat(tester);
  });
}
