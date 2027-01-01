import 'package:flutter/material.dart';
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
import 'package:packurbag/providers/trip_providers.dart';
import 'package:packurbag/screens/trip_split_screen.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/utils/share_service.dart';

import '../helpers/fake_api.dart';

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
  final texts = <String>[];
  @override
  Future<void> shareText(String text, {String? subject}) async => texts.add(text);
}

Expense _e(String id, double amount, {String currency = 'INR'}) => Expense(
      id: id,
      title: id,
      amount: amount,
      currency: currency,
      date: DateTime.utc(2030, 1, 2),
    );

Trip _trip(List<Expense> expenses) => Trip(
      id: 't1',
      title: 'Goa',
      destination: 'Goa',
      startDate: DateTime.utc(2030, 1, 1),
      endDate: DateTime.utc(2030, 1, 5),
      budgetCurrency: 'INR',
      expenses: expenses,
    );

void main() {
  late _Share share;
  late int ratesCalls;
  late Map<String, double> rates;

  /// Opens the screen. [splitIds] are expenses Asha paid and split equally
  /// with Ravi, saved before the screen opens.
  Future<void> open(
    WidgetTester tester, {
    List<Expense> expenses = const [],
    Set<String> splitIds = const {},
    Set<String> youPaidIds = const {},
    Set<String> paidByAshaWithYouIds = const {},
  }) async {
    setUpStorage(secure: storedTokens());
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    share = _Share();
    ratesCalls = 0;
    if (splitIds.isNotEmpty || youPaidIds.isNotEmpty || paidByAshaWithYouIds.isNotEmpty) {
      final repo = SplitRepository();
      await repo.addPerson(userId: 'u1', tripId: 't1', name: 'Asha');
      final s = await repo.addPerson(userId: 'u1', tripId: 't1', name: 'Ravi');
      final a = s.people[1].id;
      final r = s.people[2].id;
      for (final id in splitIds) {
        await repo.setSplit(userId: 'u1', tripId: 't1', expenseId: id, paidById: a, shares: {a: 1, r: 1});
      }
      for (final id in youPaidIds) {
        await repo.setSplit(
          userId: 'u1',
          tripId: 't1',
          expenseId: id,
          paidById: youPersonId,
          shares: {youPersonId: 1, a: 1, r: 1},
        );
      }
      for (final id in paidByAshaWithYouIds) {
        await repo.setSplit(
          userId: 'u1',
          tripId: 't1',
          expenseId: id,
          paidById: a,
          shares: {youPersonId: 1, a: 1},
        );
      }
    }
    final trip = _trip(expenses);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_SignedIn.new),
          tripsProvider('u1').overrideWith(() => _Trips([trip])),
          tripsCacheRepositoryProvider.overrideWithValue(_NoCache()),
          usdRatesProvider.overrideWith((ref) async {
            ratesCalls++;
            return rates;
          }),
          shareServiceProvider.overrideWithValue(share),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: TripSplitScreen(trip: trip)),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() => rates = const {'USD': 1, 'INR': 80});

  Future<void> addPerson(WidgetTester tester, String name) async {
    await tester.enterText(find.byKey(const Key('addPersonField')), name);
    await tester.tap(find.byKey(const Key('addPersonButton')));
    await tester.pumpAndSettle();
  }

  testWidgets('adds and removes people and says names stay on the phone', (tester) async {
    await open(tester);
    expect(find.text('You are always in the split. People are added when you split an expense, or here. Names stay on this phone.'), findsOneWidget);
    expect(find.text('You'), findsOneWidget);
    expect(find.byTooltip('Remove You'), findsNothing); // You cannot be removed
    await addPerson(tester, 'Asha');
    await addPerson(tester, 'Ravi');
    expect(find.text('Asha'), findsOneWidget);
    expect(find.text('Ravi'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove Ravi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Ravi'), findsNothing);
    expect(find.text('You'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove Asha'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Add people when you split an expense, or on this screen.'), findsOneWidget);
  });

  testWidgets('adds several people at once from one field; repeats are skipped and said', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const Key('addPersonField')), 'Asha, Ravi; Meena, asha');
    await tester.tap(find.byKey(const Key('addPersonButton')));
    await tester.pumpAndSettle();
    expect(find.text('Asha'), findsOneWidget);
    expect(find.text('Ravi'), findsOneWidget);
    expect(find.text('Meena'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('addPersonField')), 'Asha, Kim');
    await tester.tap(find.byKey(const Key('addPersonButton')));
    await tester.pumpAndSettle();
    expect(find.text('Added 1. 1 already in the group.'), findsOneWidget);
    expect(find.text('Kim'), findsOneWidget);
  });

  testWidgets('removing someone in past expenses says what happens first', (tester) async {
    await open(tester, expenses: [_e('e1', 90)], splitIds: {'e1'});
    await tester.tap(find.byTooltip('Remove Asha'));
    await tester.pumpAndSettle();
    expect(find.textContaining('They are in a split expense. Those expenses stay as they are'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Remove Asha'), findsOneWidget);
  });

  testWidgets('You paid: others owe You, from your point of view', (tester) async {
    await open(tester, expenses: [_e('e1', 90)], youPaidIds: {'e1'});
    expect(_balance('get back 60.00 INR'), findsOneWidget);
    expect(find.text('Asha owes You 30.00 INR'), findsOneWidget);
    expect(find.text('Ravi owes You 30.00 INR'), findsOneWidget);
    await tester.tap(find.byKey(const Key('shareSettlement')));
    await tester.pump();
    // Shared text uses the signed-in name, because others read it.
    expect(share.texts.single, contains('Asha pays asha INR 30'));
  });

  testWidgets('Share and export opens the export sheet when expenses are split', (tester) async {
    await open(tester, expenses: [_e('e1', 90)], youPaidIds: {'e1'});
    await tester.ensureVisible(find.byKey(const Key('shareExport')));
    await tester.tap(find.byKey(const Key('shareExport')));
    await tester.pumpAndSettle();
    expect(find.text('Share as image'), findsOneWidget);
    expect(find.text('Export CSV'), findsOneWidget);
    expect(find.text('Export PDF'), findsOneWidget);
    expect(find.text('Share spending story'), findsOneWidget);
  });

  testWidgets('someone else paid and You were in the split: You owe them', (tester) async {
    await open(tester, expenses: [_e('e1', 100)], paidByAshaWithYouIds: {'e1'});
    expect(find.text('You owe Asha 50.00 INR'), findsOneWidget);
    expect(_balance('owe 50.00 INR'), findsOneWidget);
  });

  testWidgets('shows balances, the transfer and the budget currency', (tester) async {
    await open(tester, expenses: [_e('e1', 100), _e('e2', 60)], splitIds: {'e1', 'e2'});
    expect(find.text('Amounts are in INR, the trip budget currency.'), findsOneWidget);
    expect(_balance('gets back 80.00 INR'), findsOneWidget);
    expect(_balance('owes 80.00 INR'), findsOneWidget);
    expect(find.text('Ravi owes Asha 80.00 INR'), findsOneWidget);
    await tester.tap(find.byKey(const Key('shareSettlement')));
    await tester.pump();
    expect(share.texts.single, contains('Ravi pays Asha INR 80'));
  });

  testWidgets('a missing rate is named with its count and retry asks for rates again', (tester) async {
    await open(
      tester,
      expenses: [_e('e1', 100), _e('e2', 10, currency: 'JPY'), _e('e3', 20, currency: 'JPY')],
      splitIds: {'e1', 'e2', 'e3'},
    );
    expect(
      find.text('Not included: 2 expenses in JPY (no exchange rate right now)'),
      findsOneWidget,
    );
    final before = ratesCalls;
    rates = const {'USD': 1, 'INR': 80, 'JPY': 150};
    await tester.tap(find.byKey(const Key('retryRates')));
    await tester.pumpAndSettle();
    expect(ratesCalls, greaterThan(before));
    expect(find.byKey(const Key('missingRates')), findsNothing);
  });

  testWidgets('expenses without a split are counted', (tester) async {
    await open(tester, expenses: [_e('e1', 100), _e('e2', 40), _e('e3', 5)], splitIds: {'e1'});
    expect(find.text('2 expenses are not split'), findsOneWidget);
  });

  testWidgets('shares a summary; Request via UPI only once a UPI id is saved', (tester) async {
    await open(tester, expenses: [_e('e1', 90)], youPaidIds: {'e1'});
    expect(find.text('Share summary'), findsOneWidget);
    expect(find.text('Request via UPI'), findsNothing);

    await tester.enterText(find.byKey(const Key('upiIdField')), 'not an id');
    await tester.tap(find.byKey(const Key('upiIdSave')));
    await tester.pumpAndSettle();
    expect(find.text('Enter an ID like name@bank'), findsOneWidget);
    expect(find.text('Request via UPI'), findsNothing);

    await tester.enterText(find.byKey(const Key('upiIdField')), 'asha@okbank');
    await tester.tap(find.byKey(const Key('upiIdSave')));
    await tester.pumpAndSettle();
    expect(find.text('Request via UPI'), findsNWidgets(2));

    await tester.tap(find.text('Request via UPI').first);
    await tester.pump();
    expect(share.texts.last, startsWith('Asha pays asha INR 30\nupi://pay?pa=asha@okbank&'));
    expect(share.texts.last, contains('am=30.00&cu=INR'));

    await tester.tap(find.byKey(const Key('shareSettlement')));
    await tester.pump();
    expect(share.texts.last, startsWith('Goa trip: who paid what and who owes whom'));
    expect(share.texts.last, contains('asha paid INR 90'));
    expect(share.texts.last, contains('Ravi pays asha INR 30'));
  });

  testWidgets('settled groups say so', (tester) async {
    await open(tester, expenses: [_e('e1', 100)], splitIds: {});
    await addPerson(tester, 'Asha');
    await addPerson(tester, 'Ravi');
    expect(find.text('No expenses are split yet. Choose who paid when you add an expense.'), findsOneWidget);
  });
  testWidgets('Send request appears only on lines that pay You, and Requests opens from the header', (tester) async {
    await open(tester, expenses: [_e('e1', 90)], youPaidIds: {'e1'});
    // Asha and Ravi owe You: one button per line.
    expect(find.text('Send request'), findsNWidgets(2));
    expect(find.byKey(const Key('openRequests')), findsOneWidget);
    expect(find.text('Requests'), findsOneWidget);
  });

  testWidgets('no Send request when You owe the other person', (tester) async {
    await open(tester, expenses: [_e('e1', 90)], paidByAshaWithYouIds: {'e1'});
    expect(find.text('You owe Asha 45.00 INR'), findsOneWidget);
    expect(find.text('Send request'), findsNothing);
  });
}

/// A balance as spoken: the word, the amount and the currency.
Finder _balance(String spoken) =>
    find.byWidgetPredicate((w) => w is Semantics && w.properties.label == spoken);
