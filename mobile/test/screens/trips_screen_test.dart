import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/screens/trips_screen.dart';
void main() {
  group('tripCardBudgetLine', () {
    test('shows spent and budget in one currency', () {
      expect(
        tripCardBudgetLine(spent: 1200, budget: 5000, currency: 'INR', unconverted: {}, ratesLoading: false),
        '1200 / 5000 INR spent',
      );
      expect(
        tripCardBudgetLine(spent: 6000, budget: 5000, currency: 'INR', unconverted: {}, ratesLoading: false),
        '6000 / 5000 INR · over budget',
      );
    });
    test('names the currencies left out instead of mixing them in', () {
      expect(
        tripCardBudgetLine(
          spent: 100,
          budget: 5000,
          currency: 'INR',
          unconverted: {'XYZ', 'USD'},
          ratesLoading: false,
        ),
        '100 / 5000 INR spent · excludes USD, XYZ',
      );
      expect(
        tripCardBudgetLine(spent: 100, budget: 5000, currency: 'INR', unconverted: {'USD'}, ratesLoading: true),
        '100 / 5000 INR spent · converting USD…',
      );
    });
  });
}
