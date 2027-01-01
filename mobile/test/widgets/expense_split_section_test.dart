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
    test('editing an expense keeps a removed payer and sharer', () {
      const gone = SplitPerson(id: 'g', name: 'Gita');
      final draft = ExpenseSplitDraft(
        [SplitPerson.you, ..._people],
        former: const [gone],
        existing: const ExpenseSplit(expenseId: 'e', paidById: 'g', shares: {'g': 1, 'a': 1}),
      );
      expect(draft.paidById, 'g');
      expect(draft.result(), {'g': 1.0, 'a': 1.0});
    });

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

    test('a new expense with people is Everyone, including You; with only You it is not split', () {
      final draft = ExpenseSplitDraft([SplitPerson.you, ..._people], defaultToYou: true);
      expect(draft.isEveryone, isTrue);
      expect(draft.summary(total: 1000, currency: 'INR'), 'You + 3 people, 250 INR each');
      final alone = ExpenseSplitDraft(const [SplitPerson.you], defaultToYou: true);
      expect(alone.isSplit, isFalse);
      expect(alone.result(), isNull);
    });

    test('summary wording for one, two, many, without You, custom and no amount', () {
      final people = [SplitPerson.you, ..._people];
      final d = ExpenseSplitDraft(people, defaultToYou: true);
      expect(d.summary(), 'You + 3 people');
      d.setChosenIds({youPersonId, 'a'});
      expect(d.peopleSummary, 'You + 1 person');
      d.setChosenIds({'a'});
      expect(d.peopleSummary, 'Asha');
      d.setChosenIds({'a', 'r'});
      expect(d.peopleSummary, 'Asha and Ravi');
      d.setChosenIds({'a', 'r', 'm'});
      expect(d.summary(total: 100, currency: 'INR'), 'Asha + 2 people, 33.33 INR each');
      d.setCustom(true);
      expect(d.summary(total: 100, currency: 'INR'), 'Asha + 2 people, custom shares');
    });

    test('everyone except: choosing all but two keeps explicit ids, shares and order', () {
      final people = [
        SplitPerson.you,
        for (var i = 0; i < 30; i++) SplitPerson(id: 'p$i', name: 'P$i'),
      ];
      final d = ExpenseSplitDraft(people, defaultToYou: true);
      final all = {for (final p in people) p.id};
      d.setChosenIds(all.difference({'p3', 'p4'}));
      expect(d.chosen, hasLength(29));
      expect(d.isEveryone, isFalse);
      expect(d.result()!.keys, isNot(contains('p3')));
      expect(d.result()!.values.every((v) => v == 1), isTrue);
    });

    test('choosing people on a not split expense starts a split paid by You; unknown ids are ignored', () {
      final d = ExpenseSplitDraft([SplitPerson.you, ..._people]);
      expect(d.isSplit, isFalse);
      d.setChosenIds({'a', 'nope'});
      expect(d.paidById, youPersonId);
      expect(d.chosen, {'a'});
    });

    test('people who stay keep their custom share when the choice changes', () {
      final d = ExpenseSplitDraft([SplitPerson.you, ..._people], defaultToYou: true)
        ..setCustom(true)
        ..setShare('a', 3)
        ..setChosenIds({'a', 'r'});
      expect(d.result(), {'a': 3.0, 'r': 1.0});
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
      List<String> names = const [],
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
      if (names.isNotEmpty) await repo.addPeople(userId: 'u1', tripId: 't1', names: names);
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

    Future<void> openChooser(WidgetTester tester) async {
      await tester.ensureVisible(find.byKey(const Key('choosePeople')));
      await tester.tap(find.byKey(const Key('choosePeople')));
      await tester.pumpAndSettle();
    }

    testWidgets('with only You the expense is not split until people are chosen', (tester) async {
      await open(tester);
      expect(find.byKey(const Key('paidBy')), findsOneWidget);
      expect(find.text('Not split'), findsOneWidget);
      expect(find.byKey(const Key('splitSummary')), findsNothing);
      await submit(tester);
      expect(adapter.to('/trips/t1/expenses'), hasLength(1));
      expect((await SplitRepository().load(userId: 'u1', tripId: 't1')).splits, isEmpty);
    });

    testWidgets('people are added right in the form, with no setup on the split screen', (tester) async {
      await open(tester);
      await tester.ensureVisible(find.byKey(const Key('startSplit')));
      await tester.tap(find.byKey(const Key('startSplit')));
      await tester.pumpAndSettle();
      // You are already selected; add two people by typing.
      await tester.enterText(find.byKey(const Key('peopleSearch')), 'Asha');
      await tester.pump();
      await tester.tap(find.byKey(const Key('addPersonRow')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('peopleSearch')), 'Ravi');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chooserDone')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('splitSummary')), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(1), '300');
      await tester.pump();
      expect(find.text('You + 2 people, 100 INR each'), findsOneWidget);
      expect(find.text('Everyone'), findsOneWidget);
      await submit(tester);
      final split = await SplitRepository().load(userId: 'u1', tripId: 't1');
      expect(split.people.map((p) => p.name), ['You', 'Asha', 'Ravi']);
      final entry = split.splits['e9']!;
      expect(entry.paidById, youPersonId);
      expect(entry.shares.keys, split.people.map((p) => p.id));
    });

    testWidgets('default is Everyone including You, with a one-line summary, equal split saved', (tester) async {
      await open(tester, people: _people.take(2).toList());
      expect(find.byKey(const Key('paidBy')), findsOneWidget);
      expect(find.byKey(const Key('splitWithValue')), findsOneWidget);
      expect(find.text('Everyone'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(1), '300');
      await tester.pump();
      expect(find.text('You + 2 people, 100 INR each'), findsOneWidget);
      // No checkbox per person in the form itself.
      expect(find.byType(CheckboxListTile), findsNothing);
      await submit(tester);
      final split = await SplitRepository().load(userId: 'u1', tripId: 't1');
      final entry = split.splits['e9']!;
      expect(entry.paidById, youPersonId);
      expect(entry.shares.keys, [youPersonId, ...split.people.skip(1).map((p) => p.id)]);
      expect(entry.shares.values, [1.0, 1.0, 1.0]);
    });

    testWidgets('the summary line has a semantics label', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, people: _people.take(2).toList());
      await tester.enterText(find.byType(TextFormField).at(1), '300');
      await tester.pump();
      expect(
        find.bySemanticsLabel(RegExp(r'Split with everyone\. You \+ 2 people, 100 INR each')),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('with 30 people the form stays one line and the chooser is a list', (tester) async {
      await open(tester, names: [for (var i = 1; i <= 30; i++) 'Friend $i']);
      expect(find.byType(CheckboxListTile), findsNothing);
      expect(find.text('You + 30 people'), findsOneWidget);
      tester.view.physicalSize = const Size(800, 700);
      await tester.pump();
      await openChooser(tester);
      // Only the visible rows are built.
      expect(find.byType(CheckboxListTile).evaluate().length, lessThan(31));
      await tester.enterText(find.byKey(const Key('peopleSearch')), 'friend 27');
      await tester.pump();
      expect(find.byType(CheckboxListTile), findsOneWidget);
    });

    testWidgets('everyone except: the stored shares are the explicit participants', (tester) async {
      await open(tester, names: ['Asha', 'Ravi', 'Meena', 'Joy']);
      await openChooser(tester);
      await tester.tap(find.byKey(const Key('exceptSwitch')));
      await tester.pumpAndSettle();
      final people = (await SplitRepository().load(userId: 'u1', tripId: 't1')).people;
      await tester.tap(find.byKey(Key('pick_${people[2].id}')));
      await tester.pump();
      await tester.tap(find.byKey(Key('pick_${people[4].id}')));
      await tester.pump();
      expect(find.text('Everyone except 2: 3 of 5 take part'), findsOneWidget);
      await tester.tap(find.byKey(const Key('chooserDone')));
      await tester.pumpAndSettle();
      expect(find.text('Chosen people'), findsOneWidget);
      await submit(tester);
      final entry = (await SplitRepository().load(userId: 'u1', tripId: 't1')).splits['e9']!;
      expect(entry.shares.keys, [people[0].id, people[1].id, people[3].id]);
    });

    testWidgets('Paid by uses the searchable sheet and custom shares are saved as ratios', (tester) async {
      await open(tester, people: _people.take(2).toList());
      await tester.tap(find.byKey(const Key('paidBy')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('peopleSearch')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('peopleSearch')), 'rav');
      await tester.pump();
      await tester.tap(find.text('Ravi').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('mode_shares')));
      await tester.tap(find.byKey(const Key('mode_shares')));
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

    testWidgets('with more than 6 people custom shares open in a scrollable sheet', (tester) async {
      await open(tester, names: [for (var i = 1; i <= 9; i++) 'P$i']);
      await tester.ensureVisible(find.byKey(const Key('mode_shares')));
      await tester.tap(find.byKey(const Key('mode_shares')));
      await tester.pumpAndSettle();
      expect(find.byType(TextFormField), findsNWidgets(3)); // title, amount, currency only
      await tester.ensureVisible(find.byKey(const Key('customizeAmounts')));
      await tester.tap(find.byKey(const Key('customizeAmounts')));
      await tester.pumpAndSettle();
      final you = find.byKey(const Key('share_$youPersonId'));
      expect(you, findsOneWidget);
      await tester.enterText(you, '3');
      await tester.tap(find.byKey(const Key('customDone')));
      await tester.pumpAndSettle();
      await submit(tester);
      final entry = (await SplitRepository().load(userId: 'u1', tripId: 't1')).splits['e9']!;
      expect(entry.shares[youPersonId], 3);
      expect(entry.shares, hasLength(10));
    });

    testWidgets('You can be left out of the split', (tester) async {
      await open(tester, people: _people.take(2).toList());
      await openChooser(tester);
      await tester.tap(find.byKey(const Key('pick_$youPersonId')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('chooserDone')));
      await tester.pumpAndSettle();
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
      await tester.tap(find.byKey(const Key('pick_none')));
      await tester.pumpAndSettle();
      await submit(tester);
      expect(adapter.to('/trips/t1/expenses'), hasLength(1));
      expect((await SplitRepository().load(userId: 'u1', tripId: 't1')).splits, isEmpty);
    });

    testWidgets('choosing nobody is not possible: Done is disabled', (tester) async {
      await open(tester, people: _people.take(2).toList());
      await openChooser(tester);
      await tester.tap(find.byKey(const Key('clearAll')));
      await tester.pump();
      final done = tester.widget<FilledButton>(find.byKey(const Key('chooserDone')));
      expect(done.onPressed, isNull);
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

    Future<List<SplitPerson>> typeAmountAndMode(WidgetTester tester, String mode) async {
      await tester.enterText(find.byType(TextFormField).at(1), '300');
      await tester.pump();
      await tester.ensureVisible(find.byKey(Key('mode_$mode')));
      await tester.tap(find.byKey(Key('mode_$mode')));
      await tester.pumpAndSettle();
      return (await SplitRepository().load(userId: 'u1', tripId: 't1')).people;
    }

    Future<void> tapAdd(WidgetTester tester) async {
      await tester.enterText(find.byType(TextFormField).at(0), 'Dinner');
      await tester.ensureVisible(find.text('Add expense').last);
      await tester.tap(find.text('Add expense').last);
      await tester.pumpAndSettle();
    }

    testWidgets('percent: fields start equal, the left line is live, a wrong sum blocks saving', (tester) async {
      await open(tester, people: _people.take(2).toList());
      final people = await typeAmountAndMode(tester, 'percent');
      expect(find.text('All 100% assigned'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('percent_$youPersonId')), '50');
      await tester.enterText(find.byKey(Key('percent_${people[1].id}')), '30');
      await tester.pump();
      expect(find.byKey(const Key('leftToAssign')), findsOneWidget);
      expect(find.text('13.33% too much'), findsOneWidget);
      await tapAdd(tester);
      expect(find.text('Percentages add up to 113.33. They need to add up to 100.'), findsOneWidget);
      expect(adapter.to('/trips/t1/expenses'), isEmpty);
      await tester.enterText(find.byKey(Key('percent_${people[2].id}')), '20');
      await tester.pump();
      expect(find.text('All 100% assigned'), findsOneWidget);
      await tapAdd(tester);
      final entry = (await SplitRepository().load(userId: 'u1', tripId: 't1')).splits['e9']!;
      expect(entry.mode, SplitMode.percent);
      expect(entry.shares, {youPersonId: 50.0, people[1].id: 30.0, people[2].id: 20.0});
    });

    testWidgets('exact: amounts must add up to the total, saved as percentages of it', (tester) async {
      await open(tester, people: _people.take(2).toList());
      final people = await typeAmountAndMode(tester, 'exact');
      expect(find.text('All 300.00 INR assigned'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('exact_$youPersonId')), '150');
      await tester.enterText(find.byKey(Key('exact_${people[2].id}')), '40');
      await tester.pump();
      expect(find.text('10.00 INR left to assign'), findsOneWidget);
      await tapAdd(tester);
      expect(
        find.text('Amounts add up to 290.00 but this expense is 300.00 (10.00 left to assign).'),
        findsOneWidget,
      );
      expect(adapter.to('/trips/t1/expenses'), isEmpty);
      await tester.enterText(find.byKey(Key('exact_${people[2].id}')), '50');
      await tester.pump();
      await tapAdd(tester);
      final entry = (await SplitRepository().load(userId: 'u1', tripId: 't1')).splits['e9']!;
      expect(entry.mode, SplitMode.exact);
      expect(entry.shares[youPersonId], 50);
      expect(entry.shares[people[1].id], closeTo(33.333333, 1e-6));
      expect(entry.shares[people[2].id], closeTo(16.666667, 1e-6));
    });

    testWidgets('several payers: amounts must add up, saved as parts with the largest as paidBy', (tester) async {
      await open(tester, people: _people.take(2).toList());
      await tester.enterText(find.byType(TextFormField).at(1), '300');
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('severalPayers')));
      await tester.tap(find.byKey(const Key('severalPayers')));
      await tester.pumpAndSettle();
      final people = (await SplitRepository().load(userId: 'u1', tripId: 't1')).people;
      expect(find.text('Several people'), findsOneWidget);
      expect(find.text('All 300.00 INR accounted for (0.00 INR left to assign)'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('payer_$youPersonId')), '100');
      await tester.pump();
      expect(find.text('200.00 INR left to assign'), findsOneWidget);
      // Add stays disabled, with the reason shown, until the amounts balance.
      expect(
        tester.widget<Text>(find.byKey(const Key('splitProblem'))).data,
        'The amounts paid add up to 100.00 but this expense is 300.00 (200.00 left to assign).',
      );
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Add expense')).onPressed, isNull);
      await tester.enterText(find.byKey(Key('payer_${people[1].id}')), '200');
      await tester.pump();
      expect(find.byKey(const Key('splitProblem')), findsNothing);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Add expense')).onPressed, isNotNull);
      await tapAdd(tester);
      final entry = (await SplitRepository().load(userId: 'u1', tripId: 't1')).splits['e9']!;
      expect(entry.paidById, people[1].id);
      expect(entry.payers![youPersonId], closeTo(33.333333, 1e-6));
      expect(entry.payers![people[1].id], closeTo(66.666667, 1e-6));
    });
  });

  test('prefs of a split are keyed by account and trip', () async {
    setUpStorage();
    await SplitRepository().addPerson(userId: 'u1', tripId: 't1', name: 'A');
    expect((await SharedPreferences.getInstance()).containsKey(tripSplitKey('u1', 't1')), isTrue);
  });
  group('ExpenseSplitDraft modes', () {
    const people = [SplitPerson.you, SplitPerson(id: 'a', name: 'Asha'), SplitPerson(id: 'r', name: 'Ravi')];

    test('an old single-payer expense opens as Equal or Shares exactly as before', () {
      final equal = ExpenseSplitDraft(
        people,
        existing: const ExpenseSplit(expenseId: 'e', paidById: 'a', shares: {'a': 1, 'r': 1}),
      );
      expect(equal.mode, SplitMode.equal);
      expect(equal.custom, isFalse);
      expect(equal.severalPayers, isFalse);
      final shares = ExpenseSplitDraft(
        people,
        existing: const ExpenseSplit(expenseId: 'e', paidById: 'a', shares: {'a': 2, 'r': 1}),
      );
      expect(shares.mode, SplitMode.shares);
      expect(shares.result(), {'a': 2.0, 'r': 1.0});
      expect(shares.build()!.payers, isNull);
    });

    test('an exact split and several payers reopen as amounts of the current total', () {
      final draft = ExpenseSplitDraft(
        people,
        existing: const ExpenseSplit(
          expenseId: 'e',
          paidById: 'a',
          shares: {'a': 25, 'r': 75},
          mode: SplitMode.exact,
          payers: {'a': 60, youPersonId: 40},
        ),
        total: 200,
      );
      expect(draft.mode, SplitMode.exact);
      expect(draft.typedOf('a'), 50);
      expect(draft.typedOf('r'), 150);
      expect(draft.severalPayers, isTrue);
      expect(draft.payerAmountOf('a'), 120);
      expect(draft.payerAmountOf(youPersonId), 80);
      expect(draft.validate(total: 200), isNull);
    });

    test('a percent split reopens with its percentages', () {
      final draft = ExpenseSplitDraft(
        people,
        existing: const ExpenseSplit(expenseId: 'e', paidById: 'a', shares: {'a': 70, 'r': 30}, mode: SplitMode.percent),
      );
      expect(draft.typedOf('a'), 70);
      expect(draft.typedOf('r'), 30);
      expect(draft.leftToAssignText(), 'All 100% assigned');
    });

    test('exact mode without an amount asks for it first', () {
      final draft = ExpenseSplitDraft(people, defaultToYou: true)..setMode(SplitMode.exact);
      expect(draft.validate(), 'Enter the expense amount first.');
    });

    test('turning several payers off keeps the largest payer', () {
      final draft = ExpenseSplitDraft(people, defaultToYou: true)
        ..setSeveralPayers(true, total: 100)
        ..setPayerAmount(youPersonId, 30)
        ..setPayerAmount('r', 70)
        ..setSeveralPayers(false);
      expect(draft.paidById, 'r');
      expect(draft.build(total: 100)!.payers, isNull);
    });
  });
}
