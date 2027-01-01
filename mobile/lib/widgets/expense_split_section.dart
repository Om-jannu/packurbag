import 'package:material_ui/material_ui.dart';
import '../data/split_models.dart';
import '../data/split_repository.dart';
import '../theme/app_theme.dart';
import '../utils.dart';
import '../utils/split_input.dart';
import '../utils/split_share.dart';
import 'people_chooser_sheet.dart';

/// Adds people to the trip's group and saves them on the phone.
typedef AddPeopleCallback = Future<AddPeopleResult?> Function(List<String> names);

/// With more people than this, custom shares are edited in a sheet instead of
/// inline fields.
const maxInlineShareEditors = 6;

/// What the form saves for a split expense.
class SplitDraftResult {
  const SplitDraftResult({required this.paidById, required this.shares, required this.mode, this.payers});

  /// The payer, or the largest payer when [payers] is set.
  final String paidById;

  /// Relative shares (see [ExpenseSplit.shares]).
  final Map<String, double> shares;
  final SplitMode mode;

  /// Percent of the total each payer paid, when several people paid.
  final Map<String, double>? payers;
}

String _typedText(double v) => formatAmountForInput((v * 1000000).round() / 1000000);

String _trimNumber(double v) => v.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

/// The state of the "Paid by / Split with" part of the expense form.
/// [paidById] null means the expense is not split. Shares are ratios: all 1 is
/// an equal split; in the other modes each chosen person has their own number
/// (a share, a percent or an exact amount).
class ExpenseSplitDraft extends ChangeNotifier {
  /// With [defaultToYou] (a new expense) and at least one person besides You,
  /// the draft starts as "paid by You, split equally between everyone". An
  /// existing expense without a split stays "Not split". [total] is the
  /// amount of the expense being edited, used to show exact amounts and what
  /// each payer paid.
  ExpenseSplitDraft(
    List<SplitPerson> people, {
    ExpenseSplit? existing,
    bool defaultToYou = false,
    this.recentIds = const [],
    this.onAddPeople,
    List<SplitPerson> former = const [],
    double? total,
  }) : _people = List.of(people) {
    // Removed people who took part in this expense stay in it, so editing
    // the expense does not change who paid or who shares.
    if (existing != null) {
      final used = {...existing.payerIds, ...existing.shares.keys};
      final here = {for (final p in people) p.id};
      for (final p in former) {
        if (used.contains(p.id) && here.add(p.id)) _people.add(p);
      }
    }
    final known = {for (final p in _people) p.id};
    if (existing != null && known.contains(existing.paidById)) {
      paidById = existing.paidById;
      for (final e in existing.shares.entries) {
        if (known.contains(e.key)) _shares[e.key] = e.value;
      }
      mode = existing.mode;
      if (mode == SplitMode.percent) {
        _typed.addAll(sharesToPercents(_shares));
      } else if (mode == SplitMode.exact && total != null && total > 0) {
        _typed.addAll(sharesToExact(_shares, total));
      }
      final payers = existing.payers;
      if (payers != null && total != null && total > 0) {
        severalPayers = true;
        _payerAmounts.addAll(sharesToExact(payers, total));
      }
    } else if (existing == null && defaultToYou && _people.length > 1 && known.contains(youPersonId)) {
      setPaidBy(youPersonId);
    }
  }

  final List<SplitPerson> _people;

  /// Person ids, most recently used first (see [TripSplit.recentIds]).
  final List<String> recentIds;

  /// Creates people in the trip's group; null (the default) disables adding.
  final AddPeopleCallback? onAddPeople;

  String? paidById;
  SplitMode mode = SplitMode.equal;

  /// True when the split is not equal (shares, percent or exact).
  bool get custom => mode != SplitMode.equal;

  /// Relative share per person taking part.
  final Map<String, double> _shares = {};

  /// Typed percent or exact amount per person (percent and exact modes).
  final Map<String, double> _typed = {};

  /// More than one person paid; [payerAmountOf] says how much each.
  bool severalPayers = false;
  final Map<String, double> _payerAmounts = {};

  List<SplitPerson> get people => List.unmodifiable(_people);
  int get addedCount => _people.where((p) => !p.isYou).length;
  bool get isSplit => paidById != null;
  Set<String> get chosen => _shares.keys.toSet();
  double shareOf(String personId) => _shares[personId] ?? 0;

  /// The typed percent or exact amount of [personId] (0 when empty).
  double typedOf(String personId) => _typed[personId] ?? 0;
  double payerAmountOf(String personId) => _payerAmounts[personId] ?? 0;
  bool get isEveryone => isSplit && _people.isNotEmpty && _shares.length == _people.length;

  SplitPerson? person(String id) {
    for (final p in _people) {
      if (p.id == id) return p;
    }
    return null;
  }

  void setPaidBy(String? id) {
    paidById = id;
    if (id == null) {
      severalPayers = false;
      _payerAmounts.clear();
    }
    // Everyone takes part by default, equally.
    if (id != null && _shares.isEmpty) {
      for (final p in _people) {
        _shares[p.id] = 1;
      }
    }
    notifyListeners();
  }

  /// Makes [ids] the people taking part (unknown ids are ignored). Someone
  /// who stays keeps their share; a new one gets 1. Choosing people on an
  /// expense that is not split starts a split paid by You.
  void setChosenIds(Set<String> ids) {
    final known = {for (final p in _people) p.id};
    _shares.removeWhere((id, _) => !ids.contains(id));
    _typed.removeWhere((id, _) => !ids.contains(id));
    for (final p in _people) {
      if (ids.contains(p.id) && known.contains(p.id)) _shares.putIfAbsent(p.id, () => 1);
    }
    if (paidById == null && _shares.isNotEmpty) paidById = youPersonId;
    notifyListeners();
  }

  void setChosen(String personId, bool chosen) {
    final next = this.chosen;
    chosen ? next.add(personId) : next.remove(personId);
    setChosenIds(next);
  }

  /// Creates [names] in the trip's group and returns everyone they refer to
  /// (people who already existed included). Null when adding is not possible.
  Future<AddPeopleResult?> addPeople(List<String> names) async {
    final add = onAddPeople;
    if (add == null || names.isEmpty) return null;
    final result = await add(names);
    if (result == null) return null;
    final known = {for (final p in _people) p.id};
    for (final p in result.split.people) {
      if (known.add(p.id)) _people.add(p);
    }
    notifyListeners();
    return result;
  }

  /// Switches how the split is entered. Going to percent or exact fills the
  /// fields from the current split (exact needs [total]); going back to equal
  /// or shares starts from equal shares.
  void setMode(SplitMode next, {double? total}) {
    if (next == mode) return;
    final ratios = mode == SplitMode.percent || mode == SplitMode.exact ? Map.of(_typed) : Map.of(_shares);
    final current = {
      for (final id in _shares.keys)
        if ((ratios[id] ?? 0) > 0) id: ratios[id]!,
    };
    mode = next;
    switch (next) {
      case SplitMode.equal:
      case SplitMode.shares:
        _typed.clear();
        for (final id in _shares.keys.toList()) {
          _shares[id] = 1;
        }
      case SplitMode.percent:
        _typed
          ..clear()
          ..addAll(sharesToPercents(current));
      case SplitMode.exact:
        _typed.clear();
        if (total != null && total > 0) _typed.addAll(sharesToExact(current, total));
    }
    notifyListeners();
  }

  /// Custom shares on (shares mode) or off (equal).
  void setCustom(bool value, {double? total}) => setMode(value ? SplitMode.shares : SplitMode.equal, total: total);

  void setShare(String personId, double? value) {
    if (value == null || !value.isFinite || value <= 0) {
      // An unusable number is kept as 0; validate() flags it.
      _shares[personId] = 0;
    } else {
      _shares[personId] = value;
    }
    notifyListeners();
  }

  /// A typed percent or exact amount; an unusable number is kept as 0.
  void setTyped(String personId, double? value) {
    _typed[personId] = value == null || !value.isFinite || value < 0 ? 0 : value;
    notifyListeners();
  }

  /// Turns "Several people paid" on or off. Turning it on starts with the
  /// current payer paying [total]; turning it off keeps the largest payer.
  void setSeveralPayers(bool value, {double? total}) {
    if (value == severalPayers || paidById == null) return;
    severalPayers = value;
    if (value) {
      _payerAmounts
        ..clear()
        ..[paidById!] = total != null && total > 0 ? total : 0;
    } else {
      final largest = _largestPayer();
      if (largest != null) paidById = largest;
      _payerAmounts.clear();
    }
    notifyListeners();
  }

  void setPayerAmount(String personId, double? value) {
    _payerAmounts[personId] = value == null || !value.isFinite || value < 0 ? 0 : value;
    notifyListeners();
  }

  String? _largestPayer() {
    String? best;
    for (final p in _people) {
      final v = _payerAmounts[p.id] ?? 0;
      if (v > 0 && (best == null || v > _payerAmounts[best]!)) best = p.id;
    }
    return best;
  }

  /// "You", "You + 4 people", "Asha + 3 people" (short, for any group size).
  String get peopleSummary {
    final ids = _shares.keys.toSet();
    final others = _people.where((p) => ids.contains(p.id) && !p.isYou).toList();
    final you = ids.contains(youPersonId);
    String count(int n) => n == 1 ? '1 person' : '$n people';
    if (you) return others.isEmpty ? 'You' : 'You + ${count(others.length)}';
    if (others.isEmpty) return 'Nobody';
    if (others.length == 1) return others.first.name;
    if (others.length == 2) return '${others[0].name} and ${others[1].name}';
    return '${others.first.name} + ${count(others.length - 1)}';
  }

  /// [peopleSummary] plus each person's part, e.g. "You + 4 people, 1,250
  /// INR each". The other modes say how the split is entered; no amount says
  /// nothing.
  String summary({double? total, String currency = ''}) {
    final base = peopleSummary;
    if (_shares.isEmpty) return base;
    switch (mode) {
      case SplitMode.shares:
        return '$base, custom shares';
      case SplitMode.percent:
        return '$base, by percent';
      case SplitMode.exact:
        return '$base, exact amounts';
      case SplitMode.equal:
        break;
    }
    if (total == null || total <= 0) return base;
    final each = formatShareAmount(total / _shares.length);
    return '$base, $each${currency.isEmpty ? '' : ' $currency'} each';
  }

  Map<String, double> get _typedOfChosen => {for (final id in _shares.keys) id: typedOf(id)};

  Map<String, double> get _payersTyped => {
        for (final p in _people)
          if (payerAmountOf(p.id) > 0) p.id: payerAmountOf(p.id),
      };

  /// How much is still to assign in percent or exact mode, as a short line;
  /// null in the other modes (or exact mode without an amount).
  String? leftToAssignText({double? total, String currency = ''}) {
    final cur = currency.isEmpty ? '' : ' $currency';
    if (mode == SplitMode.percent) {
      final left = checkPercents(_typedOfChosen).left;
      if (left == 0) return 'All 100% assigned';
      return left > 0 ? '${_trimNumber(left)}% left to assign' : '${_trimNumber(-left)}% too much';
    }
    if (mode == SplitMode.exact && total != null && total > 0) {
      final left = checkExact(_typedOfChosen, total).left;
      if (left == 0) return 'All ${total.toStringAsFixed(2)}$cur assigned';
      return left > 0
          ? '${left.toStringAsFixed(2)}$cur left to assign'
          : '${(-left).toStringAsFixed(2)}$cur too much';
    }
    return null;
  }

  /// The same for what the payers paid ("Several people paid").
  String? payersLeftText({double? total, String currency = ''}) {
    if (!severalPayers || total == null || total <= 0) return null;
    final cur = currency.isEmpty ? '' : ' $currency';
    final left = checkPayers(_payersTyped, total).left;
    if (left == 0) return 'All ${total.toStringAsFixed(2)}$cur accounted for (0.00$cur left to assign)';
    return left > 0
        ? '${left.toStringAsFixed(2)}$cur left to assign'
        : '${(-left).toStringAsFixed(2)}$cur too much';
  }

  /// Null when the split can be saved, otherwise what to tell the user.
  /// [total] is the expense amount as typed (needed to check exact amounts and
  /// what several payers paid).
  String? validate({double? total}) => sharesProblem(total: total) ?? payersProblem(total: total);

  /// What is wrong with who takes part and their shares, or null.
  String? sharesProblem({double? total}) {
    if (paidById == null) return null;
    if (_shares.isEmpty) return 'Choose who shares this expense.';
    switch (mode) {
      case SplitMode.equal:
        break;
      case SplitMode.shares:
        if (_shares.values.any((s) => s <= 0)) return 'Each share must be a number above 0.';
      case SplitMode.percent:
        final check = checkPercents(_typedOfChosen);
        if (!check.ok) return check.error;
        if (_typedOfChosen.values.any((v) => v <= 0)) return 'Each percentage must be above 0.';
      case SplitMode.exact:
        if (total == null || total <= 0) return 'Enter the expense amount first.';
        final check = checkExact(_typedOfChosen, total);
        if (!check.ok) return check.error;
        if (_typedOfChosen.values.any((v) => v <= 0)) return 'Each amount must be above 0.';
    }
    return null;
  }

  /// What is wrong with the amounts several payers paid, or null. The amounts
  /// must add up to the expense amount; until they do the expense cannot be
  /// saved.
  String? payersProblem({double? total}) {
    if (paidById == null) return null;
    if (severalPayers) {
      if (total == null || total <= 0) return 'Enter the expense amount first.';
      final payers = _payersTyped;
      if (payers.isEmpty) return 'Enter what each payer paid.';
      final check = checkPayers(payers, total);
      if (!check.ok) return check.error;
    }
    return null;
  }

  /// What to save, or null when the expense is not split. [total] converts
  /// exact amounts and payer amounts to the saved ratios.
  SplitDraftResult? build({double? total}) {
    final payer = paidById;
    if (payer == null) return null;
    final Map<String, double> shares;
    switch (mode) {
      case SplitMode.equal:
      case SplitMode.shares:
        shares = Map.of(_shares);
      case SplitMode.percent:
        shares = percentsToShares(_typedOfChosen);
      case SplitMode.exact:
        shares = total != null && total > 0 ? exactToShares(_typedOfChosen, total) : percentsToShares(_typedOfChosen);
    }
    Map<String, double>? payers;
    var resolvedPayer = payer;
    if (severalPayers && total != null && total > 0) {
      final typed = _payersTyped;
      if (typed.isNotEmpty) {
        payers = exactToShares(typed, typed.values.fold<double>(0, (a, b) => a + b));
        resolvedPayer = ExpenseSplit.largestPayer(payers);
      }
    }
    return SplitDraftResult(paidById: resolvedPayer, shares: shares, mode: mode, payers: payers);
  }

  /// The shares to save (relative, clamped by the repository), or null when
  /// the expense is not split.
  Map<String, double>? result({double? total}) => build(total: total)?.shares;
}

/// "Paid by" and "Split with" for the expense form. People are added in the
/// chooser sheet, so it shows even when only You are in the group.
class ExpenseSplitSection extends StatelessWidget {
  const ExpenseSplitSection({
    super.key,
    required this.draft,
    required this.amount,
    required this.currency,
    this.refresh,
  });

  final ExpenseSplitDraft draft;

  /// Rebuilds the amounts when the form's amount changes.
  final Listenable? refresh;

  /// The amount as typed in the form.
  final double? Function() amount;
  final String Function() currency;

  static const _modeLabels = {
    SplitMode.equal: 'Equal',
    SplitMode.shares: 'Shares',
    SplitMode.percent: 'Percent',
    SplitMode.exact: 'Exact',
  };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: refresh == null ? draft : Listenable.merge([draft, refresh!]),
      builder: (context, _) {
        final muted = AppTheme.textMuted(context, opacity: 0.6);
        final primary = AppTheme.textPrimary(context);
        final payer = draft.paidById == null ? null : draft.person(draft.paidById!);
        final total = amount();
        final summary = draft.summary(total: total, currency: currency());
        final inline = draft.chosen.length <= maxInlineShareEditors;
        final left = draft.leftToAssignText(total: total, currency: currency());
        final payersLeft = draft.payersLeftText(total: total, currency: currency());
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: !draft.severalPayers,
              label: draft.severalPayers
                  ? 'Paid by several people'
                  : 'Paid by ${payer?.name ?? 'nobody, not split'}. Change',
              excludeSemantics: true,
              child: InkWell(
                key: const Key('paidBy'),
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                onTap: draft.severalPayers ? null : () => showPayerChooserSheet(context, draft),
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'Paid by',
                    suffixIcon: draft.severalPayers ? null : const Icon(Icons.arrow_drop_down),
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 24),
                    child: Text(
                      draft.severalPayers ? 'Several people' : payer?.name ?? 'Not split',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
            ),
            if (draft.isSplit) ...[
              SwitchListTile(
                key: const Key('severalPayers'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Several people paid'),
                subtitle: const Text('Enter how much each person paid.'),
                value: draft.severalPayers,
                onChanged: (v) => draft.setSeveralPayers(v, total: total),
              ),
              if (draft.severalPayers) ...[
                if (draft.people.length <= maxInlineShareEditors)
                  for (final p in draft.people) PayerAmountRow(draft: draft, person: p, currency: currency())
                else
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton(
                      key: const Key('editPayerAmounts'),
                      onPressed: () => showPayerAmountsSheet(context, draft, amount: amount, currency: currency),
                      child: const Text('Enter amounts paid'),
                    ),
                  ),
                if (payersLeft != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      payersLeft,
                      key: const Key('leftToPay'),
                      style: AppTextStyles.caption(color: _leftColor(context, payersLeft)),
                    ),
                  ),
              ],
            ],
            if (!draft.isSplit)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  key: const Key('startSplit'),
                  onPressed: () => draft.people.length > 1
                      ? draft.setPaidBy(youPersonId)
                      : showPeopleChooserSheet(context, draft),
                  child: const Text('Split with people'),
                ),
              )
            else ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text('Split with', style: AppTextStyles.label(color: muted)),
                  ),
                  TextButton(
                    key: const Key('choosePeople'),
                    onPressed: () => showPeopleChooserSheet(context, draft),
                    child: const Text('Choose people'),
                  ),
                ],
              ),
              Semantics(
                container: true,
                label: 'Split with ${draft.isEveryone ? 'everyone' : draft.peopleSummary}. $summary',
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      draft.isEveryone ? 'Everyone' : 'Chosen people',
                      key: const Key('splitWithValue'),
                      style: AppTextStyles.bodyBold(color: primary),
                    ),
                    const SizedBox(height: 2),
                    Text(summary, key: const Key('splitSummary'), style: AppTextStyles.body(color: muted)),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              SegmentedButton<SplitMode>(
                key: const Key('splitMode'),
                showSelectedIcon: false,
                segments: [
                  for (final m in SplitMode.values)
                    ButtonSegment(value: m, label: Text(_modeLabels[m]!, key: Key('mode_${m.name}'))),
                ],
                selected: {draft.mode},
                onSelectionChanged: (s) => draft.setMode(s.first, total: total),
              ),
              if (draft.mode == SplitMode.shares)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'For example 2 and 1 and 1 when one person had more.',
                    style: AppTextStyles.caption(color: muted),
                  ),
                ),
              if (draft.mode == SplitMode.exact && (total == null || total <= 0))
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Enter the expense amount first.', style: AppTextStyles.caption(color: muted)),
                ),
              if (draft.custom && draft.chosen.isNotEmpty)
                if (inline)
                  for (final p in draft.people.where((p) => draft.chosen.contains(p.id)))
                    SplitShareRow(
                      key: ValueKey('${draft.mode.name}_${p.id}'),
                      draft: draft,
                      person: p,
                      total: total,
                      currency: currency(),
                    )
                else
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton(
                      key: const Key('customizeAmounts'),
                      onPressed: () => showCustomShareSheet(
                        context,
                        draft,
                        amount: amount,
                        currency: currency,
                      ),
                      child: Text('Customize amounts (${draft.chosen.length} people)'),
                    ),
                  ),
              if (left != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    left,
                    key: const Key('leftToAssign'),
                    style: AppTextStyles.caption(color: _leftColor(context, left)),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}

/// Teal (light) or amber (dark) when the numbers add up, coral while they don't.
Color _leftColor(BuildContext context, String text) =>
    text.startsWith('All ') ? AppTheme.owedText(context) : AppTheme.owesText(context);

/// One person's name, part of the amount and the field for their share,
/// percent or exact amount (by [ExpenseSplitDraft.mode]).
class SplitShareRow extends StatelessWidget {
  const SplitShareRow({
    super.key,
    required this.draft,
    required this.person,
    required this.total,
    required this.currency,
  });

  final ExpenseSplitDraft draft;
  final SplitPerson person;
  final double? total;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final amount = total;
    final mode = draft.mode;
    String? part;
    if (amount != null && amount > 0) {
      if (mode == SplitMode.shares) {
        final totalShares = draft.chosen.fold<double>(0, (sum, id) => sum + draft.shareOf(id));
        if (totalShares > 0) {
          part = '${(amount * draft.shareOf(person.id) / totalShares).toStringAsFixed(2)} $currency';
        }
      } else if (mode == SplitMode.percent && draft.typedOf(person.id) > 0) {
        part = '${(amount * draft.typedOf(person.id) / 100).toStringAsFixed(2)} $currency';
      }
    }
    final (label, keyPrefix, value) = switch (mode) {
      SplitMode.percent => ('Percent', 'percent', draft.typedOf(person.id)),
      SplitMode.exact => ('Amount', 'exact', draft.typedOf(person.id)),
      _ => ('Share', 'share', draft.shareOf(person.id)),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(person.name, overflow: TextOverflow.ellipsis),
                if (part != null)
                  Text(
                    part,
                    key: Key('part_${person.id}'),
                    style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.6)),
                  ),
              ],
            ),
          ),
          SizedBox(
            width: 96,
            child: Semantics(
              label: '$label for ${person.name}',
              child: TextFormField(
                key: Key('${keyPrefix}_${person.id}'),
                initialValue: value > 0 || mode == SplitMode.shares ? _typedText(value) : '',
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textAlign: TextAlign.end,
                decoration: InputDecoration(
                  labelText: label,
                  isDense: true,
                  suffixText: mode == SplitMode.percent ? '%' : null,
                ),
                onChanged: (text) {
                  final v = parseAmount(text);
                  mode == SplitMode.shares ? draft.setShare(person.id, v) : draft.setTyped(person.id, v);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One person's field for what they paid ("Several people paid").
class PayerAmountRow extends StatelessWidget {
  const PayerAmountRow({super.key, required this.draft, required this.person, required this.currency});

  final ExpenseSplitDraft draft;
  final SplitPerson person;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final value = draft.payerAmountOf(person.id);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(person.name, overflow: TextOverflow.ellipsis)),
          SizedBox(
            width: 120,
            child: Semantics(
              label: 'Amount paid by ${person.name}',
              child: TextFormField(
                key: Key('payer_${person.id}'),
                initialValue: value > 0 ? _typedText(value) : '',
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                textAlign: TextAlign.end,
                decoration: InputDecoration(labelText: 'Paid', isDense: true, suffixText: currency),
                onChanged: (text) => draft.setPayerAmount(person.id, parseAmount(text)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
