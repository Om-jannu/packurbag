import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/split_models.dart';
import 'package:packurbag/data/split_repository.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/widgets/expense_split_section.dart';
import 'package:packurbag/widgets/people_chooser_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SplitRepository repo;
  late ExpenseSplitDraft draft;

  Future<void> open(
    WidgetTester tester, {
    int people = 0,
    bool payer = false,
    bool split = true,
    List<int> recent = const [],
  }) async {
    SharedPreferences.setMockInitialValues({});
    repo = SplitRepository();
    final group = people == 0
        ? const TripSplit()
        : (await repo.addPeople(
            userId: 'u',
            tripId: 't',
            names: [for (var i = 1; i <= people; i++) 'Friend $i'],
          ))
            .split;
    draft = ExpenseSplitDraft(
      group.people,
      defaultToYou: split,
      recentIds: [for (final i in recent) group.people[i].id],
      onAddPeople: (names) => repo.addPeople(userId: 'u', tripId: 't', names: names),
    );
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () =>
                  payer ? showPayerChooserSheet(context, draft) : showPeopleChooserSheet(context, draft),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  String status(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('chooserStatus'))).data!;

  testWidgets('starts with everyone selected, shown as removable chips', (tester) async {
    await open(tester, people: 3);
    expect(status(tester), '4 of 4 selected');
    expect(find.byType(InputChip), findsNWidgets(4));
    final id = draft.people[1].id;
    await tester.tap(find.byTooltip('Remove Friend 1 from the split'));
    await tester.pump();
    expect(status(tester), '3 of 4 selected');
    expect(find.byKey(Key('chip_$id')), findsNothing);
    expect(tester.widget<CheckboxListTile>(find.byKey(Key('pick_$id'))).value, isFalse);
  });

  testWidgets('search filters the list and Select all / Clear act on what is shown', (tester) async {
    await open(tester, people: 12);
    await tester.tap(find.byKey(const Key('clearAll')));
    await tester.pump();
    expect(status(tester), '0 of 13 selected');
    await tester.enterText(find.byKey(const Key('peopleSearch')), 'friend 1');
    await tester.pump();
    // Friend 1, Friend 10, 11 and 12.
    expect(find.byType(CheckboxListTile), findsNWidgets(4));
    await tester.tap(find.byKey(const Key('selectAll')));
    await tester.pump();
    expect(status(tester), '4 of 13 selected');
    await tester.tap(find.byKey(const Key('clearAll')));
    await tester.pump();
    expect(status(tester), '0 of 13 selected');
    await tester.tap(find.byKey(const Key('selectAll')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('chooserDone')));
    await tester.pumpAndSettle();
    expect(draft.chosen, hasLength(4));
  });

  testWidgets('a name that does not exist is added on the spot and selected', (tester) async {
    await open(tester, people: 2);
    await tester.tap(find.byKey(const Key('clearAll')));
    await tester.pump();
    await tester.enterText(find.byKey(const Key('peopleSearch')), '  Zed   Z ');
    await tester.pump();
    expect(find.text('Add "Zed Z"'), findsOneWidget);
    await tester.tap(find.byKey(const Key('addPersonRow')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('addPersonRow')), findsNothing);
    expect(status(tester), '1 of 4 selected');
    expect(find.widgetWithText(InputChip, 'Zed Z'), findsOneWidget);
    final saved = await repo.load(userId: 'u', tripId: 't');
    expect(saved.people.map((p) => p.name), contains('Zed Z'));
  });

  testWidgets('the keyboard action adds the typed name; an existing name offers no Add row', (tester) async {
    await open(tester, people: 1);
    await tester.enterText(find.byKey(const Key('peopleSearch')), 'FRIEND 1');
    await tester.pump();
    expect(find.byKey(const Key('addPersonRow')), findsNothing);
    await tester.enterText(find.byKey(const Key('peopleSearch')), 'Kim');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect((await repo.load(userId: 'u', tripId: 't')).people.map((p) => p.name), ['You', 'Friend 1', 'Kim']);
  });

  testWidgets('several names typed in the search box offer one Add row', (tester) async {
    await open(tester, people: 0);
    await tester.enterText(find.byKey(const Key('peopleSearch')), 'Asha, Ravi');
    await tester.pump();
    expect(find.text('Add 2 people'), findsOneWidget);
  });

  testWidgets('Add several people: commas, semicolons and new lines, skips repeats', (tester) async {
    await open(tester, people: 1);
    await tester.tap(find.byKey(const Key('addSeveral')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('bulkAddField')),
      'Asha, Ravi;\nMeena, asha, friend 1, ,',
    );
    await tester.tap(find.byKey(const Key('bulkAddButton')));
    await tester.pumpAndSettle();
    expect(find.text('Added 3 people. 1 already in the group.'), findsOneWidget);
    expect((await repo.load(userId: 'u', tripId: 't')).people.map((p) => p.name),
        ['You', 'Friend 1', 'Asha', 'Ravi', 'Meena']);
    expect(status(tester), '5 of 5 selected');
  });

  testWidgets('Add several people reports names that do not fit the limit', (tester) async {
    await open(tester, people: 49);
    await tester.tap(find.byKey(const Key('addSeveral')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('bulkAddField')), 'A1, A2, A3');
    await tester.tap(find.byKey(const Key('bulkAddButton')));
    await tester.pumpAndSettle();
    expect(find.text('Added 1 person. 2 not added: up to 50 people.'), findsOneWidget);
    expect(draft.addedCount, 50);
  });

  testWidgets('everyone except: pick the two who are out of 30, result is explicit ids', (tester) async {
    await open(tester, people: 30);
    await tester.tap(find.byKey(const Key('exceptSwitch')));
    await tester.pumpAndSettle();
    expect(status(tester), 'Everyone except 0: 31 of 31 take part');
    await tester.enterText(find.byKey(const Key('peopleSearch')), 'friend 7');
    await tester.pump();
    await tester.tap(find.byKey(Key('pick_${draft.people[7].id}')));
    await tester.enterText(find.byKey(const Key('peopleSearch')), 'friend 9');
    await tester.pump();
    await tester.tap(find.byKey(Key('pick_${draft.people[9].id}')));
    await tester.pump();
    expect(find.widgetWithText(InputChip, 'Not Friend 7'), findsOneWidget);
    expect(status(tester), 'Everyone except 2: 29 of 31 take part');
    await tester.tap(find.byKey(const Key('chooserDone')));
    await tester.pumpAndSettle();
    expect(draft.chosen, hasLength(29));
    expect(draft.chosen, isNot(contains(draft.people[7].id)));
    expect(draft.chosen, isNot(contains(draft.people[9].id)));
    expect(draft.chosen, contains(youPersonId));
    expect(draft.result()!.values.every((v) => v == 1), isTrue);
  });

  testWidgets('switching everyone-except off keeps the same people taking part', (tester) async {
    await open(tester, people: 3);
    await tester.tap(find.byKey(Key('pick_${draft.people[1].id}')));
    await tester.pump();
    expect(status(tester), '3 of 4 selected');
    await tester.tap(find.byKey(const Key('exceptSwitch')));
    await tester.pump();
    expect(status(tester), 'Everyone except 1: 3 of 4 take part');
    await tester.tap(find.byKey(const Key('exceptSwitch')));
    await tester.pump();
    expect(status(tester), '3 of 4 selected');
  });

  testWidgets('You first, then recently used people, then the rest', (tester) async {
    await open(tester, people: 5, payer: true, recent: const [4, 2]);
    final ids = draft.people.map((p) => p.id).toList();
    final y = [
      for (final id in [youPersonId, ids[4], ids[2], ids[1], ids[3], ids[5]])
        tester.getTopLeft(find.byKey(Key('pick_$id'))).dy,
    ];
    expect(y, [...y]..sort());
    expect(y.toSet(), hasLength(6));
  });

  testWidgets('Paid by: search, pick one person, or Not split', (tester) async {
    await open(tester, people: 3, payer: true);
    expect(find.byKey(const Key('pick_none')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('peopleSearch')), 'friend 2');
    await tester.pump();
    await tester.tap(find.byKey(Key('pick_${draft.people[2].id}')));
    await tester.pumpAndSettle();
    expect(draft.paidById, draft.people[2].id);
    expect(find.byKey(const Key('peopleSearch')), findsNothing);
  });

  testWidgets('Paid by can add a new person who becomes the payer', (tester) async {
    await open(tester, people: 1, payer: true);
    await tester.enterText(find.byKey(const Key('peopleSearch')), 'Newbie');
    await tester.pump();
    await tester.tap(find.byKey(const Key('addPersonRow')));
    await tester.pumpAndSettle();
    expect(draft.person(draft.paidById!)!.name, 'Newbie');
  });

  testWidgets('the sheet shrinks with the keyboard and rows are at least 48 dp', (tester) async {
    await open(tester, people: 10);
    final before = tester.getSize(find.byType(ListView)).height;
    tester.view.viewInsets = const FakeViewPadding(bottom: 400);
    await tester.pumpAndSettle();
    final after = tester.getSize(find.byType(ListView)).height;
    expect(after, lessThan(before));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byKey(Key('pick_${draft.people[1].id}'))).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(find.byKey(const Key('chooserDone'))).height, greaterThanOrEqualTo(48));
  });

  testWidgets('Clear leaves nobody selected and Done says to choose someone', (tester) async {
    await open(tester, people: 2);
    await tester.tap(find.byKey(const Key('clearAll')));
    await tester.pump();
    expect(status(tester), '0 of 3 selected');
    expect(find.byType(InputChip), findsNothing);
    for (final box in tester.widgetList<CheckboxListTile>(find.byType(CheckboxListTile))) {
      expect(box.value, isFalse);
    }
    final done = tester.widget<FilledButton>(find.byKey(const Key('chooserDone')));
    expect(done.onPressed, isNull);
    expect(find.text('Choose at least one person'), findsOneWidget);
  });

  testWidgets('while a search is typed the buttons say they only act on the shown people', (tester) async {
    await open(tester, people: 12);
    expect(find.text('Clear'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('peopleSearch')), 'friend 1');
    await tester.pump();
    expect(find.text('Clear shown'), findsOneWidget);
    expect(find.text('Select shown'), findsOneWidget);
    expect(find.text('Clear'), findsNothing);
    // Clearing the shown people leaves the others selected, which the status line says.
    await tester.tap(find.byKey(const Key('clearAll')));
    await tester.pump();
    expect(status(tester), '9 of 13 selected');
  });

  testWidgets('in except mode Clear removes every exclusion and the status says everyone takes part', (tester) async {
    await open(tester, people: 2);
    await tester.tap(find.byKey(const Key('exceptSwitch')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('clearAll')));
    await tester.pump();
    expect(status(tester), 'Everyone except 0: 3 of 3 take part');
  });

  group('focus', () {
    testWidgets('the keyboard does not come back after the chooser closes', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final group = (await SplitRepository().addPeople(userId: 'u', tripId: 't', names: ['Asha'])).split;
      final localDraft = ExpenseSplitDraft(group.people, defaultToYou: true);
      final field = FocusNode();
      addTearDown(field.dispose);
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  TextField(key: const Key('amount'), focusNode: field),
                  TextButton(
                    key: const Key('openChooser'),
                    onPressed: () => showPeopleChooserSheet(context, localDraft),
                    child: const Text('Open'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('amount')));
      await tester.pump();
      expect(field.hasPrimaryFocus, isTrue);
      await tester.tap(find.byKey(const Key('openChooser')));
      await tester.pumpAndSettle();
      expect(field.hasFocus, isFalse);
      await tester.tap(find.byKey(const Key('chooserDone')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chooserDone')), findsNothing);
      expect(field.hasFocus, isFalse);
      expect(FocusManager.instance.primaryFocus?.context?.widget, isNot(isA<EditableText>()));
    });

    testWidgets('the payer chooser also leaves nothing focused', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final group = (await SplitRepository().addPeople(userId: 'u', tripId: 't', names: ['Asha'])).split;
      final localDraft = ExpenseSplitDraft(group.people, defaultToYou: true);
      final field = FocusNode();
      addTearDown(field.dispose);
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  TextField(key: const Key('amount'), focusNode: field),
                  TextButton(
                    key: const Key('openPayer'),
                    onPressed: () => showPayerChooserSheet(context, localDraft),
                    child: const Text('Open'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('amount')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('openPayer')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('pick_none')));
      await tester.pumpAndSettle();
      expect(field.hasFocus, isFalse);
    });
  });

  group('amounts paid sheet', () {
    testWidgets('Done stays disabled with the reason until the amounts add up', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final group = (await SplitRepository().addPeople(userId: 'u', tripId: 't', names: ['Asha'])).split;
      final localDraft = ExpenseSplitDraft(group.people, defaultToYou: true)
        ..setSeveralPayers(true, total: 300);
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showPayerAmountsSheet(context, localDraft, amount: () => 300, currency: () => 'INR'),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      // You paid all 300: balanced, Done works.
      expect(find.byKey(const Key('customProblem')), findsNothing);
      expect(tester.widget<FilledButton>(find.byKey(const Key('customDone'))).onPressed, isNotNull);
      await tester.enterText(find.byKey(const Key('payer_$youPersonId')), '100');
      await tester.pump();
      expect(
        tester.widget<Text>(find.byKey(const Key('customProblem'))).data,
        'The amounts paid add up to 100.00 but this expense is 300.00 (200.00 left to assign).',
      );
      expect(tester.widget<FilledButton>(find.byKey(const Key('customDone'))).onPressed, isNull);
      await tester.tap(find.byKey(const Key('customDone')), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('customDone')), findsOneWidget);
      await tester.enterText(find.byKey(Key('payer_${group.people[1].id}')), '200');
      await tester.pump();
      expect(find.byKey(const Key('customProblem')), findsNothing);
      await tester.tap(find.byKey(const Key('customDone')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('customDone')), findsNothing);
      expect(localDraft.payersProblem(total: 300), isNull);
    });
  });
}
