import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../components/sheet_messenger.dart';
import '../data/split_models.dart';
import '../theme/app_theme.dart';
import '../utils.dart';
import '../utils/split_settlement.dart';

/// What the user entered in the "Mark as paid" sheet.
class MarkPaidInput {
  const MarkPaidInput({
    required this.fromId,
    required this.toId,
    required this.amountMinor,
    required this.date,
    this.note,
  });

  final String fromId;
  final String toId;
  final int amountMinor;
  final DateTime date;
  final String? note;
}

/// "Mark as paid": writes down a payment between two people. With [transfer]
/// the pair is fixed and the amount starts at what is still owed; without it
/// the user picks who paid whom.
Future<MarkPaidInput?> showMarkPaidSheet(
  BuildContext context, {
  required TripSplit split,
  required String currency,
  required List<Transfer> transfers,
  Transfer? transfer,
}) {
  return showFormSheet<MarkPaidInput>(
    context,
    builder: (context) => MarkPaidSheet(
      split: split,
      currency: currency,
      transfers: transfers,
      transfer: transfer,
    ),
  );
}

class MarkPaidSheet extends StatefulWidget {
  const MarkPaidSheet({
    super.key,
    required this.split,
    required this.currency,
    required this.transfers,
    this.transfer,
    this.now,
  });

  final TripSplit split;
  final String currency;

  /// What is still owed now; used for the "more than owed" note.
  final List<Transfer> transfers;
  final Transfer? transfer;

  /// The current time (tests).
  final DateTime? now;

  /// The last day a payment can be dated: tomorrow, so a phone in another
  /// time zone still works.
  static DateTime latestDate(DateTime now) =>
      DateTime(now.year, now.month, now.day + 1);

  @override
  State<MarkPaidSheet> createState() => _MarkPaidSheetState();
}

class _MarkPaidSheetState extends State<MarkPaidSheet> {
  late final TextEditingController _amount;
  final _note = TextEditingController();
  late String? _from = widget.transfer?.from.id;
  late String? _to = widget.transfer?.to.id;
  late DateTime _date = _today;
  String? _error;

  DateTime get _now => widget.now ?? DateTime.now();
  DateTime get _today => DateTime(_now.year, _now.month, _now.day);

  @override
  void initState() {
    super.initState();
    final t = widget.transfer;
    _amount = TextEditingController(
      text: t == null ? '' : t.amount.toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  String _name(SplitPerson p) => p.isYou ? 'You' : p.name;

  double? get _typed => parseAmount(_amount.text);

  /// What [_from] still owes [_to] in the current suggestions.
  double? get _owed {
    for (final t in widget.transfers) {
      if (t.from.id == _from && t.to.id == _to) return t.amount;
    }
    return null;
  }

  String? get _moreThanOwedNote {
    final typed = _typed;
    final owed = _owed;
    if (typed == null ||
        owed == null ||
        (typed * 100).round() <= (owed * 100).round()) {
      return null;
    }
    return 'That is more than the ${owed.toStringAsFixed(2)} ${widget.currency} still owed';
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: MarkPaidSheet.latestDate(_now),
    );
    if (picked != null) {
      setState(() => _date = DateTime(picked.year, picked.month, picked.day));
    }
  }

  void _save() {
    final from = _from;
    final to = _to;
    if (from == null || to == null) {
      setState(() => _error = 'Choose who paid and who got paid.');
      return;
    }
    if (from == to) {
      setState(() => _error = 'Choose two different people.');
      return;
    }
    final typed = _typed;
    final minor = typed == null ? 0 : (typed * 100).round();
    if (typed == null ||
        !typed.isFinite ||
        minor < 1 ||
        minor > maxSettlementMinor) {
      setState(() => _error = 'Enter an amount above 0.');
      return;
    }
    Navigator.pop(
      context,
      MarkPaidInput(
        fromId: from,
        toId: to,
        amountMinor: minor,
        date: _date,
        note: cleanSettlementNote(_note.text),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final muted = AppTheme.textMuted(context, opacity: 0.6);
    final primary = AppTheme.textPrimary(context);
    final t = widget.transfer;
    final people = widget.split.people;
    final more = _moreThanOwedNote;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Mark as paid',
              style: AppTextStyles.sectionTitle(color: primary),
            ),
            const SizedBox(height: 4),
            Text(
              'Only you record this. Packurbag does not check or confirm payments.',
              key: const Key('markPaidNote'),
              style: AppTextStyles.caption(color: muted),
            ),
            const SizedBox(height: 16),
            if (t != null)
              Text(
                '${_name(t.from)} paid ${_name(t.to)}',
                key: const Key('payPair'),
                style: AppTextStyles.bodyBold(color: primary),
              )
            else ...[
              DropdownButtonFormField<String>(
                key: const Key('payFrom'),
                initialValue: _from,
                decoration: const InputDecoration(labelText: 'Who paid'),
                items: [
                  for (final p in people)
                    DropdownMenuItem(value: p.id, child: Text(_name(p))),
                ],
                onChanged: (v) => setState(() => _from = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: const Key('payTo'),
                initialValue: _to,
                decoration: const InputDecoration(labelText: 'Who got paid'),
                items: [
                  for (final p in people)
                    DropdownMenuItem(value: p.id, child: Text(_name(p))),
                ],
                onChanged: (v) => setState(() => _to = v),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              key: const Key('payAmount'),
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Amount',
                suffixText: widget.currency,
              ),
              onChanged: (_) => setState(() => _error = null),
            ),
            if (more != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  more,
                  key: const Key('moreThanOwed'),
                  style: AppTextStyles.caption(color: muted),
                ),
              ),
            const SizedBox(height: 12),
            ListTile(
              key: const Key('payDate'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Date'),
              subtitle: Text(DateFormat('d MMM yyyy').format(_date)),
              trailing: const Icon(Icons.calendar_today, size: 18),
              onTap: _pickDate,
            ),
            TextField(
              key: const Key('payNote'),
              controller: _note,
              maxLength: maxSettlementNoteLength,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                counterText: '',
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  key: const Key('payError'),
                  style: AppTextStyles.body(color: AppTheme.owesText(context)),
                ),
              ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('paySave'),
              onPressed: _save,
              child: const Text('Save payment'),
            ),
          ],
        ),
      ),
    );
  }
}
