import 'package:material_ui/material_ui.dart';
import '../data/split_models.dart';
import '../theme/app_theme.dart';
import 'expense_split_section.dart';

/// Opens a bottom sheet over the expense form with no field focused. Closing a
/// route gives focus back to the field that had it, which reopened the
/// keyboard behind the chooser. The form's fields are left unfocused before
/// the sheet opens and again once it has closed, so nothing is focused after.
Future<T?> _showSheet<T>(BuildContext context, WidgetBuilder builder) async {
  FocusManager.instance.primaryFocus?.unfocus();
  final result = await showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: builder,
  );
  FocusManager.instance.primaryFocus?.unfocus();
  return result;
}

/// Opens the searchable "Split with" sheet for [draft]. Done applies the
/// choice to the draft; closing the sheet any other way changes nothing.
Future<void> showPeopleChooserSheet(BuildContext context, ExpenseSplitDraft draft) =>
    _showSheet<void>(context, (_) => PeopleChooserSheet(draft: draft));

/// Opens the same searchable sheet to pick who paid (or "Not split").
Future<void> showPayerChooserSheet(BuildContext context, ExpenseSplitDraft draft) =>
    _showSheet<void>(context, (_) => PeopleChooserSheet(draft: draft, pickPayer: true));

/// A scrollable editor of each chosen person's share, for many people.
Future<void> showCustomShareSheet(
  BuildContext context,
  ExpenseSplitDraft draft, {
  required double? Function() amount,
  required String Function() currency,
}) =>
    _showSheet<void>(
      context,
      (_) => _CustomShareSheet(draft: draft, amount: amount, currency: currency),
    );

/// A scrollable editor of what each person paid, for many people.
Future<void> showPayerAmountsSheet(
  BuildContext context,
  ExpenseSplitDraft draft, {
  required double? Function() amount,
  required String Function() currency,
}) =>
    _showSheet<void>(
      context,
      (_) => _CustomShareSheet(draft: draft, amount: amount, currency: currency, payers: true),
    );

/// Search, select and add people. One list (ListView.builder) serves any
/// group size: the chosen people are chips at the top, and a name that does
/// not exist yet can be added right here, one at a time or several at once.
class PeopleChooserSheet extends StatefulWidget {
  const PeopleChooserSheet({super.key, required this.draft, this.pickPayer = false});

  final ExpenseSplitDraft draft;

  /// Pick one payer (tap closes the sheet) instead of the people taking part.
  final bool pickPayer;

  @override
  State<PeopleChooserSheet> createState() => _PeopleChooserSheetState();
}

class _PeopleChooserSheetState extends State<PeopleChooserSheet> {
  final _search = TextEditingController();
  final _bulk = TextEditingController();
  // A new split starts with You taking part.
  late final Set<String> _selected =
      widget.draft.isSplit ? widget.draft.chosen : {youPersonId};
  bool _except = false;
  bool _bulkOpen = false;
  bool _busy = false;
  String? _bulkMessage;

  ExpenseSplitDraft get _draft => widget.draft;

  @override
  void dispose() {
    _search.dispose();
    _bulk.dispose();
    super.dispose();
  }

  Set<String> get _allIds => {for (final p in _draft.people) p.id};

  /// The people who will take part when Done is pressed.
  Set<String> get _result => _except ? _allIds.difference(_selected) : {..._selected}.intersection(_allIds);

  /// You first, then people used recently, then the rest in group order.
  List<SplitPerson> _ordered() {
    final people = _draft.people;
    final byId = {for (final p in people) p.id: p};
    final out = <SplitPerson>[];
    final seen = <String>{};
    void add(SplitPerson? p) {
      if (p != null && seen.add(p.id)) out.add(p);
    }

    add(byId[youPersonId]);
    for (final id in _draft.recentIds) {
      add(byId[id]);
    }
    people.forEach(add);
    return out;
  }

  /// New names typed in the search field (not yet in the group).
  List<String> _newNames() {
    final exists = {for (final p in _draft.people) p.name.toLowerCase()};
    return [
      for (final n in parseSplitNames(_search.text))
        if (!exists.contains(n.toLowerCase())) n,
    ];
  }

  bool get _full => _draft.addedCount >= maxSplitPeople;

  void _toggle(String id, bool on) => setState(() => on ? _selected.add(id) : _selected.remove(id));

  void _setExcept(bool on) => setState(() {
        if (on == _except) return;
        _except = on;
        // Keep who takes part the same: the listed people flip sides.
        final now = _allIds.difference(_selected);
        _selected
          ..clear()
          ..addAll(now);
      });

  /// Makes [people] take part (or stop being excluded in except mode).
  void _include(Iterable<SplitPerson> people) {
    for (final p in people) {
      _except ? _selected.remove(p.id) : _selected.add(p.id);
    }
  }

  Future<void> _addTyped() async {
    final names = _newNames();
    if (names.isEmpty || _busy || _full) return;
    setState(() => _busy = true);
    final result = await _draft.addPeople(names);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (result == null) return;
      _search.clear();
      if (widget.pickPayer) return;
      _include(result.people);
    });
    if (result != null && widget.pickPayer && result.people.isNotEmpty) {
      _draft.setPaidBy(result.people.first.id);
      if (mounted) Navigator.pop(context);
    }
  }

  Future<void> _addBulk() async {
    final names = parseSplitNames(_bulk.text);
    if (names.isEmpty || _busy) return;
    setState(() => _busy = true);
    final result = await _draft.addPeople(names);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (result == null) {
        _bulkMessage = 'Could not add people.';
        return;
      }
      _include(result.people);
      _bulk.clear();
      final parts = <String>[
        result.added == 1 ? 'Added 1 person.' : 'Added ${result.added} people.',
        if (result.skippedExisting > 0) '${result.skippedExisting} already in the group.',
        if (result.skippedForLimit > 0)
          '${result.skippedForLimit} not added: up to $maxSplitPeople people.',
      ];
      _bulkMessage = parts.join(' ');
    });
  }

  void _done() {
    _draft.setChosenIds(_result);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    // The sheet shrinks with the keyboard so the list and buttons stay visible.
    final maxHeight = (media.size.height - keyboard) * 0.92;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SizedBox(
        height: maxHeight,
        child: ListenableBuilder(
          listenable: _draft,
          builder: (context, _) => widget.pickPayer ? _payerBody(context) : _peopleBody(context),
        ),
      ),
    );
  }

  Widget _searchField({required String hint}) {
    final hasAdd = _newNames().isNotEmpty && !_full;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: TextField(
        key: const Key('peopleSearch'),
        controller: _search,
        maxLength: maxSplitNameLength * 3,
        textInputAction: hasAdd ? TextInputAction.done : TextInputAction.search,
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _addTyped(),
        decoration: InputDecoration(
          hintText: hint,
          counterText: '',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _search.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(_search.clear),
                ),
        ),
      ),
    );
  }

  Widget _addRow() {
    final names = _newNames();
    if (names.isEmpty) return const SizedBox.shrink();
    if (_full) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text('Up to $maxSplitPeople people', key: Key('peopleFull')),
      );
    }
    final label = names.length == 1 ? 'Add "${names.first}"' : 'Add ${names.length} people';
    return ListTile(
      key: const Key('addPersonRow'),
      minTileHeight: 48,
      leading: const Icon(Icons.person_add_alt_1),
      title: Text(label),
      onTap: _busy ? null : _addTyped,
    );
  }

  List<SplitPerson> _filtered() {
    final q = _search.text.trim().toLowerCase();
    final all = _ordered();
    if (q.isEmpty) return all;
    return [for (final p in all) if (p.name.toLowerCase().contains(q)) p];
  }

  Widget _payerBody(BuildContext context) {
    final people = _filtered();
    final q = _search.text.trim();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text('Paid by', style: AppTextStyles.sectionTitle(color: AppTheme.textPrimary(context))),
        ),
        _searchField(hint: 'Search or add a person'),
        Expanded(
          child: ListView.builder(
            itemCount: people.length + 2,
            itemBuilder: (context, i) {
              if (i == 0) return _addRow();
              if (i == 1) {
                if (q.isNotEmpty) return const SizedBox.shrink();
                return ListTile(
                  key: const Key('pick_none'),
                  minTileHeight: 48,
                  title: const Text('Not split'),
                  selected: _draft.paidById == null,
                  trailing: _draft.paidById == null ? const Icon(Icons.check) : null,
                  onTap: () {
                    _draft.setPaidBy(null);
                    Navigator.pop(context);
                  },
                );
              }
              final p = people[i - 2];
              final selected = _draft.paidById == p.id;
              return ListTile(
                key: Key('pick_${p.id}'),
                minTileHeight: 48,
                title: Text(p.name),
                selected: selected,
                trailing: selected ? const Icon(Icons.check) : null,
                onTap: () {
                  _draft.setPaidBy(p.id);
                  Navigator.pop(context);
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _peopleBody(BuildContext context) {
    final people = _filtered();
    final primary = AppTheme.textPrimary(context);
    final muted = AppTheme.textMuted(context, opacity: 0.6);
    final total = _draft.people.length;
    final searching = _search.text.trim().isNotEmpty;
    final result = _result;
    final chips = _draft.people.where((p) => _selected.contains(p.id)).toList();
    final status = _except
        ? 'Everyone except ${_selected.length}: ${result.length} of $total take part'
        : '${_selected.length} of $total selected';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text('Split with', style: AppTextStyles.sectionTitle(color: primary)),
        ),
        SwitchListTile(
          key: const Key('exceptSwitch'),
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          title: const Text('Split with everyone except'),
          subtitle: const Text('Pick the people who are not included.'),
          value: _except,
          onChanged: _setExcept,
        ),
        if (chips.isNotEmpty)
          Container(
            constraints: const BoxConstraints(maxHeight: 104),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SingleChildScrollView(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final p in chips)
                      InputChip(
                        key: Key('chip_${p.id}'),
                        label: Text(_except ? 'Not ${p.name}' : p.name),
                        onDeleted: () => _toggle(p.id, false),
                        deleteButtonTooltipMessage:
                            _except ? 'Include ${p.name} again' : 'Remove ${p.name} from the split',
                      ),
                  ],
                ),
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(status, key: const Key('chooserStatus'), style: AppTextStyles.caption(color: muted)),
              ),
              TextButton(
                key: const Key('selectAll'),
                onPressed: () => setState(() {
                  for (final p in people) {
                    _selected.add(p.id);
                  }
                }),
                child: Text(searching ? 'Select shown' : 'Select all'),
              ),
              TextButton(
                key: const Key('clearAll'),
                onPressed: () => setState(() {
                  if (_search.text.trim().isEmpty) {
                    _selected.clear();
                  } else {
                    for (final p in people) {
                      _selected.remove(p.id);
                    }
                  }
                }),
                child: Text(searching ? 'Clear shown' : 'Clear'),
              ),
            ],
          ),
        ),
        _searchField(hint: 'Search or add a person'),
        Expanded(
          child: ListView.builder(
            itemCount: people.length + 1,
            itemBuilder: (context, i) {
              if (i == 0) return _addRow();
              final p = people[i - 1];
              return CheckboxListTile(
                key: Key('pick_${p.id}'),
                dense: true,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(p.name),
                value: _selected.contains(p.id),
                onChanged: (v) => _toggle(p.id, v ?? false),
              );
            },
          ),
        ),
        _bulkArea(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: FilledButton(
            key: const Key('chooserDone'),
            onPressed: result.isEmpty ? null : _done,
            child: Text(result.isEmpty ? 'Choose at least one person' : 'Done (${result.length})'),
          ),
        ),
      ],
    );
  }

  Widget _bulkArea() {
    if (!_bulkOpen) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: TextButton.icon(
            key: const Key('addSeveral'),
            onPressed: _full ? null : () => setState(() => _bulkOpen = true),
            icon: const Icon(Icons.group_add),
            label: Text(_full ? 'Up to $maxSplitPeople people' : 'Add several people'),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  key: const Key('bulkAddField'),
                  controller: _bulk,
                  minLines: 1,
                  maxLines: 3,
                  maxLength: 2000,
                  keyboardType: TextInputType.multiline,
                  decoration: const InputDecoration(
                    labelText: 'Add several people',
                    hintText: 'Asha, Ravi, Meena',
                    helperText: 'Separate names with commas, semicolons or new lines. New people stay in the trip group even if you cancel the expense.',
                    counterText: '',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: FilledButton.tonal(
                  key: const Key('bulkAddButton'),
                  style: FilledButton.styleFrom(minimumSize: const Size(72, 52)),
                  onPressed: _busy ? null : _addBulk,
                  child: const Text('Add'),
                ),
              ),
            ],
          ),
          if (_bulkMessage != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(_bulkMessage!, key: const Key('bulkAddResult')),
            ),
        ],
      ),
    );
  }
}

class _CustomShareSheet extends StatelessWidget {
  const _CustomShareSheet({required this.draft, required this.amount, required this.currency, this.payers = false});

  final ExpenseSplitDraft draft;
  final double? Function() amount;
  final String Function() currency;

  /// Edit what each person paid instead of the shares.
  final bool payers;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: (media.size.height - keyboard) * 0.92),
        child: ListenableBuilder(
          listenable: draft,
          builder: (context, _) {
            final people = payers ? draft.people : draft.people.where((p) => draft.chosen.contains(p.id)).toList();
            // Done is blocked until the numbers add up, with the reason shown.
            final problem = payers ? draft.payersProblem(total: amount()) : draft.sharesProblem(total: amount());
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: Text(
                    payers ? 'Amounts paid' : 'Customize amounts',
                    style: AppTextStyles.sectionTitle(color: AppTheme.textPrimary(context)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(
                    payers
                        ? 'Enter how much each person paid. Together they must add up to the expense amount.'
                        : switch (draft.mode) {
                            SplitMode.percent => 'Enter each percentage. Together they must add up to 100.',
                            SplitMode.exact => 'Enter each amount. Together they must add up to the expense amount.',
                            _ => 'Enter each share as a number. 2 and 1 and 1 gives the first person half.',
                          },
                    style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.6)),
                  ),
                ),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: people.length,
                    itemBuilder: (context, i) => payers
                        ? PayerAmountRow(
                            key: ValueKey('payerRow_${people[i].id}'),
                            draft: draft,
                            person: people[i],
                            currency: currency(),
                          )
                        : SplitShareRow(
                            key: ValueKey('customRow_${people[i].id}'),
                            draft: draft,
                            person: people[i],
                            total: amount(),
                            currency: currency(),
                          ),
                  ),
                ),
                if (problem != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Text(
                      problem,
                      key: const Key('customProblem'),
                      style: AppTextStyles.caption(color: Theme.of(context).colorScheme.error),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: FilledButton(
                    key: const Key('customDone'),
                    onPressed: problem == null ? () => Navigator.pop(context) : null,
                    child: const Text('Done'),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
