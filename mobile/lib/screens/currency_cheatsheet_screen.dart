import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repositories/currency_repository.dart';
import '../providers/repository_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/sub_screen_header.dart';

/// The amounts shown in the cheat sheet.
const cheatSheetAmounts = [1, 5, 10, 20, 50, 100, 500, 1000];

/// An amount for the table: two decimals normally, four below 1, with
/// thousands separators.
String formatCheatAmount(double value) {
  final pattern = value.abs() < 1 ? '#,##0.0000' : '#,##0.00';
  return NumberFormat(pattern).format(value);
}

/// "Rates from 12 Dec 2026, 14:00".
String ratesDateLabel(DateTime timestamp) =>
    'Rates from ${DateFormat('d MMM yyyy, HH:mm').format(timestamp.toLocal())}';

/// Common amounts converted with the rates last saved on this phone, so it
/// works with no signal. The rates are indicative, not what a bank charges.
class CurrencyCheatSheetScreen extends ConsumerStatefulWidget {
  const CurrencyCheatSheetScreen({super.key, this.initialFrom = 'USD', this.initialTo = 'INR'});

  final String initialFrom;
  final String initialTo;

  @override
  ConsumerState<CurrencyCheatSheetScreen> createState() => _CurrencyCheatSheetScreenState();
}

class _CurrencyCheatSheetScreenState extends ConsumerState<CurrencyCheatSheetScreen> {
  late final Future<StoredRates?> _stored;
  late String _from = widget.initialFrom;
  late String _to = widget.initialTo;

  @override
  void initState() {
    super.initState();
    _stored = ref.read(currencyRepositoryProvider).loadStoredRates();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SubScreenHeader(title: 'Currency cheat sheet'),
            Expanded(
              child: FutureBuilder<StoredRates?>(
                future: _stored,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final stored = snapshot.data;
                  if (stored == null) return const _NoRates();
                  return _Table(
                    stored: stored,
                    from: _from,
                    to: _to,
                    onFrom: (code) => setState(() => _from = code),
                    onTo: (code) => setState(() => _to = code),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoRates extends StatelessWidget {
  const _NoRates();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.wifiOff, size: 36, color: AppTheme.textMuted(context)),
            const SizedBox(height: 12),
            Text(
              'No saved rates yet',
              style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context)),
            ),
            const SizedBox(height: 6),
            Text(
              'Open the Currency Converter once while you are online. The rates are then saved on this phone for the cheat sheet.',
              textAlign: TextAlign.center,
              style: AppTextStyles.caption(color: AppTheme.textMuted(context)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Table extends StatelessWidget {
  const _Table({
    required this.stored,
    required this.from,
    required this.to,
    required this.onFrom,
    required this.onTo,
  });

  final StoredRates stored;
  final String from;
  final String to;
  final ValueChanged<String> onFrom;
  final ValueChanged<String> onTo;

  @override
  Widget build(BuildContext context) {
    final codes = stored.rates.keys.toList()..sort();
    final fromRate = stored.rates[from];
    final toRate = stored.rates[to];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          ratesDateLabel(stored.timestamp),
          key: const Key('ratesDate'),
          style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context)),
        ),
        const SizedBox(height: 4),
        Text(
          'Indicative rates saved on this phone. Banks and exchange counters charge their own rates and fees.',
          style: AppTextStyles.caption(color: AppTheme.textMuted(context)),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: _CodePicker(label: 'From', value: from, codes: codes, onChanged: onFrom)),
            const SizedBox(width: 12),
            Expanded(child: _CodePicker(label: 'To', value: to, codes: codes, onChanged: onTo)),
          ],
        ),
        const SizedBox(height: 16),
        if (fromRate == null || toRate == null)
          Text(
            'No saved rate for this pair.',
            style: AppTextStyles.caption(color: AppTheme.textMuted(context)),
          )
        else
          Container(
            decoration: AppTheme.flatCard(context),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Column(
              children: [
                for (final amount in cheatSheetAmounts)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      key: Key('row$amount'),
                      children: [
                        Expanded(
                          child: Text(
                            '${NumberFormat('#,##0').format(amount)} $from',
                            style: AppTextStyles.body(color: AppTheme.textMuted(context)),
                          ),
                        ),
                        Text(
                          '${formatCheatAmount(amount / fromRate * toRate)} $to',
                          style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CodePicker extends StatelessWidget {
  const _CodePicker({
    required this.label,
    required this.value,
    required this.codes,
    required this.onChanged,
  });

  final String label;
  final String value;
  final List<String> codes;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      key: Key('pick$label'),
      initialValue: codes.contains(value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [for (final code in codes) DropdownMenuItem(value: code, child: Text(code))],
      onChanged: (code) {
        if (code != null) onChanged(code);
      },
    );
  }
}
