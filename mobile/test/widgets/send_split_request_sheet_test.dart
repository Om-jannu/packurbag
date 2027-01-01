import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/components/sheet_messenger.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/models/nearby_traveler.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/providers/split_providers.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/widgets/send_split_request_sheet.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_notifications.dart';
import '../helpers/split_request_fixtures.dart';

class _Auth extends AuthNotifier {
  @override
  Future<User?> build() async => const User(id: 'u1', username: 'asha', userEmail: 'a@b.c');
}

final _trip = Trip(
  id: 't1',
  title: 'Goa',
  destination: 'Goa',
  startDate: DateTime.utc(2030),
  endDate: DateTime.utc(2030, 1, 5),
);

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await tester.pump(const Duration(milliseconds: 10));
  }
}

void main() {
  late FakeAdapter adapter;
  SentSplitRequest? result;

  Future<void> open(
    WidgetTester tester, {
    String currency = 'INR',
    String? ownUpi = 'asha@okbank',
    Future<ResponseBody> Function(RequestOptions)? handler,
  }) async {
    setUpStorage(secure: storedTokens());
    result = null;
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    adapter = FakeAdapter(handler ??
        (o) async => json(201, {
              'success': true,
              'data': {'request': requestJson(currency: currency)},
            }));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(ApiClient.forTesting(adapter: adapter)),
          authProvider.overrideWith(_Auth.new),
          splitUpiIdProvider('u1').overrideWith((ref) async => ownUpi),
          notificationServiceProvider.overrideWithValue(RecordingNotifications()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () async {
                    result = await showFormSheet<SentSplitRequest>(
                      context,
                      builder: (_) => SendSplitRequestSheet(
                        trip: _trip,
                        amount: 1250,
                        currency: currency,
                        pickTraveler: (_) async =>
                            const NearbyTraveler(userId: 'u2', username: 'bob', distanceKm: 1),
                      ),
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(SendSplitRequestSheet)));
    await tester.runAsync(() => container.read(authProvider.future));
    await tester.runAsync(() => container.read(splitUpiIdProvider('u1').future));
    await tester.pumpAndSettle();
  }

  Future<void> chooseBob(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('chooseTraveler')));
    await tester.pumpAndSettle();
  }

  Finder sendButton() => find.widgetWithText(FilledButton, 'Send request');

  testWidgets('is prefilled from the open line and shows the honest limitation', (tester) async {
    await open(tester);
    expect(find.byKey(const Key('requestLimitation')), findsOneWidget);
    expect(
      find.text("Packurbag can't send alerts when the app is closed. They will see this when they open the app."),
      findsOneWidget,
    );
    expect((tester.widget(find.byKey(const Key('requestAmount'))) as TextField).controller!.text, '1250.00');
    expect((tester.widget(find.byKey(const Key('requestNote'))) as TextField).controller!.text, 'Goa trip');
    // No traveler yet: cannot send.
    expect((tester.widget(sendButton()) as FilledButton).onPressed, isNull);
    expect(find.byKey(const Key('requestPreview')), findsOneWidget);
  });

  testWidgets('sends exactly the chosen fields, with the UPI switch off by default', (tester) async {
    await open(tester);
    expect((tester.widget(find.byKey(const Key('includeUpiSwitch'))) as SwitchListTile).value, isFalse);
    expect((tester.widget(find.byKey(const Key('includeTripSwitch'))) as SwitchListTile).value, isTrue);
    await chooseBob(tester);
    expect(find.text('To: bob'), findsOneWidget);
    await tester.tap(sendButton());
    await settle(tester);
    final call = adapter.requests.single;
    expect(call.path, '/split-requests');
    final body = call.data as Map;
    expect(body.keys.toSet(), {'payerId', 'amountMinor', 'currency', 'note', 'tripTitle', 'clientRequestId'});
    expect(body['payerId'], 'u2');
    expect(body['amountMinor'], 125000);
    expect(body['currency'], 'INR');
    expect(body['note'], 'Goa trip');
    expect(body['tripTitle'], 'Goa');
    expect(body.containsKey('requesterUpiId'), isFalse);
    expect(result?.travelerName, 'bob');
    expect(result?.request.id, '0123456789abcdef01234567');
  });

  testWidgets('includes the UPI id only when the switch is turned on', (tester) async {
    await open(tester);
    await chooseBob(tester);
    await tester.tap(find.byKey(const Key('includeUpiSwitch')));
    await tester.pumpAndSettle();
    expect(find.text('Your UPI ID: asha@okbank'), findsOneWidget);
    await tester.tap(sendButton());
    await settle(tester);
    expect((adapter.requests.single.data as Map)['requesterUpiId'], 'asha@okbank');
  });

  testWidgets('leaves out the trip name and the note when asked', (tester) async {
    await open(tester);
    await chooseBob(tester);
    await tester.tap(find.byKey(const Key('includeTripSwitch')));
    await tester.enterText(find.byKey(const Key('requestNote')), '');
    await tester.pumpAndSettle();
    await tester.tap(sendButton());
    await settle(tester);
    final body = adapter.requests.single.data as Map;
    expect(body.containsKey('tripTitle'), isFalse);
    expect(body.containsKey('note'), isFalse);
  });

  testWidgets('a USD trip hides the UPI switch and says the request is information', (tester) async {
    await open(tester, currency: 'USD');
    expect(find.byKey(const Key('includeUpiSwitch')), findsNothing);
    expect(find.text('This request is for information. Pay with UPI is only for INR.'), findsOneWidget);
    await chooseBob(tester);
    await tester.tap(sendButton());
    await settle(tester);
    final body = adapter.requests.single.data as Map;
    expect(body['currency'], 'USD');
    expect(body.containsKey('requesterUpiId'), isFalse);
  });

  testWidgets('without a saved UPI id the switch is replaced by a hint', (tester) async {
    await open(tester, ownUpi: null);
    expect(find.byKey(const Key('includeUpiSwitch')), findsNothing);
    expect(find.byKey(const Key('noUpiHint')), findsOneWidget);
  });

  testWidgets('refuses an amount that is not a valid amount', (tester) async {
    await open(tester);
    await chooseBob(tester);
    await tester.enterText(find.byKey(const Key('requestAmount')), '0');
    await tester.tap(sendButton());
    await tester.pumpAndSettle();
    expect(find.text('Enter an amount from 0.01 to 1,000,000'), findsOneWidget);
    expect(adapter.requests, isEmpty);
    await tester.enterText(find.byKey(const Key('requestAmount')), '1000000.01');
    await tester.tap(sendButton());
    await tester.pumpAndSettle();
    expect(adapter.requests, isEmpty);
  });

  testWidgets('shows the server message as it is and can retry with the same request id', (tester) async {
    var fail = true;
    await open(tester, handler: (o) async {
      if (fail) return json(403, {'success': false, 'message': "This traveler isn't accepting new messages"});
      return json(201, {'success': true, 'data': {'request': requestJson()}});
    });
    await chooseBob(tester);
    await tester.tap(sendButton());
    await settle(tester);
    expect(find.text("This traveler isn't accepting new messages"), findsOneWidget);
    expect(result, isNull);
    fail = false;
    await tester.tap(sendButton());
    await settle(tester);
    expect(adapter.requests, hasLength(2));
    expect((adapter.requests[0].data as Map)['clientRequestId'], (adapter.requests[1].data as Map)['clientRequestId']);
    expect(result, isNotNull);
  });

  testWidgets('a double tap sends once', (tester) async {
    await open(tester, handler: (o) async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      return json(201, {'success': true, 'data': {'request': requestJson()}});
    });
    await chooseBob(tester);
    await tester.tap(sendButton());
    await tester.pump();
    // While sending the button shows a spinner and is disabled.
    expect((tester.widget(find.byType(FilledButton)) as FilledButton).onPressed, isNull);
    await tester.tap(find.byType(FilledButton), warnIfMissed: false);
    await settle(tester);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await settle(tester);
    expect(adapter.requests.where((r) => r.method == 'POST'), hasLength(1));
  });
}
