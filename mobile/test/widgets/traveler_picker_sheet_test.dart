import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/components/sheet_messenger.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/models/nearby_traveler.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/widgets/traveler_picker_sheet.dart';

import '../helpers/fake_api.dart';

void main() {
  late FakeAdapter adapter;

  Future<void> open(
    WidgetTester tester, {
    List<OutgoingMessage> messages = const [],
    bool pickOnly = false,
    int omitted = 0,
    List<Map<String, Object?>>? travelers,
    int? failOnMessage,
  }) async {
    setUpStorage(
      secure: storedTokens(),
      prefs: {
        'session_user': jsonEncode({'_id': 'u1', 'username': 'asha', 'userEmail': 'asha@example.com'}),
      },
    );
    var posts = 0;
    adapter = FakeAdapter((o) async {
      if (o.path == '/travelers/nearby') {
        return json(200, {
          'success': true,
          'data': travelers ??
              [
                {'userId': 'u2', 'username': 'bob', 'distanceKm': 2.5},
              ],
        });
      }
      if (o.path == '/messages' && o.method == 'POST') {
        posts++;
        if (posts == failOnMessage) {
          return json(403, {'success': false, 'message': "This traveler isn't accepting new messages"});
        }
        return json(201, {'success': true, 'data': null});
      }
      return json(200, {'success': true});
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWithValue(ApiClient.forTesting(adapter: adapter))],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SheetMessenger(
              child: pickOnly
                  ? const TravelerPickerSheet.pick()
                  : TravelerPickerSheet(messages: messages, omittedItems: omitted),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  List<String> sentTexts() =>
      [for (final r in adapter.to('/messages')) (r.data as Map)['text'] as String];

  testWidgets('pick-only mode returns the traveler and sends nothing, with no confirm dialog', (tester) async {
    NearbyTraveler? picked;
    setUpStorage(
      secure: storedTokens(),
      prefs: {
        'session_user': jsonEncode({'_id': 'u1', 'username': 'asha', 'userEmail': 'asha@example.com'}),
      },
    );
    final picker = FakeAdapter((o) async {
      if (o.path == '/travelers/nearby') {
        return json(200, {
          'success': true,
          'data': [
            {'userId': 'u2', 'username': 'bob', 'distanceKm': 2.5},
          ],
        });
      }
      return json(200, {'success': true});
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWithValue(ApiClient.forTesting(adapter: picker))],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async => picked = await showTravelerPicker(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(find.text('Choose a nearby traveler'), findsOneWidget);
    await tester.tap(find.text('bob'));
    await tester.pumpAndSettle();
    expect(picked?.userId, 'u2');
    expect(picked?.username, 'bob');
    expect(find.byType(AlertDialog), findsNothing);
    expect(picker.to('/messages'), isEmpty);
  });

  testWidgets('sends every part to the chosen traveler in order', (tester) async {
    await open(tester, messages: const [OutgoingMessage('one'), OutgoingMessage('two'), OutgoingMessage('three')]);
    expect(find.text('2.5 km away'), findsOneWidget);

    await tester.tap(find.text('bob'));
    await tester.pumpAndSettle();
    expect(find.text('Send as 3 messages to bob?'), findsOneWidget);
    await tester.tap(find.text('Send'));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 10));
    }

    expect(sentTexts(), ['one', 'two', 'three']);
    expect(adapter.to('/messages').every((r) => (r.data as Map)['receiverId'] == 'u2'), isTrue);
    expect(adapter.to('/messages').every((r) => !(r.data as Map).containsKey('type')), isTrue);
  });

  testWidgets('stops after a refusal and shows the server message', (tester) async {
    await open(
      tester,
      messages: const [OutgoingMessage('one'), OutgoingMessage('two'), OutgoingMessage('three')],
      failOnMessage: 2,
    );
    await tester.tap(find.text('bob'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send'));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 10));
    }

    expect(sentTexts(), ['one', 'two']);
    expect(
      find.text("Sent 1 of 3 messages. This traveler isn't accepting new messages"),
      findsOneWidget,
    );
  });

  testWidgets('tells the user when activities did not fit', (tester) async {
    await open(tester, messages: const [OutgoingMessage('one'), OutgoingMessage('two')], omitted: 7);
    await tester.tap(find.text('bob'));
    await tester.pumpAndSettle();
    expect(find.text("7 activities don't fit; the last message says so."), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(adapter.to('/messages'), isEmpty);
  });

  testWidgets('sends one itinerary card with its type and payload', (tester) async {
    await open(
      tester,
      messages: const [OutgoingMessage('Goa text', type: 'itinerary', payload: {'v': 1})],
    );
    await tester.tap(find.text('bob'));
    await tester.pumpAndSettle();
    expect(find.text('Send itinerary card to bob?'), findsOneWidget);
    await tester.tap(find.text('Send'));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 10));
    }
    final body = adapter.to('/messages').single.data as Map;
    expect(body['text'], 'Goa text');
    expect(body['type'], 'itinerary');
    expect(body['payload'], {'v': 1});
  });

  testWidgets('warns when the card leaves activities out', (tester) async {
    await open(
      tester,
      messages: const [OutgoingMessage('Goa text', type: 'itinerary', payload: {'v': 1})],
      omitted: 3,
    );
    await tester.tap(find.text('bob'));
    await tester.pumpAndSettle();
    expect(find.textContaining("3 activities don't fit in the card"), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });
  testWidgets('explains an empty list', (tester) async {
    await open(tester, messages: const [OutgoingMessage('one')], travelers: []);
    expect(find.text('Turn on Nearby Travelers to message people.'), findsOneWidget);
  });
}
