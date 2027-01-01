import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// An amount with a sign, a colour and an icon: `+40.00 INR` (gets back,
/// teal), `−40.00 INR` (owes, coral) or `0.00 INR` (settled). The sign, the
/// icon, the optional [word] and the spoken label carry the meaning too, so
/// colour is never the only signal.
class SignedAmountText extends StatelessWidget {
  const SignedAmountText({super.key, required this.amount, required this.currency, this.style, this.word});

  /// Positive: gets back. Negative: owes. Zero: settled.
  final double amount;
  final String currency;
  final TextStyle? style;

  /// Shown before the amount in a muted colour, e.g. "gets back" or "owe"
  /// (for You). Null shows the signed amount alone.
  final String? word;

  /// Amounts under half a cent count as zero.
  static bool isZero(double amount) => amount.abs() < 0.005;

  /// "gets back 40.00 INR", "owes 40.00 INR" or "settled, 0.00 INR".
  static String spoken(double amount, String currency, {String? word}) {
    final value = amount.abs().toStringAsFixed(2);
    if (isZero(amount)) return 'settled, 0.00 $currency';
    return '${word ?? (amount > 0 ? 'gets back' : 'owes')} $value $currency';
  }

  /// "+40.00 INR", "−40.00 INR" (a real minus sign) or "0.00 INR".
  static String signed(double amount, String currency) {
    if (isZero(amount)) return '0.00 $currency';
    return '${amount > 0 ? '+' : '\u2212'}${amount.abs().toStringAsFixed(2)} $currency';
  }

  @override
  Widget build(BuildContext context) {
    final zero = isZero(amount);
    final color = zero
        ? AppTheme.textMuted(context, opacity: 0.6)
        : amount > 0
            ? AppTheme.owedText(context)
            : AppTheme.owesText(context);
    final base = style ?? AppTextStyles.bodyBold(color: color);
    return Semantics(
      label: spoken(amount, currency, word: word),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (word != null) ...[
            Text(word!, style: AppTextStyles.body(color: AppTheme.textMuted(context, opacity: 0.7))),
            const SizedBox(width: 6),
          ],
          if (!zero) ...[
            Icon(amount > 0 ? Icons.arrow_downward : Icons.arrow_upward, size: 14, color: color),
            const SizedBox(width: 2),
          ],
          Text(signed(amount, currency), style: base.copyWith(color: color)),
        ],
      ),
    );
  }
}
