import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/repositories/trips_cache_repository.dart';
import 'package:packurbag/data/split_models.dart';
import 'package:packurbag/data/split_repository.dart';
import 'package:packurbag/models/expense.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/providers/currency_providers.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/providers/split_providers.dart';
import 'package:packurbag/providers/trip_providers.dart';
import 'package:packurbag/screens/trip_split_screen.dart';
import 'package:packurbag/services/upi_pay_service.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/utils/share_service.dart';

import '../helpers/fake_api.dart';

/// Mark as paid, the payments list, person UPI ids and Pay with UPI on the
/// split screen.
class _SignedIn extends AuthNotifier {
  @override
  Future<User?> build() async => const User(id: 'u1', username: 'asha', userEmail: 'a@b.c');
}

class _Trips extends TripsNotifier {
  _Trips(this.list) : super('u1');
  final List<Trip> list;
  @override
  Future<List<Trip>> build() async => list;
}

class _NoCache extends TripsCacheRepository {
  @override
  Future<void> write(String userId, List<Trip> trips, {DateTime? now}) async {}
}

class _Share extends ShareService {
  @override
  Future<void> shareText(String text, {String? subject}) async {}
}

void main() {
  late List<Uri> launched;
  late bool launchResult;
  late String ashaId;
  late String raviId;
  String? clipboard;

  /// Asha paid 100, shared by You and Asha (You owe Asha 50); Ravi paid 30
  /// shared by Ravi and You (You owe Ravi 15).
  Future<void> open(WidgetTester tester, {String currency = 'INR', String? ashaUpi}) async {
    setUpStorage(secure: storedTokens());
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    launched = [];
    launchResult = true;
    clipboard = null;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboard = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final repo = SplitRepository();
    final people = await repo.addPeople(userId: 'u1', tripId: 't1', names: ['Asha', 'Ravi']);
    ashaId = people.people[0].id;
    raviId = people.people[1].id;
    await repo.setSplit(
      userId: 'u1',
      tripId: 't1',
      expenseId: 'e1',
      paidById: ashaId,
      shares: {youPersonId: 1, ashaId: 1},
    );
    await repo.setSplit(
      userId: 'u1',
      tripId: 't1',
      expenseId: 'e2',
      paidById: raviId,
      shares: {youPersonId: 1, raviId: 1},
    );
    if (ashaUpi != null) {
      await repo.setPersonUpi(userId: 'u1', tripId: 't1', personId: ashaId, upi: ashaUpi);
    }
    final trip = Trip(
      id: 't1',
      title: 'Goa',
      destination: 'Goa',
      startDate: DateTime.utc(2030, 1, 1),
      endDate: DateTime.utc(2030, 1, 5),
      budgetCurrency: currency,
      expenses: [
        for (final (id, amount) in [('e1', 100.0), ('e2', 30.0)])
          Expense(id: id, title: id, amount: amount, currency: currency, date: DateTime.utc(2030, 1, 2)),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_SignedIn.new),
          tripsProvider('u1').overrideWith(() => _Trips([trip])),
          tripsCacheRepositoryProvider.overrideWithValue(_NoCache()),
          usdRatesProvider.overrideWith((ref) async => const {'USD': 1.0, 'INR': 80.0}),
          shareServiceProvider.overrideWithValue(_Share()),
          upiPayServiceProvider.overrideWithValue(UpiPayService(launcher: (uri) async {
            launched.add(uri);
            return launchResult;
          })),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: TripSplitScreen(trip: trip)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<TripSplit> saved() => SplitRepository().load(userId: 'u1', tripId: 't1');

  Future<void> tapKey(WidgetTester tester, Key key) async {
    await tester.ensureVisible(find.byKey(key));
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
  }

  testWidgets('a partial payment shrinks the line and is listed as recorded by you', (tester) async {
    await open(tester);
    expect(find.text('You owe Asha 50.00 INR'), findsOneWidget);
    await tapKey(tester, Key('markPaid_${youPersonId}_$ashaId'));
    expect(find.text('Only you record this. Packurbag does not check or confirm payments.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('payAmount')), '20');
    await tapKey(tester, const Key('paySave'));
    expect(find.text('Payment recorded'), findsOneWidget);
    expect(find.text('You owe Asha 30.00 INR'), findsOneWidget);
    expect(find.text('Payments recorded'), findsOneWidget);
    expect(find.text('You paid Asha 20.00 INR'), findsOneWidget);
    expect(find.textContaining('Recorded by you'), findsOneWidget);
    expect((await saved()).settlements.single.amountMinor, 2000);
  });

  testWidgets('Undo on the SnackBar removes the record', (tester) async {
    await open(tester);
    await tapKey(tester, Key('markPaid_${youPersonId}_$ashaId'));
    await tapKey(tester, const Key('paySave'));
    expect(find.byKey(Key('transfer_${youPersonId}_$ashaId')), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('You owe Asha 50.00 INR'), findsOneWidget);
    expect((await saved()).settlements, isEmpty);
  });

  testWidgets('deleting a record asks first and brings the line back', (tester) async {
    await open(tester);
    await tapKey(tester, Key('markPaid_${youPersonId}_$ashaId'));
    await tapKey(tester, const Key('paySave'));
    final id = (await saved()).settlements.single.id;
    await tapKey(tester, Key('deleteSettlement_$id'));
    expect(find.text('Delete this record?'), findsOneWidget);
    expect(find.text('Balances go back to what they were.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirmDeleteSettlement')));
    await tester.pumpAndSettle();
    expect(find.text('You owe Asha 50.00 INR'), findsOneWidget);
    expect(find.byKey(const Key('ledgerCard')), findsNothing);
  });

  testWidgets('Edit person saves a UPI id and refuses an invalid one', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(Key('person_$ashaId')));
    await tester.pumpAndSettle();
    expect(find.text('Edit person'), findsOneWidget);
    expect(find.text('UPI ID (optional, stays on this phone)'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('personUpiField')), 'nope');
    await tester.tap(find.byKey(const Key('editPersonSave')));
    await tester.pumpAndSettle();
    expect(find.text('Enter an ID like name@bank'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('personUpiField')), 'asha@okbank');
    await tester.tap(find.byKey(const Key('editPersonSave')));
    await tester.pumpAndSettle();
    expect((await saved()).person(ashaId)!.upi, 'asha@okbank');
    expect(find.text('Asha \u00b7 asha@okbank'), findsOneWidget);
  });

  testWidgets('Pay with UPI only where You owe, in INR, to someone with a saved id', (tester) async {
    await open(tester, ashaUpi: 'asha@okbank');
    expect(find.byKey(Key('payUpi_$ashaId')), findsOneWidget);
    // Ravi has no id: offer to add one instead.
    expect(find.byKey(Key('payUpi_$raviId')), findsNothing);
    expect(find.byKey(Key('addUpi_$raviId')), findsOneWidget);
  });

  testWidgets('no Pay with UPI button on a USD trip', (tester) async {
    await open(tester, currency: 'USD', ashaUpi: 'asha@okbank');
    expect(find.text('Pay with UPI'), findsNothing);
    expect(find.text('Add UPI ID'), findsNothing);
    expect(find.byKey(Key('markPaid_${youPersonId}_$ashaId')), findsOneWidget);
  });

  testWidgets('Pay with UPI opens exactly the standard link and asks "Did you pay?" on return; Yes records it',
      (tester) async {
    await open(tester, ashaUpi: 'asha@okbank');
    await tapKey(tester, Key('payUpi_$ashaId'));
    expect(launched.single.toString(), 'upi://pay?pa=asha@okbank&pn=Asha&am=50.00&cu=INR&tn=Goa%20trip');
    expect(launched.single.queryParameters.keys.toSet(), {'pa', 'pn', 'am', 'cu', 'tn'});
    // Nothing is asked or recorded until the user comes back from the UPI app.
    expect(find.text('Did you pay?'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(find.text('Did you pay?'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Did you pay?'), findsOneWidget);
    expect(find.textContaining('Packurbag can\u2019t see whether a payment went through.'), findsOneWidget);
    expect((await saved()).settlements, isEmpty);
    await tester.tap(find.byKey(const Key('didPayYes')));
    await tester.pumpAndSettle();
    final record = (await saved()).settlements.single;
    expect(record.source, SettlementSource.upiPrompt);
    expect(record.fromId, youPersonId);
    expect(record.toId, ashaId);
    expect(record.amountMinor, 5000);
    expect(find.textContaining('Marked by you after paying with UPI'), findsOneWidget);
  });

  testWidgets('Not yet records nothing', (tester) async {
    await open(tester, ashaUpi: 'asha@okbank');
    await tapKey(tester, Key('payUpi_$ashaId'));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('didPayNo')));
    await tester.pumpAndSettle();
    expect((await saved()).settlements, isEmpty);
    expect(find.text('You owe Asha 50.00 INR'), findsOneWidget);
  });

  testWidgets('no UPI app: a message, Copy UPI ID, and no "Did you pay?"', (tester) async {
    await open(tester, ashaUpi: 'asha@okbank');
    launchResult = false;
    await tapKey(tester, Key('payUpi_$ashaId'));
    expect(find.text('No UPI app found on this phone'), findsOneWidget);
    await tester.tap(find.byKey(const Key('copyUpiId')));
    await tester.pumpAndSettle();
    expect(clipboard, 'asha@okbank');
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text('Did you pay?'), findsNothing);
    expect((await saved()).settlements, isEmpty);
  });

  testWidgets('Record a payment between two other people', (tester) async {
    await open(tester);
    await tapKey(tester, const Key('recordPayment'));
    await tester.tap(find.byKey(const Key('payFrom')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ravi').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('payTo')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Asha').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('payAmount')), '5');
    await tapKey(tester, const Key('paySave'));
    expect(find.text('Ravi paid Asha 5.00 INR'), findsOneWidget);
  });
}
