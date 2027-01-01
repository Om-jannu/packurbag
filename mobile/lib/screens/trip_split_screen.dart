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
import '../utils/split_share.dart';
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
  final _upi = TextEditingController();
  String? _upiError;
  bool _upiLoaded = false;

  @override
  void dispose() {
    _name.dispose();
    _upi.dispose();
    super.dispose();
  }

  ({String userId, String tripId})? get _ids {
    final userId = ref.read(authProvider).value?.id;
    return userId == null ? null : (userId: userId, tripId: widget.trip.id);
  }

  Future<void> _addPerson() async {
    final ids = _ids;
    final names = parseSplitNames(_name.text);
    if (ids == null || names.isEmpty) return;
    _name.clear();
    final result = await ref
        .read(splitRepositoryProvider)
        .addPeople(userId: ids.userId, tripId: ids.tripId, names: names);
    ref.invalidate(tripSplitProvider(ids));
    if (!mounted) return;
    final notes = [
      if (result.skippedExisting > 0) '${result.skippedExisting} already in the group',
      if (result.skippedForLimit > 0) '${result.skippedForLimit} not added (up to $maxSplitPeople people)',
    ];
    if (notes.isNotEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Added ${result.added}. ${notes.join(', ')}.')));
    }
  }

  Future<void> _saveUpi() async {
    final userId = ref.read(authProvider).value?.id;
    if (userId == null) return;
    final saved = await ref.read(splitRepositoryProvider).saveUpiId(userId: userId, upiId: _upi.text);
    final blank = _upi.text.trim().isEmpty;
    if (!mounted) return;
    setState(() => _upiError = saved == null && !blank ? 'Enter an ID like name@bank' : null);
    if (saved != null || blank) {
      _upi.text = saved ?? '';
      ref.invalidate(splitUpiIdProvider(userId));
    }
  }

  Widget _upiCard(BuildContext context) {
    final muted = AppTheme.textMuted(context, opacity: 0.6);
    return Container(
      decoration: AppTheme.flatCard(context),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('My UPI ID', style: AppTextStyles.sectionTitle(color: AppTheme.textPrimary(context))),
          const SizedBox(height: 4),
          Text(
            'Optional. Adds a pay link to the lines where someone pays you, for INR trips. Stays on this phone.',
            style: AppTextStyles.caption(color: muted),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('upiIdField'),
                  controller: _upi,
                  maxLength: 128,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _saveUpi(),
                  decoration: InputDecoration(hintText: 'name@bank', counterText: '', errorText: _upiError),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(key: const Key('upiIdSave'), onPressed: _saveUpi, child: const Text('Save')),
            ],
          ),
        ],
      ),
    );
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

  String _removeWarning(SplitPerson person) {
    final split = ref.read(tripSplitProvider((userId: _ids!.userId, tripId: widget.trip.id))).value;
    final used = split?.splits.values.where((s) => s.shares.containsKey(person.id)).length ?? 0;
    final paid = split?.splits.values.where((s) => s.paidById == person.id).length ?? 0;
    if (used == 0 && paid == 0) return 'They are not in any split expense.';
    final count = used > paid ? used : paid;
    return 'They are in ${count == 1 ? 'a split expense' : 'split expenses'}. Those expenses stay as they are, '
        'and ${person.name} shows as removed in settle-up until they are square.';
  }

  Future<void> _removePerson(SplitPerson person) async {
    final ids = _ids;
    if (ids == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove ${person.name}?'),
        content: Text(_removeWarning(person)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(splitRepositoryProvider).removePerson(userId: ids.userId, tripId: ids.tripId, personId: person.id);
    ref.invalidate(tripSplitProvider(ids));
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(authProvider).value?.id;
    final live = userId == null ? null : ref.watch(tripsProvider(userId)).value;
    final trip = live?.where((t) => t.id == widget.trip.id).firstOrNull ?? widget.trip;
    if (userId != null && !_upiLoaded) {
      final saved = ref.watch(splitUpiIdProvider(userId));
      if (saved.hasValue) {
        _upiLoaded = true;
        _upi.text = saved.value ?? '';
      }
    }
    final split = userId == null ? null : ref.watch(tripSplitProvider((userId: userId, tripId: trip.id)));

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
                        const SizedBox(height: 16),
                        _upiCard(context),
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
    final full = split.addedCount >= maxSplitPeople;
    return Container(
      decoration: AppTheme.flatCard(context),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('People', style: AppTextStyles.sectionTitle(color: AppTheme.textPrimary(context))),
          const SizedBox(height: 4),
          Text(
            'You are always in the split. People are added when you split an expense, or here. Names stay on this phone.',
            style: AppTextStyles.caption(color: muted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final person in split.people)
                InputChip(
                  key: Key('person_${person.id}'),
                  label: Text(person.name),
                  onPressed: person.isYou ? null : () => _renamePerson(person),
                  onDeleted: person.isYou ? null : () => _removePerson(person),
                  deleteButtonTooltipMessage: 'Remove ${person.name}',
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('addPersonField'),
                  controller: _name,
                  enabled: !full,
                  maxLength: 2000,
                  minLines: 1,
                  maxLines: 3,
                  keyboardType: TextInputType.multiline,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _addPerson(),
                  decoration: InputDecoration(
                    hintText: full ? 'Up to $maxSplitPeople people' : 'Add people: Asha, Ravi, Meena',
                    helperText: full ? null : 'Add several at once with commas or semicolons.',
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

/// "You owe Asha 10.00 INR", "Asha owes You 10.00 INR" or "Asha owes Ben ...".
/// [youName] is the signed-in user's name, used in place of "You" in text that
/// other people read.
String transferText(Transfer t, String currency, {String? youName}) {
  final amount = '${_money(t.amount)} $currency';
  String who(SplitPerson p) => p.isYou ? (youName ?? 'You') : p.name;
  final verb = t.from.isYou && youName == null ? 'owe' : 'owes';
  return '${who(t.from)} $verb ${who(t.to)} $amount';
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
    final user = ref.watch(authProvider).value;
    final youName = user?.username;
    final upiId = user == null ? null : ref.watch(splitUpiIdProvider(user.id)).value;

    Widget header(String text) => Text(text, style: AppTextStyles.sectionTitle(color: primary));

    Widget body() {
      if (split.addedCount < 1 && split.former.isEmpty) {
        return Text(
          'Add people when you split an expense, or on this screen.',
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
      final summary = computeSettlement(trip: trip, split: split, usdRates: rates.value ?? const {});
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
                    Expanded(
                      child: Text(
                        split.former.contains(b.person) ? '${b.person.name} (removed)' : b.person.name,
                        style: AppTextStyles.body(color: primary),
                      ),
                    ),
                    Text(
                      b.balance > 0
                          ? '${b.person.isYou ? 'get back' : 'gets back'} ${_money(b.balance)} ${summary.currency}'
                          : b.balance < 0
                          ? '${b.person.isYou ? 'owe' : 'owes'} ${_money(-b.balance)} ${summary.currency}'
                          : 'settled',
                      key: Key('balance_${b.person.id}'),
                      style: AppTextStyles.body(color: b.balance < 0 ? AppTheme.coral : primary),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            if (summary.transfers.isEmpty)
              Text(
                'Everyone is settled up.',
                key: const Key('settled'),
                style: AppTextStyles.bodyBold(color: primary),
              )
            else ...[
              Text('To settle up', style: AppTextStyles.label(color: muted)),
              const SizedBox(height: 4),
              for (final t in summary.transfers)
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        transferText(t, summary.currency),
                        key: Key('transfer_${t.from.id}_${t.to.id}'),
                        style: AppTextStyles.bodyBold(color: primary),
                      ),
                    ),
                    if (upiLinkForTransfer(t, summary.currency, trip: trip, upiId: upiId, youName: youName) != null)
                      TextButton(
                        key: Key('requestUpi_${t.from.id}'),
                        onPressed: () => ref
                            .read(shareServiceProvider)
                            .shareText(requestLine(t, summary.currency, trip: trip, upiId: upiId, youName: youName)),
                        child: const Text('Request via UPI'),
                      ),
                  ],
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
              onPressed: () => ref
                  .read(shareServiceProvider)
                  .shareText(
                    splitSummaryText(trip: trip, split: split, summary: summary, upiId: upiId, youName: youName),
                  ),
              icon: const Icon(LucideIcons.share2, size: 16),
              label: const Text('Share summary'),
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
        children: [header('Settle up'), const SizedBox(height: 8), body()],
      ),
    );
  }
}
