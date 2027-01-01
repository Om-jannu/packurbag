import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/utils/split_input.dart';

void main() {
  group('checkPercents', () {
    test('100 passes, within 0.01 passes, otherwise a plain sentence', () {
      expect(checkPercents({'a': 50, 'b': 50}).ok, isTrue);
      expect(checkPercents({'a': 33.33, 'b': 33.33, 'c': 33.33}).ok, isTrue); // 99.99
      final low = checkPercents({'a': 48, 'b': 50});
      expect(low.error, 'Percentages add up to 98. They need to add up to 100.');
      expect(low.left, closeTo(2, 1e-9));
      expect(checkPercents({'a': 60, 'b': 50.5}).error, 'Percentages add up to 110.5. They need to add up to 100.');
      expect(checkPercents({'a': 33.3, 'b': 33.3, 'c': 33.3}).ok, isFalse); // 99.9
    });
  });

  group('checkExact', () {
    test('must add up to the total within half a cent', () {
      expect(checkExact({'a': 60, 'b': 40}, 100).ok, isTrue);
      expect(checkExact({'a': 33.33, 'b': 33.33, 'c': 33.34}, 100).ok, isTrue);
      expect(
        checkExact({'a': 50, 'b': 40}, 100).error,
        'Amounts add up to 90.00 but this expense is 100.00 (10.00 left to assign).',
      );
      expect(
        checkExact({'a': 70, 'b': 40}, 100).error,
        'Amounts add up to 110.00 but this expense is 100.00 (10.00 too much).',
      );
      expect(checkExact({'a': 99.99}, 100).ok, isFalse);
    });

    test('checkPayers uses the same rule', () {
      expect(checkPayers({'a': 30, 'b': 70}, 100).ok, isTrue);
      expect(
        checkPayers({'a': 30}, 100).error,
        'The amounts paid add up to 30.00 but this expense is 100.00 (70.00 left to assign).',
      );
    });
  });

  test('33.33/33.33/33.34 percent of 100.00 gives 33.33/33.33/33.34', () {
    final cents = remainderPreview(100, percentsToShares({'a': 33.33, 'b': 33.33, 'c': 33.34}));
    expect(cents, {'a': 3333, 'b': 3333, 'c': 3334});
  });

  test('three equal shares of 100.00 give 33.34/33.33/33.33 (ties to the first)', () {
    expect(remainderPreview(100, {'a': 1, 'b': 1, 'c': 1}), {'a': 3334, 'b': 3333, 'c': 3333});
  });

  test('exact amounts round trip, and follow a later change of the total', () {
    final shares = exactToShares({'a': 25, 'b': 75}, 100);
    expect(shares, {'a': 25.0, 'b': 75.0});
    expect(sharesToExact(shares, 100), {'a': 25.0, 'b': 75.0});
    expect(sharesToExact(shares, 200), {'a': 50.0, 'b': 150.0});
    final odd = exactToShares({'a': 10, 'b': 20.01}, 30.01);
    expect(sharesToExact(odd, 30.01), {'a': 10.0, 'b': 20.01});
  });

  test('zero and invalid amounts are left out of the saved shares', () {
    expect(exactToShares({'a': 0, 'b': 10, 'c': double.nan}, 10), {'b': 100.0});
    expect(percentsToShares({'a': 0, 'b': 100}), {'b': 100.0});
  });

  test('sharesToPercents adds up to 100', () {
    final p = sharesToPercents({'a': 1, 'b': 1, 'c': 1});
    expect(p, {'a': 33.34, 'b': 33.33, 'c': 33.33});
  });
}
