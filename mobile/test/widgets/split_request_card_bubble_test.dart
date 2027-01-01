import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/components/sheet_messenger.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/models/split_request.dart';
import 'package:packurbag/models/split_request_card.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/providers/split_providers.dart';
import 'package:packurbag/services/upi_pay_service.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/widgets/split_request_card_bubble.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_notifications.dart';
import '../helpers/split_request_fixtures.dart';

class _Auth extends AuthNotifier {
  _Auth(this.id);
  final String id;
  @override
  Future<User?> build() async => User(id: id, username: 'me', userEmail: 'me@x.y');
}

class _FakeUpi extends UpiPayService {
  _FakeUpi(this.result);
  final UpiLaunch result;
  final links = <String>[];
  @override
  Future<UpiLaunch> launch(String link) async {
    links.add(link);
    return result;
  }
}

const _card = SplitRequestCard(
  requestId: '0123456789abcdef01234567',
  amountMinor: 125000,
  currency: 'INR',
  note: 'Goa trip dinner',
  tripTitle: 'Goa',
);

/// Lets real (non-fake-time) async work such as Dio requests finish.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await tester.pump(const Duration(milliseconds: 10));
  }
}

void main() {
  late FakeAdapter adapter;
  late _FakeUpi upi;

  Future<void> pump(
    WidgetTester tester, {
    required String me,
    SplitRequest? request,
    bool removed = false,
    UpiLaunch launch = UpiLaunch.opened,
    Future<ResponseBody> Function(RequestOptions)? handler,
  }) async {
    setUpStorage(secure: storedTokens());
    upi = _FakeUpi(launch);
    adapter = FakeAdapter(handler ??
        (o) async {
          if (o.path.endsWith('/transition')) {
            return json(200, {'success': true, 'data': requestJson(status: 'paid_claimed')});
          }
          return json(200, {'success': true});
        });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(ApiClient.forTesting(adapter: adapter)),
          authProvider.overrideWith(() => _Auth(me)),
          notificationServiceProvider.overrideWithValue(RecordingNotifications()),
          upiPayServiceProvider.overrideWithValue(upi),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: SheetMessenger(
              child: SingleChildScrollView(
                child: SplitRequestCardBubble(
                  card: _card,
                  request: request,
                  removed: removed,
                  isMe: me == 'u1',
                  userId: me,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(SplitRequestCardBubble)));
    await tester.runAsync(() => container.read(authProvider.future));
  }

  // Which buttons each role sees in each status (the keys of the actions).
  const all = ['requestPayWithUpi', 'requestIPaid', 'requestDecline', 'requestCancel', 'requestConfirm'];
  Set<String> shown(WidgetTester tester) =>
      {for (final k in all) if (find.byKey(Key(k)).evaluate().isNotEmpty) k};

  group('buttons by role and status', () {
    final cases = <(String, String, String?, Set<String>)>[
      // role, status, upi id, expected buttons
      ('u2', 'pending', null, {'requestIPaid', 'requestDecline'}),
      ('u2', 'pending', 'asha@okbank', {'requestPayWithUpi', 'requestIPaid', 'requestDecline'}),
      ('u2', 'paid_claimed', 'asha@okbank', {}),
      ('u2', 'confirmed', 'asha@okbank', {}),
      ('u2', 'declined', null, {}),
      ('u2', 'cancelled', null, {}),
      ('u2', 'expired', null, {}),
      ('u1', 'pending', null, {'requestCancel'}),
      ('u1', 'paid_claimed', null, {'requestConfirm', 'requestCancel'}),
      ('u1', 'confirmed', null, {}),
      ('u1', 'declined', null, {}),
      ('u1', 'cancelled', null, {}),
      ('u1', 'expired', null, {}),
      ('u3', 'pending', 'asha@okbank', {}),
      ('u3', 'paid_claimed', null, {}),
    ];
    for (final (me, status, upiId, expected) in cases) {
      testWidgets('$me sees $expected when $status${upiId == null ? '' : ' with a UPI id'}', (tester) async {
        await pump(tester, me: me, request: makeRequest(status: status, requesterUpiId: upiId));
        expect(shown(tester), expected);
      });
    }

    testWidgets('no Pay with UPI for a USD request even with a UPI id', (tester) async {
      await pump(tester, me: 'u2', request: makeRequest(currency: 'USD', requesterUpiId: 'asha@okbank'));
      expect(find.byKey(const Key('requestPayWithUpi')), findsNothing);
      expect(find.byKey(const Key('requestIPaid')), findsOneWidget);
    });
  });

  group('wording', () {
    testWidgets('shows amount, note and trip, and the card snapshot while loading', (tester) async {
      await pump(tester, me: 'u2');
      expect(find.text('INR 1,250.00'), findsOneWidget);
      expect(find.text('Goa trip dinner'), findsOneWidget);
      expect(find.text('Goa'), findsOneWidget);
      expect(find.text('Loading'), findsOneWidget);
      expect(find.byKey(const Key('requestIPaid')), findsNothing);
    });

    testWidgets('a removed request says so and has no buttons', (tester) async {
      await pump(tester, me: 'u2', removed: true);
      expect(find.text('Request removed'), findsOneWidget);
      expect(shown(tester), isEmpty);
    });

    testWidgets('paid_claimed never states that a payment happened', (tester) async {
      await pump(tester, me: 'u1', request: makeRequest(status: 'paid_claimed'));
      expect(find.text('bob says they paid. Not confirmed yet.'), findsOneWidget);
      expect(find.text('Check your bank or UPI app for the money. A screenshot is not proof.'), findsOneWidget);
      final text = find.byKey(const Key('splitRequestStatus')).evaluate().single.widget as Text;
      expect(text.data, isNot(contains('Paid')));
    });

    testWidgets('the payer sees that the requester still has to confirm', (tester) async {
      await pump(tester, me: 'u2', request: makeRequest(status: 'paid_claimed'));
      expect(find.text('You said you paid. Waiting for asha to confirm.'), findsOneWidget);
    });

    testWidgets('status texts for settled requests', (tester) async {
      await pump(tester, me: 'u2', request: makeRequest(status: 'confirmed'));
      expect(find.text('Confirmed by asha'), findsOneWidget);
      await pump(tester, me: 'u1', request: makeRequest(status: 'declined'));
      expect(find.text('Declined by bob'), findsOneWidget);
      await pump(tester, me: 'u1', request: makeRequest(status: 'cancelled'));
      expect(find.text('Cancelled by you'), findsOneWidget);
      await pump(tester, me: 'u1', request: makeRequest(status: 'expired'));
      expect(find.text('Expired'), findsOneWidget);
      await pump(tester, me: 'u1', request: makeRequest());
      expect(find.text('Waiting for bob'), findsOneWidget);
    });
  });

  group('actions', () {
    testWidgets('I paid asks first and only then tells the server', (tester) async {
      await pump(tester, me: 'u2', request: makeRequest());
      await tester.tap(find.byKey(const Key('requestIPaid')));
      await settle(tester);
      expect(find.text('Only tell them you paid if you did. They will check and confirm.'), findsOneWidget);
      expect(adapter.requests, isEmpty);
      await tester.tap(find.text('Not yet'));
      await settle(tester);
      expect(adapter.requests, isEmpty);

      await tester.tap(find.byKey(const Key('requestIPaid')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('confirmIPaid')));
      await settle(tester);
      final call = adapter.requests.single;
      expect(call.path, '/split-requests/0123456789abcdef01234567/transition');
      expect(call.data, {'action': 'paid'});
    });

    testWidgets('Decline, Cancel and Confirm received send their own action', (tester) async {
      await pump(tester, me: 'u2', request: makeRequest());
      await tester.tap(find.byKey(const Key('requestDecline')));
      await settle(tester);
      expect(adapter.requests.single.data, {'action': 'decline'});

      await pump(tester, me: 'u1', request: makeRequest());
      await tester.tap(find.byKey(const Key('requestCancel')));
      await settle(tester);
      expect(adapter.requests.single.data, {'action': 'cancel'});

      await pump(tester, me: 'u1', request: makeRequest(status: 'paid_claimed'));
      await tester.tap(find.byKey(const Key('requestConfirm')));
      await settle(tester);
      expect(adapter.requests.single.data, {'action': 'confirm'});
    });

    testWidgets('buttons are disabled while a change is running', (tester) async {
      await pump(
        tester,
        me: 'u1',
        request: makeRequest(status: 'paid_claimed'),
        handler: (o) async {
          await Future<void>.delayed(const Duration(seconds: 1));
          return json(200, {'success': true, 'data': requestJson(status: 'confirmed')});
        },
      );
      await tester.tap(find.byKey(const Key('requestConfirm')));
      await tester.pump();
      expect((tester.widget(find.byKey(const Key('requestConfirm'))) as FilledButton).onPressed, isNull);
      expect((tester.widget(find.byKey(const Key('requestCancel'))) as TextButton).onPressed, isNull);
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expect(adapter.requests.where((r) => r.path.endsWith('/transition')), hasLength(1));
    });

    testWidgets('a refusal from the server is shown and the request is reloaded', (tester) async {
      await pump(
        tester,
        me: 'u1',
        request: makeRequest(status: 'paid_claimed'),
        handler: (o) async {
          if (o.method == 'POST') {
            return json(403, {'success': false, 'message': "This request can't be changed right now."});
          }
          return json(200, {'success': true, 'data': requestJson(status: 'paid_claimed')});
        },
      );
      await tester.tap(find.byKey(const Key('requestConfirm')));
      await settle(tester);
      expect(find.text("This request can't be changed right now."), findsOneWidget);
      expect(adapter.requests.map((r) => r.method), ['POST', 'GET']);
    });
  });

  group('Pay with UPI', () {
    testWidgets('opens only the pay link with the requester id, and does not claim payment by itself', (tester) async {
      await pump(tester, me: 'u2', request: makeRequest(requesterUpiId: 'asha@okbank'));
      await tester.tap(find.byKey(const Key('requestPayWithUpi')));
      await tester.pump();
      await tester.pump();
      final uri = Uri.parse(upi.links.single);
      expect(uri.scheme, 'upi');
      expect(uri.queryParameters.keys.toSet(), {'pa', 'pn', 'am', 'cu', 'tn'});
      expect(uri.queryParameters['pa'], 'asha@okbank');
      expect(uri.queryParameters['am'], '1250.00');
      expect(uri.queryParameters['cu'], 'INR');
      // Not back from the UPI app yet, so nothing was said to the server.
      expect(adapter.requests, isEmpty);
      // Back again, and "Not yet": still nothing is claimed.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('didPayNo')));
      await tester.pumpAndSettle();
      expect(adapter.requests, isEmpty);
    });

    testWidgets('no UPI app: offers to copy the id and claims nothing', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await pump(
        tester,
        me: 'u2',
        request: makeRequest(requesterUpiId: 'asha@okbank'),
        launch: UpiLaunch.noApp,
      );
      await tester.tap(find.byKey(const Key('requestPayWithUpi')));
      await settle(tester);
      expect(find.text('No UPI app found on this phone'), findsOneWidget);
      await tester.tap(find.byKey(const Key('copyUpiId')));
      await settle(tester);
      expect(copied, 'asha@okbank');
      expect(adapter.requests, isEmpty);
    });

    testWidgets('back from the UPI app, Yes tells the requester and Not yet does nothing', (tester) async {
      Future<void> payAndReturn() async {
        await tester.tap(find.byKey(const Key('requestPayWithUpi')));
        await tester.pump();
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await settle(tester);
        expect(find.text('Did you pay?'), findsOneWidget);
      }

      await pump(tester, me: 'u2', request: makeRequest(requesterUpiId: 'asha@okbank'));
      await payAndReturn();
      await tester.tap(find.byKey(const Key('didPayNo')));
      await settle(tester);
      expect(adapter.requests, isEmpty);

      await payAndReturn();
      await tester.tap(find.byKey(const Key('didPayYes')));
      await settle(tester);
      expect(adapter.requests.single.data, {'action': 'paid'});
    });
  });
}
