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

  test('at most 12 people are read', () {
    final json = {
      'people': [for (var i = 0; i < 20; i++) {'id': 'p$i', 'name': 'N$i'}],
    };
    expect(TripSplit.fromJson(json).addedCount, 12);
    expect(TripSplit.fromJson(json).people, hasLength(13));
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
}
