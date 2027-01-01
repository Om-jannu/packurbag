import 'split_settlement.dart';

/// The result of checking typed percentages or amounts. [error] is a plain
/// sentence for the user, null when the numbers add up. [left] is what is still
/// to assign (negative when too much).
class SplitInputCheck {
  const SplitInputCheck({this.error, required this.left});

  final String? error;
  final double left;

  bool get ok => error == null;
}

// The small extra keeps 33.33 * 3 (99.99000000000001 off by float error) inside.
const _percentTolerance = 0.01 + 1e-9;
const _amountTolerance = 0.005 + 1e-9;

double _sum(Iterable<double> values) => values.fold<double>(0, (a, b) => a + b);

String _two(double v) => v.toStringAsFixed(2);

/// 98, 98.5 or 98.25: up to 2 decimals, no trailing zeros.
String _percentText(double v) {
  final t = v.toStringAsFixed(2);
  return t.contains('.') ? t.replaceFirst(RegExp(r'\.?0+$'), '') : t;
}

/// Percentages of the people taking part must add up to 100.
SplitInputCheck checkPercents(Map<String, double> percents) {
  final sum = _sum(percents.values);
  final left = 100 - sum;
  if (left.abs() <= _percentTolerance) return const SplitInputCheck(left: 0);
  return SplitInputCheck(
    left: left,
    error:
        'Percentages add up to ${_percentText(sum)}. They need to add up to 100.',
  );
}

SplitInputCheck _checkTotal(
  Map<String, double> amounts,
  double total,
  String prefix,
) {
  final sum = _sum(amounts.values);
  final left = total - sum;
  if (left.abs() <= _amountTolerance) return const SplitInputCheck(left: 0);
  final detail = left > 0
      ? '${_two(left)} left to assign'
      : '${_two(-left)} too much';
  return SplitInputCheck(
    left: left,
    error:
        '$prefix add up to ${_two(sum)} but this expense is ${_two(total)} ($detail).',
  );
}

/// Exact amounts must add up to the expense total.
SplitInputCheck checkExact(Map<String, double> amounts, double total) =>
    _checkTotal(amounts, total, 'Amounts');

/// What several payers put in must add up to the expense total.
SplitInputCheck checkPayers(Map<String, double> amounts, double total) =>
    _checkTotal(amounts, total, 'The amounts paid');

double _round6(double v) => (v * 1000000).round() / 1000000;

/// Exact amounts as saved ratios: amount / total * 100 (6 decimals), so the
/// shares survive a later change of the total. Zero and invalid amounts are
/// left out.
Map<String, double> exactToShares(Map<String, double> amounts, double total) =>
    {
      for (final e in amounts.entries)
        if (e.value.isFinite && e.value > 0 && total > 0)
          e.key: _round6(e.value / total * 100),
    };

/// Percentages as saved ratios (zero and invalid values are left out).
Map<String, double> percentsToShares(Map<String, double> percents) => {
  for (final e in percents.entries)
    if (e.value.isFinite && e.value > 0) e.key: e.value,
};

/// Saved ratios as exact amounts for [total], in whole cents with the same
/// remainder rule as settle-up, so they add up to the total.
Map<String, double> sharesToExact(Map<String, double> shares, double total) {
  final cents = remainderPreview(total, shares);
  return {for (final e in cents.entries) e.key: e.value / 100};
}

/// Saved ratios as percentages that add up to 100 (2 decimals, the rounding
/// remainder on the largest part).
Map<String, double> sharesToPercents(Map<String, double> shares) {
  final parts = allocateCents(10000, {
    for (final e in shares.entries)
      if (e.value > 0) e.key: e.value,
  });
  return {for (final e in parts.entries) e.key: e.value / 100};
}

/// The whole cents each person gets of [total] for [shares], the same way
/// settle-up shares the cost ([allocateCents]).
Map<String, int> remainderPreview(double total, Map<String, double> shares) {
  final weights = {
    for (final e in shares.entries)
      if (e.value.isFinite && e.value > 0) e.key: e.value,
  };
  return allocateCents((total * 100).round(), weights);
}
