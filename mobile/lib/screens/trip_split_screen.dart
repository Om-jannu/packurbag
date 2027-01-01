import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/split_models.dart';
import '../models/trip.dart';
import '../providers/auth_provider.dart';
import '../providers/currency_providers.dart';
import '../providers/repository_providers.dart';
import '../providers/split_providers.dart';
import '../providers/trip_providers.dart';
import '../theme/app_theme.dart';
import '../utils/split_settlement.dart';
import '../widgets/sub_screen_header.dart';

/// Named people on a trip and who owes whom. Everything stays on this phone:
/// there are no accounts, and the names are never uploaded.
class TripSplitScreen extends ConsumerStatefulWidget {
  const TripSplitScreen({super.key, required this.trip});

  final Trip trip;

  @override
  ConsumerState<TripSplitScreen> createState() => _TripSplitScreenState();
}

class _TripSplitScreenState extends ConsumerState<TripSplitScreen> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  ({String userId, String tripId})? get _ids {
    final userId = ref.read(authProvider).value?.id;
    return userId == null ? null : (userId: userId, tripId: widget.trip.id);
  }

  Future<void> _addPerson() async {
    final ids = _ids;
    final name = _name.text;
    if (ids == null || name.trim().isEmpty) return;
    _name.clear();
    await ref
        .read(splitRepositoryProvider)
        .addPerson(userId: ids.userId, tripId: ids.tripId, name: name);
    ref.invalidate(tripSplitProvider(ids));
  }

  Future<void> _renamePerson(SplitPerson person) async {
    final ids = _ids;
    if (ids == null) return;
    final controller = TextEditingController(text: person.name);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename'),
        content: TextField(
          key: const Key('renameField'),
          controller: controller,
          maxLength: maxSplitNameLength,
          autofocus: true,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('Save')),
        ],
      ),
    );
    controller.dispose();
    if (name == null) return;
    await ref
        .read(splitRepositoryProvider)
        .renamePerson(userId: ids.userId, tripId: ids.tripId, personId: person.id, name: name);
    ref.invalidate(tripSplitProvider(ids));
  }

  Future<void> _removePerson(SplitPerson person) async {
    final ids = _ids;
    if (ids == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${person.name}?'),
        content: const Text(
          'They are taken out of every split. Expenses they paid for lose their split.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    await ref
        .read(splitRepositoryProvider)
        .removePerson(userId: ids.userId, tripId: ids.tripId, personId: person.id);
    ref.invalidate(tripSplitProvider(ids));
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(authProvider).value?.id;
    final live = userId == null ? null : ref.watch(tripsProvider(userId)).value;
    final trip = live?.where((t) => t.id == widget.trip.id).firstOrNull ?? widget.trip;
    final split = userId == null
        ? null
        : ref.watch(tripSplitProvider((userId: userId, tripId: trip.id)));

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SubScreenHeader(title: 'Split expenses'),
            Expanded(
              child: split == null || split.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        _peopleCard(context, split.value ?? const TripSplit()),
                        const SizedBox(height: 16),
                        _SettleUpCard(trip: trip, split: split.value ?? const TripSplit()),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _peopleCard(BuildContext context, TripSplit split) {
    final muted = AppTheme.textMuted(context, opacity: 0.6);
    final full = split.people.length >= maxSplitPeople;
    return Container(
      decoration: AppTheme.flatCard(context),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('People', style: AppTextStyles.sectionTitle(color: AppTheme.textPrimary(context))),
          const SizedBox(height: 4),
          Text(
            'Add the people you travel with. Names stay on this phone.',
            style: AppTextStyles.caption(color: muted),
          ),
          const SizedBox(height: 12),
          if (split.people.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final person in split.people)
                  InputChip(
                    key: Key('person_${person.id}'),
                    label: Text(person.name),
                    onPressed: () => _renamePerson(person),
                    onDeleted: () => _removePerson(person),
                    deleteButtonTooltipMessage: 'Remove ${person.name}',
                  ),
              ],
            ),
          if (split.people.isNotEmpty) const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('addPersonField'),
                  controller: _name,
                  enabled: !full,
                  maxLength: maxSplitNameLength,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _addPerson(),
                  decoration: InputDecoration(
                    hintText: full ? 'Up to $maxSplitPeople people' : 'Add a person',
                    counterText: '',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                key: const Key('addPersonButton'),
                tooltip: 'Add person',
                onPressed: full ? null : _addPerson,
                icon: const Icon(LucideIcons.plus),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _money(double amount) => amount.toStringAsFixed(2);

String _plural(int n, String one, String many) => '$n ${n == 1 ? one : many}';

/// "2 expenses in USD, 1 expense in EUR".
String missingRatesText(Map<String, int> missing) {
  final codes = missing.keys.toList()..sort();
  return codes.map((c) => '${_plural(missing[c]!, 'expense', 'expenses')} in $c').join(', ');
}

String settleUpText(Trip trip, SplitSummary summary) {
  final buffer = StringBuffer()..writeln('${trip.title}: settle up (${summary.currency})');
  if (summary.transfers.isEmpty) {
    buffer.writeln('Everyone is settled up.');
  } else {
    for (final t in summary.transfers) {
      buffer.writeln('${t.from.name} pays ${t.to.name} ${_money(t.amount)} ${summary.currency}');
    }
  }
  if (summary.missingRates.isNotEmpty) {
    buffer.writeln('Not included: ${missingRatesText(summary.missingRates)} (no exchange rate).');
  }
  if (summary.unsplitCount > 0) {
    buffer.writeln('${_plural(summary.unsplitCount, 'expense is', 'expenses are')} not split.');
  }
  return buffer.toString().trimRight();
}

class _SettleUpCard extends ConsumerWidget {
  const _SettleUpCard({required this.trip, required this.split});

  final Trip trip;
  final TripSplit split;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = AppTheme.textMuted(context, opacity: 0.6);
    final primary = AppTheme.textPrimary(context);
    final rates = ref.watch(usdRatesProvider);

    Widget header(String text) => Text(text, style: AppTextStyles.sectionTitle(color: primary));

    Widget body() {
      if (split.people.length < 2) {
        return Text(
          'Add at least two people to split expenses.',
          style: AppTextStyles.body(color: muted),
        );
      }
      if (rates.isLoading) {
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      // On a failed rates request only expenses already in the trip's budget
      // currency can be counted; the rest is reported below, not guessed.
      final summary = computeSettlement(
        trip: trip,
        split: split,
        usdRates: rates.value ?? const {},
      );
      final noneSplit = split.splits.isEmpty;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Amounts are in ${summary.currency}, the trip budget currency.',
            key: const Key('splitCurrency'),
            style: AppTextStyles.caption(color: muted),
          ),
          const SizedBox(height: 12),
          if (noneSplit)
            Text(
              'No expenses are split yet. Choose who paid when you add an expense.',
              style: AppTextStyles.body(color: muted),
            )
          else ...[
            for (final b in summary.balances)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(child: Text(b.person.name, style: AppTextStyles.body(color: primary))),
                    Text(
                      b.balance > 0
                          ? 'gets back ${_money(b.balance)} ${summary.currency}'
                          : b.balance < 0
                              ? 'owes ${_money(-b.balance)} ${summary.currency}'
                              : 'settled',
                      key: Key('balance_${b.person.id}'),
                      style: AppTextStyles.body(color: b.balance < 0 ? AppTheme.coral : primary),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            if (summary.transfers.isEmpty)
              Text('Everyone is settled up.', key: const Key('settled'), style: AppTextStyles.bodyBold(color: primary))
            else ...[
              Text('To settle up', style: AppTextStyles.label(color: muted)),
              const SizedBox(height: 4),
              for (final t in summary.transfers)
                Text(
                  '${t.from.name} pays ${t.to.name} ${_money(t.amount)} ${summary.currency}',
                  style: AppTextStyles.bodyBold(color: primary),
                ),
            ],
          ],
          if (summary.missingRates.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Not included: ${missingRatesText(summary.missingRates)} (no exchange rate right now)',
                    key: const Key('missingRates'),
                    style: AppTextStyles.caption(color: AppTheme.coral),
                  ),
                ),
                TextButton(
                  key: const Key('retryRates'),
                  onPressed: () => ref.invalidate(usdRatesProvider),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ],
          if (summary.unsplitCount > 0) ...[
            const SizedBox(height: 8),
            Text(
              '${_plural(summary.unsplitCount, 'expense is', 'expenses are')} not split',
              key: const Key('unsplit'),
              style: AppTextStyles.caption(color: muted),
            ),
          ],
          if (!noneSplit) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('shareSettlement'),
              onPressed: () => ref.read(shareServiceProvider).shareText(settleUpText(trip, summary)),
              icon: const Icon(LucideIcons.share2, size: 16),
              label: const Text('Share'),
            ),
          ],
        ],
      );
    }

    return Container(
      decoration: AppTheme.flatCard(context),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          header('Settle up'),
          const SizedBox(height: 8),
          body(),
        ],
      ),
    );
  }
}
