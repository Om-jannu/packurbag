import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../components/action_snack_bar.dart';
import '../data/split_models.dart';
import '../models/trip.dart';
import '../providers/auth_provider.dart';
import '../providers/currency_providers.dart';
import '../providers/repository_providers.dart';
import '../providers/split_providers.dart';
import '../providers/split_request_providers.dart';
import '../providers/trip_providers.dart';
import '../theme/app_theme.dart';
import '../utils/settlement_actions.dart';
import '../utils/share_name.dart';
import '../utils/split_settlement.dart';
import '../utils/split_share.dart';
import '../utils/upi_pay_flow.dart';
import '../widgets/mark_paid_sheet.dart';
import '../widgets/send_split_request_sheet.dart';
import '../widgets/signed_amount.dart';
import '../widgets/split_export_sheet.dart';
import '../widgets/sub_screen_header.dart';

/// Named people on a trip and who owes whom. The split stays on this phone
/// and the names are never uploaded. Only a payment request you choose to send
/// goes through the server, to the one traveler you pick.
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

  ScaffoldMessengerState? _messenger;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.maybeOf(context);
  }

  @override
  void dispose() {
    // "Payment recorded / Undo" and "Request sent" belong to this screen. The
    // app's messenger would otherwise carry them onto the next screen.
    _messenger?.clearSnackBars();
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

  Future<void> _editPerson(SplitPerson person) async {
    final ids = _ids;
    if (ids == null) return;
    final saved = await showDialog<({String name, String upi})>(
      context: context,
      builder: (context) => _EditPersonDialog(person: person),
    );
    if (saved == null) return;
    final repo = ref.read(splitRepositoryProvider);
    await repo.renamePerson(userId: ids.userId, tripId: ids.tripId, personId: person.id, name: saved.name);
    await repo.setPersonUpi(userId: ids.userId, tripId: ids.tripId, personId: person.id, upi: saved.upi);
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
            const SubScreenHeader(title: 'Split expenses', actions: [_RequestsButton()]),
            Expanded(
              child: split == null || split.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        _peopleCard(context, split.value ?? const TripSplit()),
                        const SizedBox(height: 16),
                        _SettleUpCard(trip: trip, split: split.value ?? const TripSplit(), onEditPerson: _editPerson),
                        if ((split.value?.settlements ?? const []).isNotEmpty) ...[
                          const SizedBox(height: 16),
                          _LedgerCard(trip: trip, split: split.value!),
                        ],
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
                  label: Text(person.upi == null ? person.name : '${person.name} \u00b7 ${person.upi}'),
                  onPressed: person.isYou ? null : () => _editPerson(person),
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

/// Opens the Requests screen, with the number of open requests when there are any.
class _RequestsButton extends ConsumerWidget {
  const _RequestsButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(authProvider).value?.id;
    var open = 0;
    if (userId != null) {
      for (final box in const ['sent', 'received']) {
        open += openRequestCount(ref.watch(splitRequestsProvider((userId: userId, box: box))).value ?? const []);
      }
    }
    return TextButton.icon(
      key: const Key('openRequests'),
      onPressed: () => context.push('/split-requests'),
      icon: const Icon(LucideIcons.handCoins, size: 18),
      label: Text(open > 0 ? 'Requests ($open)' : 'Requests'),
    );
  }
}

class _SettleUpCard extends ConsumerWidget {
  const _SettleUpCard({required this.trip, required this.split, required this.onEditPerson});

  final Trip trip;
  final TripSplit split;
  final Future<void> Function(SplitPerson person) onEditPerson;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = AppTheme.textMuted(context, opacity: 0.6);
    final primary = AppTheme.textPrimary(context);
    final rates = ref.watch(usdRatesProvider);
    final user = ref.watch(authProvider).value;
    final youName = shareNameFor(user);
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
      Future<void> markPaid(Transfer? t) async {
        final input = await showMarkPaidSheet(
          context,
          split: split,
          currency: summary.currency,
          transfers: summary.transfers,
          transfer: t,
        );
        if (input == null || !context.mounted || user == null) return;
        await recordSettlement(
          context,
          ref,
          userId: user.id,
          tripId: trip.id,
          fromId: input.fromId,
          toId: input.toId,
          amountMinor: input.amountMinor,
          currency: summary.currency,
          date: input.date,
          note: input.note,
        );
      }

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
                    if (SignedAmountText.isZero(b.balance))
                      Text('settled', key: Key('balance_${b.person.id}'), style: AppTextStyles.body(color: muted))
                    else
                      SignedAmountText(
                        key: Key('balance_${b.person.id}'),
                        amount: b.balance,
                        currency: summary.currency,
                        word: b.balance > 0
                            ? (b.person.isYou ? 'get back' : 'gets back')
                            : (b.person.isYou ? 'owe' : 'owes'),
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
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        transferText(t, summary.currency),
                        key: Key('transfer_${t.from.id}_${t.to.id}'),
                        style: AppTextStyles.bodyBold(color: primary),
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          if (user != null)
                            TextButton(
                              key: Key('markPaid_${t.from.id}_${t.to.id}'),
                              onPressed: () => markPaid(t),
                              child: const Text('Mark as paid'),
                            ),
                          if (t.from.isYou && summary.currency == 'INR' && user != null)
                            if (t.to.upi != null)
                              FilledButton(
                                key: Key('payUpi_${t.to.id}'),
                                onPressed: () => payWithUpi(
                                  context,
                                  ref,
                                  t: t,
                                  trip: trip,
                                  currency: summary.currency,
                                  userId: user.id,
                                ),
                                child: const Text('Pay with UPI'),
                              )
                            else
                              TextButton(
                                key: Key('addUpi_${t.to.id}'),
                                onPressed: () => onEditPerson(t.to),
                                child: const Text('Add UPI ID'),
                              ),
                          if (t.to.isYou && user != null)
                            TextButton(
                              key: Key('sendRequest_${t.from.id}'),
                              onPressed: () async {
                                final sent = await showSendSplitRequestSheet(
                                  context,
                                  trip: trip,
                                  amount: t.amount,
                                  currency: summary.currency,
                                );
                                if (sent == null || !context.mounted) return;
                                showActionSnackBar(
                                  ScaffoldMessenger.of(context),
                                  message: 'Request sent to ${sent.travelerName}',
                                  actionLabel: 'View requests',
                                  onAction: () => context.push('/split-requests'),
                                );
                              },
                              child: const Text('Send request'),
                            ),
                          if (upiLinkForTransfer(t, summary.currency, trip: trip, upiId: upiId, youName: youName) != null)
                            TextButton(
                              key: Key('requestUpi_${t.from.id}'),
                              onPressed: () => ref
                                  .read(shareServiceProvider)
                                  .shareText(
                                    requestLine(t, summary.currency, trip: trip, upiId: upiId, youName: youName),
                                  ),
                              child: const Text('Request via UPI'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
            if (user != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  key: const Key('recordPayment'),
                  onPressed: () => markPaid(null),
                  child: const Text('Record a payment'),
                ),
              ),
          ],
          if (summary.missingRates.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Not included: ${missingRatesText(summary.missingRates)} (no exchange rate right now)',
                    key: const Key('missingRates'),
                    style: AppTextStyles.caption(color: AppTheme.owesText(context)),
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
          if (summary.missingSettlementRates.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Not counted: ${summary.missingSettlementRates.entries.map((e) => '${_plural(e.value, 'payment', 'payments')} in ${e.key}').join(', ')} (no exchange rate right now)',
              key: const Key('missingSettlementRates'),
              style: AppTextStyles.caption(color: AppTheme.owesText(context)),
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
            OutlinedButton.icon(
              key: const Key('shareExport'),
              onPressed: () => showSplitExportSheet(
                context,
                trip: trip,
                split: split,
                summary: summary,
                youName: youName,
              ),
              icon: const Icon(LucideIcons.download, size: 16),
              label: const Text('Share and export'),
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

/// The payments the user recorded, newest first. Each is the user's own note;
/// Packurbag never checks or confirms a payment.
class _LedgerCard extends ConsumerWidget {
  const _LedgerCard({required this.trip, required this.split});

  final Trip trip;
  final TripSplit split;

  String _label(Settlement x) => x.source == SettlementSource.upiPrompt
      ? 'Marked by you after paying with UPI'
      : 'Recorded by you';

  Future<void> _delete(BuildContext context, WidgetRef ref, Settlement x) async {
    final userId = ref.read(authProvider).value?.id;
    if (userId == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this record?'),
        content: const Text('Balances go back to what they were.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            key: const Key('confirmDeleteSettlement'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    // An earlier "Payment recorded / Undo" bar would point at a record that is gone.
    messenger.clearSnackBars();
    await ref.read(splitRepositoryProvider).removeSettlement(userId: userId, tripId: trip.id, settlementId: x.id);
    ref.invalidate(tripSplitProvider((userId: userId, tripId: trip.id)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final muted = AppTheme.textMuted(context, opacity: 0.6);
    final primary = AppTheme.textPrimary(context);
    final indexed = [for (var i = 0; i < split.settlements.length; i++) (i, split.settlements[i])]
      ..sort((a, b) {
        final c = b.$2.date.compareTo(a.$2.date);
        return c != 0 ? c : b.$1.compareTo(a.$1);
      });
    final thisYear = DateTime.now().year;
    String who(String id) => split.person(id)?.name ?? 'Someone';
    return Container(
      key: const Key('ledgerCard'),
      decoration: AppTheme.flatCard(context),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Payments recorded', style: AppTextStyles.sectionTitle(color: primary)),
          const SizedBox(height: 8),
          for (final (_, x) in indexed)
            Row(
              key: Key('settlement_${x.id}'),
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${who(x.fromId)} paid ${who(x.toId)} ${_money(x.amount)} ${x.currency}',
                        style: AppTextStyles.bodyBold(color: primary),
                      ),
                      Text(
                        '${DateFormat(x.date.year == thisYear ? 'd MMM' : 'd MMM yyyy').format(x.date)} \u00b7 ${_label(x)}',
                        style: AppTextStyles.caption(color: muted),
                      ),
                      if (x.note != null) Text(x.note!, style: AppTextStyles.caption(color: muted)),
                    ],
                  ),
                ),
                IconButton(
                  key: Key('deleteSettlement_${x.id}'),
                  tooltip: 'Delete this record',
                  onPressed: () => _delete(context, ref, x),
                  icon: const Icon(LucideIcons.trash2, size: 18),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// "Edit person": the name and an optional UPI id (kept on this phone). It
/// owns its text fields, so they live as long as the dialog does.
class _EditPersonDialog extends StatefulWidget {
  const _EditPersonDialog({required this.person});

  final SplitPerson person;

  @override
  State<_EditPersonDialog> createState() => _EditPersonDialogState();
}

class _EditPersonDialogState extends State<_EditPersonDialog> {
  late final _name = TextEditingController(text: widget.person.name);
  late final _upi = TextEditingController(text: widget.person.upi ?? '');
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _upi.dispose();
    super.dispose();
  }

  void _save() {
    final upi = _upi.text.trim();
    if (upi.isNotEmpty && normalizeUpiId(upi) == null) {
      setState(() => _error = 'Enter an ID like name@bank');
      return;
    }
    Navigator.pop(context, (name: _name.text, upi: upi));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit person'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('renameField'),
              controller: _name,
              maxLength: maxSplitNameLength,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('personUpiField'),
              controller: _upi,
              maxLength: 128,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: 'UPI ID (optional, stays on this phone)',
                hintText: 'name@bank',
                counterText: '',
                errorText: _error,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(key: const Key('editPersonSave'), onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
