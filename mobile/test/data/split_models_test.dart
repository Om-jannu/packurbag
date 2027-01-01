import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/split_models.dart';

void main() {
  test('round trip keeps people, payer and shares', () {
    const split = TripSplit(
      people: [SplitPerson(id: 'a', name: 'Asha'), SplitPerson(id: 'b', name: 'Ravi')],
      splits: {
        'e1': ExpenseSplit(expenseId: 'e1', paidById: 'a', shares: {'a': 1, 'b': 2}),
      },
    );
    final back = TripSplit.fromJson(split.toJson());
    expect(back.people, [SplitPerson.you, ...split.people]);
    expect(back.splits['e1']!.paidById, 'a');
    expect(back.splits['e1']!.shares, {'a': 1.0, 'b': 2.0});
  });

  test('bad input gives an empty split instead of throwing', () {
    expect(TripSplit.fromJson(null).people, [SplitPerson.you]);
    expect(TripSplit.fromJson('x').people, [SplitPerson.you]);
    expect(TripSplit.fromJson({'people': 5, 'splits': 'no'}).people, [SplitPerson.you]);
    final odd = TripSplit.fromJson({
      'people': [1, null, {'id': 'a'}, {'id': 'a', 'name': 'Asha'}, {'id': 'a', 'name': 'Dup'}],
      'splits': {
        'e1': {'paidBy': 'zzz', 'shares': {'a': 1}},
        'e2': {'paidBy': 'a', 'shares': {'q': 1}},
        'e3': 4,
        'e4': {'paidBy': 'a', 'shares': {'a': 'x'}},
      },
    });
    expect(odd.people.map((p) => p.name), ['You', 'Asha']);
    expect(odd.splits, isEmpty);
  });

  test('names are cut to 40 characters and blanks are rejected', () {
    expect(cleanSplitName('  ${'x' * 60}  ')!.length, 40);
    expect(cleanSplitName('   '), isNull);
    expect(cleanSplitName(5), isNull);
    expect(cleanSplitName('A   B'), 'A B');
  });

  test('You is always first, cannot be renamed by saved data, and is not counted in the cap', () {
    final split = TripSplit.fromJson({
      'people': [
        {'id': 'a', 'name': 'Asha'},
        {'id': 'you', 'name': 'Someone else'},
      ],
    });
    expect(split.people.map((p) => p.id), ['you', 'a']);
    expect(split.people.first.name, 'You');
    expect(split.addedCount, 1);
    expect(const TripSplit().people, [SplitPerson.you]);
  });

  test('a split that names You in its shares is kept', () {
    final split = TripSplit.fromJson({
      'people': [{'id': 'a', 'name': 'Asha'}],
      'splits': {
        'e': {'paidBy': 'you', 'shares': {'you': 1, 'a': 1}},
      },
    });
    expect(split.splits['e']!.paidById, 'you');
    expect(split.splits['e']!.shares.keys, ['you', 'a']);
  });

  test('at most 50 people are read', () {
    final json = {
      'people': [for (var i = 0; i < 70; i++) {'id': 'p$i', 'name': 'N$i'}],
    };
    expect(TripSplit.fromJson(json).addedCount, 50);
    expect(TripSplit.fromJson(json).people, hasLength(51));
  });

  test('shares are clamped to 0.01..1000', () {
    final split = TripSplit.fromJson({
      'people': [{'id': 'a', 'name': 'A'}, {'id': 'b', 'name': 'B'}],
      'splits': {
        'e': {'paidBy': 'a', 'shares': {'a': 0, 'b': 99999}},
      },
    });
    expect(split.splits['e']!.shares, {'a': 0.01, 'b': 1000.0});
  });

  group('parseSplitNames', () {
    test('splits at commas, semicolons and new lines', () {
      expect(parseSplitNames('Asha, Ravi;Meena\nJoy\r\nKim'), ['Asha', 'Ravi', 'Meena', 'Joy', 'Kim']);
    });
    test('skips blanks and repeats in any letter case, keeps the first spelling', () {
      expect(parseSplitNames(' ,Asha,, asha ;  ; ASHA\n  Ravi  '), ['Asha', 'Ravi']);
    });
    test('trims, collapses spaces and cuts long names', () {
      expect(parseSplitNames('  A   B  '), ['A B']);
      expect(parseSplitNames('x' * 100).single, hasLength(maxSplitNameLength));
    });
    test('empty input and a cap on how many names are read', () {
      expect(parseSplitNames(''), isEmpty);
      expect(parseSplitNames(' , ; \n'), isEmpty);
      expect(parseSplitNames([for (var i = 0; i < 500; i++) 'N$i'].join(',')), hasLength(maxSplitNamesPerInput));
    });
  });

  test('recentIds lists the latest expense first, payer before sharers, without repeats', () {
    const split = TripSplit(
      people: [SplitPerson.you, SplitPerson(id: 'a', name: 'A'), SplitPerson(id: 'b', name: 'B')],
      splits: {
        'e1': ExpenseSplit(expenseId: 'e1', paidById: 'you', shares: {'you': 1, 'a': 1}),
        'e2': ExpenseSplit(expenseId: 'e2', paidById: 'b', shares: {'b': 1, 'a': 1}),
      },
    );
    expect(split.recentIds, ['b', 'a', 'you']);
    expect(const TripSplit().recentIds, isEmpty);
  });

  test('old data saved with the 12 person limit loads unchanged under the 50 limit', () {
    final json = {
      'people': [for (var i = 0; i < 12; i++) {'id': 'p$i', 'name': 'N$i'}],
      'splits': {
        'e': {'paidBy': 'p3', 'shares': {'p3': 1, 'p11': 2}},
      },
    };
    final split = TripSplit.fromJson(json);
    expect(split.addedCount, 12);
    expect(split.splits['e']!.shares, {'p3': 1.0, 'p11': 2.0});
    expect(TripSplit.fromJson(split.toJson()).people, split.people);
  });
  test('former people round-trip, old data without them loads, damaged entries are dropped', () {
    final json = {
      'people': [{'id': 'a', 'name': 'Asha'}],
      'former': [{'id': 'r', 'name': 'Ravi'}, {'id': 'a', 'name': 'Dup'}, 5, {'id': 'you', 'name': 'X'}],
      'splits': {
        'e': {'paidBy': 'r', 'shares': {'r': 1, 'a': 1}},
      },
    };
    final split = TripSplit.fromJson(json);
    expect(split.former.map((p) => p.id), ['r']);
    expect(split.splits['e']!.paidById, 'r');
    expect(split.everyone.map((p) => p.id), ['you', 'a', 'r']);
    expect(TripSplit.fromJson(split.toJson()).former, split.former);
    expect(TripSplit.fromJson({'people': json['people']}).former, isEmpty);
    expect(const TripSplit().toJson().containsKey('former'), isFalse);
  });
}
