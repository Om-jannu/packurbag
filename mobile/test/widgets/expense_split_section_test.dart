import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/data/local_vault.dart';
import 'package:packurbag/data/repositories/expense_receipts_repository.dart';
import 'package:packurbag/data/repositories/expense_repository.dart';
import 'package:packurbag/data/repositories/trips_cache_repository.dart';
import 'package:packurbag/data/split_models.dart';
import 'package:packurbag/data/split_repository.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/providers/currency_providers.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/providers/trip_providers.dart';
import 'package:packurbag/services/notification_service.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/widgets/expense_form_sheet.dart';
import 'package:packurbag/widgets/expense_split_section.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_api.dart';

class _NoReceipts extends ExpenseReceiptsRepository {
  _NoReceipts() : super(LocalVault());
  @override
  Future<List<String>> fetchReceiptPhotos({required String userId, required String expenseId}) async =>
      const [];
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

class _Notifications extends NotificationService {
  _Notifications() : super(supported: false);
  final alerts = <int>[];
  @override
  Future<bool> areNotificationsEnabled() async => true;
  @override
  Future<bool> showBudgetAlert({
    required String tripId,
    required String tripTitle,
    required int percent,
    required double spent,
    required double budget,
    required String currency,
    required bool partial,
  }) async {
    alerts.add(percent);
    return true;
  }
}

const _people = [SplitPerson(id: 'a', name: 'Asha'), SplitPerson(id: 'r', name: 'Ravi'), SplitPerson(id: 'm', name: 'Mina')];

void main() {
  group('ExpenseSplitDraft', () {
    test('not split by default for an existing expense', () {
      final draft = ExpenseSplitDraft(_people);
      expect(draft.result(), isNull);
      expect(draft.validate(), isNull);
    });

    test('a new expense defaults to paid by You, equal between everyone including You', () {
      final draft = ExpenseSplitDraft([SplitPerson.you, ..._people], defaultToYou: true);
      expect(draft.paidById, youPersonId);
      expect(draft.result(), {youPersonId: 1.0, 'a': 1.0, 'r': 1.0, 'm': 1.0});
    });

    test('You can be unticked and someone else can pay', () {
      final draft = ExpenseSplitDraft([SplitPerson.you, ..._people], defaultToYou: true)
        ..setChosen(youPersonId, false)
        ..setPaidBy('a');
      expect(draft.result(), {'a': 1.0, 'r': 1.0, 'm': 1.0});
      expect(draft.paidById, 'a');
    });

    test('choosing a payer selects everyone equally', () {
      final draft = ExpenseSplitDraft(_people)..setPaidBy('a');
      expect(draft.result(), {'a': 1.0, 'r': 1.0, 'm': 1.0});
      expect(draft.custom, isFalse);
    });

    test('nobody chosen is invalid', () {
      final draft = ExpenseSplitDraft(_people)
        ..setPaidBy('a')
        ..setChosen('a', false)
        ..setChosen('r', false)
        ..setChosen('m', false);
      expect(draft.validate(), 'Choose who shares this expense.');
    });

    test('custom shares and turning custom off resets to equal', () {
      final draft = ExpenseSplitDraft(_people)
        ..setPaidBy('a')
        ..setCustom(true)
        ..setShare('a', 2);
      expect(draft.result()!['a'], 2);
      draft.setShare('r', 0);
      expect(draft.validate(), 'Each share must be a number above 0.');
      draft.setCustom(false);
      expect(draft.result(), {'a': 1.0, 'r': 1.0, 'm': 1.0});
    });

    test('an existing unequal split opens in custom mode', () {
      final draft = ExpenseSplitDraft(
        _people,
        existing: const ExpenseSplit(expenseId: 'e', paidById: 'r', shares: {'a': 2, 'r': 1}),
      );
      expect(draft.paidById, 'r');
      expect(draft.custom, isTrue);
      expect(draft.chosen, {'a', 'r'});
    });
  });

  group('in the expense form', () {
    late FakeAdapter adapter;
    late _Notifications notifications;

    Future<void> open(
      WidgetTester tester, {
      List<SplitPerson> people = const [],
      Trip? trip,
      double createdAmount = 100,
    }) async {
      setUpStorage(secure: storedTokens());
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = SplitRepository();
      for (final p in people) {
        await repo.addPerson(userId: 'u1', tripId: 't1', name: p.name);
      }
      adapter = FakeAdapter((o) async => json(200, {
            'success': true,
            'data': {
              '_id': 'e9',
              'title': 'x',
              'amount': createdAmount,
              'currency': 'INR',
              'date': '2030-01-02T12:00:00.000Z',
            },
          }));
      notifications = _Notifications();
      final theTrip = trip ??
          Trip(
            id: 't1',
            title: 'Goa',
            destination: 'Goa',
            startDate: DateTime.utc(2030, 1, 1),
            endDate: DateTime.utc(2030, 1, 5),
          );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tripsProvider('u1').overrideWith(() => _Trips([theTrip])),
            tripsCacheRepositoryProvider.overrideWithValue(_NoCache()),
            expenseRepositoryProvider.overrideWithValue(
              ExpenseRepository(ApiClient.forTesting(adapter: adapter)),
            ),
            expenseReceiptsRepositoryProvider.overrideWithValue(_NoReceipts()),
            notificationServiceProvider.overrideWithValue(notifications),
            usdRatesProvider.overrideWith((ref) async => const {'INR': 80, 'USD': 1}),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => showExpenseFormSheet(
                    context,
                    userId: 'u1',
                    tripId: 't1',
                    defaultCurrency: 'INR',
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      // The trips are already loaded when a user adds an expense.
      await ProviderScope.containerOf(tester.element(find.text('Open')))
          .read(tripsProvider('u1').future);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    Future<void> submit(WidgetTester tester) async {
      await tester.enterText(find.byType(TextFormField).at(0), 'Dinner');
      await tester.enterText(find.byType(TextFormField).at(1), '300');
      await tester.ensureVisible(find.text('Add expense').last);
      await tester.tap(find.text('Add expense').last);
      await tester.pumpAndSettle();
    }

    testWidgets('hidden when nobody but You is in the group', (tester) async {
      await open(tester);
      expect(find.byKey(const Key('paidBy')), findsNothing);
    });

    testWidgets('shown with two people, equal split saved through the repository', (tester) async {
      await open(tester, people: _people.take(2).toList());
      expect(find.byKey(const Key('paidBy')), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(1), '300');
      await tester.pump();
      // Paid by You by default; 300 shared equally by You, Asha and Ravi.
      expect(find.text('100.00 INR'), findsNWidgets(3));
      await submit(tester);
      final split = await SplitRepository().load(userId: 'u1', tripId: 't1');
      final entry = split.splits['e9']!;
      expect(entry.paidById, youPersonId);
      expect(entry.shares.keys, [youPersonId, ...split.people.skip(1).map((p) => p.id)]);
      expect(entry.shares.values, [1.0, 1.0, 1.0]);
    });

    testWidgets('custom shares are saved as ratios', (tester) async {
      await open(tester, people: _people.take(2).toList());
      await tester.tap(find.byKey(const Key('paidBy')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ravi').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('customShares')));
      await tester.tap(find.byKey(const Key('customShares')));
      await tester.pumpAndSettle();
      final people = (await SplitRepository().load(userId: 'u1', tripId: 't1')).people;
      await tester.enterText(find.byKey(Key('share_${people[0].id}')), '2');
      await tester.pump();
      await submit(tester);
      final entry = (await SplitRepository().load(userId: 'u1', tripId: 't1')).splits['e9']!;
      expect(entry.shares[youPersonId], 2);
      expect(entry.shares[people[1].id], 1);
      expect(entry.shares[people[2].id], 1);
      expect(entry.paidById, people[2].id);
    });

    testWidgets('You can be left out of the split', (tester) async {
      await open(tester, people: _people.take(2).toList());
      await tester.ensureVisible(find.byKey(const Key('splitWith_$youPersonId')));
      await tester.tap(find.byKey(const Key('splitWith_$youPersonId')));
      await tester.pump();
      await submit(tester);
      final split = await SplitRepository().load(userId: 'u1', tripId: 't1');
      final entry = split.splits['e9']!;
      expect(entry.paidById, youPersonId);
      expect(entry.shares.containsKey(youPersonId), isFalse);
      expect(entry.shares, hasLength(2));
    });

    testWidgets('an expense chosen as Not split saves no split', (tester) async {
      await open(tester, people: _people.take(2).toList());
      await tester.tap(find.byKey(const Key('paidBy')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not split').last);
      await tester.pumpAndSettle();
      await submit(tester);
      expect(adapter.to('/trips/t1/expenses'), hasLength(1));
      expect((await SplitRepository().load(userId: 'u1', tripId: 't1')).splits, isEmpty);
    });

    testWidgets('choosing nobody blocks saving with a message', (tester) async {
      await open(tester, people: _people.take(2).toList());
      await tester.tap(find.byKey(const Key('paidBy')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Asha').last);
      await tester.pumpAndSettle();
      for (final p in (await SplitRepository().load(userId: 'u1', tripId: 't1')).people) {
        await tester.tap(find.byKey(Key('splitWith_${p.id}')));
        await tester.pump();
      }
      await submit(tester);
      expect(adapter.to('/trips/t1/expenses'), isEmpty);
      expect(find.text('Choose who shares this expense.'), findsOneWidget);
    });

    testWidgets('saving an expense that crosses 80 percent of the budget alerts once', (tester) async {
      final trip = Trip(
        id: 't1',
        title: 'Goa',
        destination: 'Goa',
        startDate: DateTime.utc(2030, 1, 1),
        endDate: DateTime.utc(2030, 1, 5),
        budgetAmount: 1000,
        budgetCurrency: 'INR',
      );
      await open(tester, trip: trip, createdAmount: 850);
      await submit(tester);
      await tester.pumpAndSettle();
      expect(notifications.alerts, [80]);
    });

    testWidgets('an expense under 80 percent does not alert', (tester) async {
      final trip = Trip(
        id: 't1',
        title: 'Goa',
        destination: 'Goa',
        startDate: DateTime.utc(2030, 1, 1),
        endDate: DateTime.utc(2030, 1, 5),
        budgetAmount: 1000,
        budgetCurrency: 'INR',
      );
      await open(tester, trip: trip, createdAmount: 100);
      await submit(tester);
      await tester.pumpAndSettle();
      expect(notifications.alerts, isEmpty);
    });
  });

  test('prefs of a split are keyed by account and trip', () async {
    setUpStorage();
    await SplitRepository().addPerson(userId: 'u1', tripId: 't1', name: 'A');
    expect((await SharedPreferences.getInstance()).containsKey(tripSplitKey('u1', 't1')), isTrue);
  });
}
