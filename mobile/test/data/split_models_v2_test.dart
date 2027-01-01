import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/split_models.dart';

/// Saved shapes from earlier builds and the 1.6.0 (v2) additions: UPI ids on
/// people, settlements, split modes and several payers.
void main() {
  group('historical shapes', () {
    test('1.5.0 data without You loads with You first and the splits as they were', () {
      final split = TripSplit.fromJson(jsonDecode('''
        {"people":[{"id":"a","name":"Asha"},{"id":"r","name":"Ravi"}],
         "splits":{"e1":{"paidBy":"a","shares":{"a":1,"r":2}}}}'''));
      expect(split.people.map((p) => p.id), [youPersonId, 'a', 'r']);
      expect(split.splits['e1']!.paidById, 'a');
      expect(split.splits['e1']!.shares, {'a': 1.0, 'r': 2.0});
      expect(split.splits['e1']!.mode, SplitMode.shares);
      expect(split.splits['e1']!.payers, isNull);
      expect(split.settlements, isEmpty);
    });

    test('1.5.1 data with former people loads unchanged and re-saves the same fields', () {
      const saved = '''
        {"people":[{"id":"you","name":"You"},{"id":"a","name":"Asha"}],
         "former":[{"id":"r","name":"Ravi"}],
         "splits":{"e1":{"paidBy":"r","shares":{"a":1,"r":1,"you":1}}}}''';
      final split = TripSplit.fromJson(jsonDecode(saved));
      expect(split.former.single.name, 'Ravi');
      final json = split.toJson();
      expect(json['v'], 2);
      expect(json['former'], [
        {'id': 'r', 'name': 'Ravi'},
      ]);
      // No new field is written for an old equal split.
      expect(json['splits'], {
        'e1': {
          'paidBy': 'r',
          'shares': {'a': 1.0, 'r': 1.0, 'you': 1.0},
        },
      });
      expect(json.containsKey('settlements'), isFalse);
    });

    test('v2 data round-trips: upi, mode, payers and settlements', () {
      final split = TripSplit.fromJson({
        'v': 2,
        'people': [
          {'id': 'you', 'name': 'You'},
          {'id': 'a', 'name': 'Asha', 'upi': 'asha@okbank'},
        ],
        'splits': {
          'e1': {
            'paidBy': 'a',
            'shares': {'a': 60, 'you': 40},
            'mode': 'percent',
            'payers': {'a': 70, 'you': 30},
          },
        },
        'settlements': [
          {'id': 's1', 'from': 'you', 'to': 'a', 'amount': 4000, 'cur': 'INR', 'date': '2030-01-03', 'src': 'upiPrompt'},
        ],
        'unknown': 'ignored',
      });
      final again = TripSplit.fromJson(jsonDecode(jsonEncode(split.toJson())));
      expect(again.person('a')!.upi, 'asha@okbank');
      expect(again.splits['e1']!.mode, SplitMode.percent);
      expect(again.splits['e1']!.payers, {'a': 70.0, 'you': 30.0});
      expect(again.splits['e1']!.payerIds, ['a', 'you']);
      final s = again.settlements.single;
      expect(s.fromId, youPersonId);
      expect(s.amountMinor, 4000);
      expect(s.date, DateTime(2030, 1, 3));
      expect(s.source, SettlementSource.upiPrompt);
    });
  });

  group('tolerant reading', () {
    Map<String, dynamic> withSettlements(List<Object?> rows) => {
          'people': [
            {'id': 'a', 'name': 'Asha'},
          ],
          'former': [
            {'id': 'r', 'name': 'Ravi'},
          ],
          'splits': {},
          'settlements': rows,
        };

    test('bad settlement rows are dropped, good ones kept', () {
      Map<String, Object?> row(String id, {Object? from = 'you', Object? to = 'a', Object? amount = 100}) => {
            'id': id,
            'from': from,
            'to': to,
            'amount': amount,
            'cur': 'INR',
            'date': '2030-01-01',
          };
      final split = TripSplit.fromJson(withSettlements([
        row('ok'),
        row('former', from: 'r'),
        row('same', to: 'you'),
        row('unknown', to: 'zz'),
        row('zero', amount: 0),
        row('huge', amount: maxSettlementMinor + 1),
        row('fraction', amount: 12.5),
        {...row('badCur'), 'cur': 'rupees'},
        {...row('badDate'), 'date': 'soon'},
        row('ok'), // duplicate id
        'not a map',
      ]));
      expect(split.settlements.map((s) => s.id), ['ok', 'former']);
    });

    test('a settlement date is kept inside 1900..2200 and a long note is cut', () {
      final split = TripSplit.fromJson(withSettlements([
        {'id': 'old', 'from': 'you', 'to': 'a', 'amount': 1, 'cur': 'INR', 'date': '1500-01-01'},
        {'id': 'new', 'from': 'you', 'to': 'a', 'amount': 1, 'cur': 'INR', 'date': '2500-01-01', 'note': 'x' * 300},
      ]));
      expect(split.settlements[0].date, DateTime(1900));
      expect(split.settlements[1].date, DateTime(2200, 12, 31));
      expect(split.settlements[1].note!.length, maxSettlementNoteLength);
    });

    test('only the newest maxSettlements rows are kept', () {
      final split = TripSplit.fromJson(withSettlements([
        for (var i = 0; i < maxSettlements + 5; i++)
          {'id': 's$i', 'from': 'you', 'to': 'a', 'amount': 1, 'cur': 'INR', 'date': '2030-01-01'},
      ]));
      expect(split.settlements, hasLength(maxSettlements));
      expect(split.settlements.first.id, 's5');
    });

    test('an invalid UPI id on a person is dropped, the person kept', () {
      final split = TripSplit.fromJson({
        'people': [
          {'id': 'a', 'name': 'Asha', 'upi': 'not an id'},
          {'id': 'r', 'name': 'Ravi', 'upi': 42},
        ],
      });
      expect(split.person('a')!.upi, isNull);
      expect(split.person('r')!.upi, isNull);
      expect(split.person('a')!.toJson(), {'id': 'a', 'name': 'Asha'});
    });

    test('payers that do not add up to 100 fall back to the single payer', () {
      final ids = {'you', 'a'};
      for (final payers in [
        {'a': 60, 'you': 30},
        {'a': 100, 'zz': 0.5},
        {'a': -10, 'you': 110},
        {'a': 'x'},
      ]) {
        final s = ExpenseSplit.fromJson('e', {'paidBy': 'a', 'shares': {'a': 1}, 'payers': payers}, ids)!;
        expect(s.payers, isNull, reason: '$payers');
        expect(s.paidById, 'a');
      }
    });

    test('an unknown mode falls back to the one derived from the shares', () {
      final s = ExpenseSplit.fromJson('e', {'paidBy': 'a', 'shares': {'a': 1, 'b': 1}, 'mode': 'magic'}, {'a', 'b'})!;
      expect(s.mode, SplitMode.equal);
    });
  });

  test('a split with several payers writes paidBy as the largest payer for older builds', () {
    const split = ExpenseSplit(
      expenseId: 'e',
      paidById: 'you',
      shares: {'a': 1, 'you': 1},
      payers: {'you': 30, 'a': 70},
    );
    final read = ExpenseSplit.fromJson('e', split.toJson(), {'a', 'you'})!;
    expect(read.paidById, 'a');
    expect(split.toJson()['payers'], {'you': 30, 'a': 70});
    expect(ExpenseSplit.largestPayer({'x': 50, 'y': 50}), 'x');
  });

  test('recentIds counts every payer', () {
    final split = TripSplit(
      people: const [SplitPerson.you, SplitPerson(id: 'a', name: 'Asha'), SplitPerson(id: 'r', name: 'Ravi')],
      splits: const {
        'e': ExpenseSplit(expenseId: 'e', paidById: 'a', shares: {'you': 1}, payers: {'a': 50, 'r': 50}),
      },
    );
    expect(split.recentIds, containsAll(['a', 'r', 'you']));
  });

  test('copyWith keeps or clears the UPI id', () {
    const p = SplitPerson(id: 'a', name: 'Asha', upi: 'asha@bank');
    expect(p.copyWith(name: 'Asha K').upi, 'asha@bank');
    expect(p.copyWith(clearUpi: true).upi, isNull);
  });
}
