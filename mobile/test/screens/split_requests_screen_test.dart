import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/providers/retry.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/screens/split_requests_screen.dart';
import 'package:packurbag/theme/app_theme.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_notifications.dart';
import '../helpers/split_request_fixtures.dart';

class _Auth extends AuthNotifier {
  @override
  Future<User?> build() async => const User(id: 'u1', username: 'asha', userEmail: 'a@b.c');
}

Future<void> settle(WidgetTester tester, {int rounds = 12}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await tester.pump(const Duration(milliseconds: 10));
  }
}

void main() {
  late FakeAdapter adapter;

  // Asha (u1) is the requester of "sent" ones and the payer of "received" ones.
  final received = [
    requestJson(id: 'aaaaaaaaaaaaaaaaaaaaaaa1', requesterId: 'u2', payerId: 'u1', requesterName: 'ravi', payerName: 'asha', amountMinor: 50000, tripTitle: 'Goa'),
    requestJson(id: 'aaaaaaaaaaaaaaaaaaaaaaa2', requesterId: 'u2', payerId: 'u1', requesterName: 'ravi', payerName: 'asha', amountMinor: 20000, status: 'confirmed', tripTitle: 'Kerala', note: ''),
  ];
  final sent = [
    requestJson(
      id: 'bbbbbbbbbbbbbbbbbbbbbbb1',
      requesterId: 'u1',
      payerId: 'u3',
      requesterName: 'asha',
      payerName: 'meena',
      amountMinor: 30000,
      status: 'paid_claimed',
      tripTitle: 'Goa',
      events: [
        {'status': 'pending', 'by': 'requester', 'at': '2030-01-01T09:00:00.000Z'},
        {'status': 'paid_claimed', 'by': 'payer', 'at': '2030-01-01T10:00:00.000Z'},
      ],
    ),
  ];

  Future<void> open(
    WidgetTester tester, {
    List<Map<String, Object?>>? receivedList,
    List<Map<String, Object?>>? sentList,
    Future<ResponseBody> Function(RequestOptions)? handler,
  }) async {
    setUpStorage(secure: storedTokens());
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    adapter = FakeAdapter(handler ??
        (o) async {
          if (o.path == '/split-requests') {
            return json(200, {
              'success': true,
              'data': o.queryParameters['box'] == 'sent' ? (sentList ?? sent) : (receivedList ?? received),
            });
          }
          if (o.path.endsWith('/transition')) {
            return json(200, {'success': true, 'data': requestJson(status: 'declined')});
          }
          return json(200, {'success': true});
        });
    await tester.pumpWidget(
      ProviderScope(
        retry: appRetry,
        overrides: [
          apiClientProvider.overrideWithValue(ApiClient.forTesting(adapter: adapter)),
          authProvider.overrideWith(_Auth.new),
          notificationServiceProvider.overrideWithValue(RecordingNotifications()),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: const SplitRequestsScreen()),
      ),
    );
    await tester.runAsync(
      () => ProviderScope.containerOf(tester.element(find.byType(SplitRequestsScreen))).read(authProvider.future),
    );
    await settle(tester);
  }

  testWidgets('says plainly that alerts only appear while the app is open', (tester) async {
    await open(tester);
    expect(
      find.text('Packurbag can only alert you while the app is open. Open it to see new requests.'),
      findsOneWidget,
    );
  });

  testWidgets('Received tab lists open requests first, with amount, trip and status', (tester) async {
    await open(tester);
    expect(find.text('ravi · INR 500.00'), findsOneWidget);
    expect(find.text('Goa · Waiting for you'), findsOneWidget);
    // The confirmed one is under Closed.
    expect(find.text('ravi · INR 200.00'), findsNothing);
    await tester.tap(find.text('Closed'));
    await tester.pumpAndSettle();
    expect(find.text('ravi · INR 200.00'), findsOneWidget);
    expect(find.text('Kerala · Confirmed by ravi'), findsOneWidget);
    expect(find.text('ravi · INR 500.00'), findsNothing);
  });

  testWidgets('Sent tab shows what the requester still has to confirm', (tester) async {
    await open(tester);
    await tester.tap(find.text('Sent'));
    await tester.pumpAndSettle();
    expect(find.text('meena · INR 300.00'), findsOneWidget);
    expect(find.text('Goa · meena says they paid. Not confirmed yet.'), findsOneWidget);
  });

  testWidgets('a row opens the history and the same actions as the card', (tester) async {
    await open(tester);
    await tester.tap(find.text('Sent'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('request_bbbbbbbbbbbbbbbbbbbbbbb1')));
    await tester.pumpAndSettle();
    expect(find.text('History'), findsOneWidget);
    expect(find.textContaining('You asked · '), findsOneWidget);
    expect(find.textContaining('meena said they paid · '), findsOneWidget);
    expect(find.text('Check your bank or UPI app for the money. A screenshot is not proof.'), findsOneWidget);
    expect(find.byKey(const Key('requestConfirm')), findsOneWidget);
    expect(find.byKey(const Key('requestCancel')), findsOneWidget);
    await tester.tap(find.byKey(const Key('requestConfirm')));
    await settle(tester);
    final call = adapter.requests.firstWhere((r) => r.path.endsWith('/transition'));
    expect(call.path, '/split-requests/bbbbbbbbbbbbbbbbbbbbbbb1/transition');
    expect(call.data, {'action': 'confirm'});
  });

  testWidgets('the payer can decline from the detail sheet', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('request_aaaaaaaaaaaaaaaaaaaaaaa1')));
    await tester.pumpAndSettle();
    expect(find.text('ravi asked you'), findsOneWidget);
    expect(find.byKey(const Key('requestPayWithUpi')), findsNothing);
    await tester.tap(find.byKey(const Key('requestDecline')));
    await settle(tester);
    final call = adapter.requests.firstWhere((r) => r.path.endsWith('/transition'));
    expect(call.data, {'action': 'decline'});
  });

  testWidgets('loads the list on screen when it opens and the other one when its tab opens', (tester) async {
    await open(tester);
    expect(adapter.to('/split-requests').map((g) => g.query['box']), ['received']);
    await tester.tap(find.text('Sent'));
    await settle(tester);
    expect(adapter.to('/split-requests').map((g) => g.query['box']), ['received', 'sent']);
  });

  testWidgets('pull to refresh asks again', (tester) async {
    await open(tester);
    // The same call a pull-down makes.
    unawaited(tester.state<RefreshIndicatorState>(find.byType(RefreshIndicator).first).show());
    await settle(tester, rounds: 30);
    expect(adapter.to('/split-requests').length, greaterThan(1));
  });

  testWidgets('an empty list explains how to send a request', (tester) async {
    await open(tester, receivedList: const [], sentList: const []);
    expect(find.text('No open requests'), findsOneWidget);
    expect(find.text('Requests other travelers send you appear here.'), findsOneWidget);
    await tester.tap(find.text('Sent'));
    await tester.pumpAndSettle();
    expect(find.textContaining('tap Send request'), findsOneWidget);
  });

  testWidgets('a failed load shows the error with a retry', (tester) async {
    await open(tester, handler: (o) async => json(500, {'success': false, 'message': 'Server is down'}));
    await settle(tester, rounds: 40);
    expect(find.text("Couldn't load requests"), findsOneWidget);
    expect(find.text('Server is down'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });
}
