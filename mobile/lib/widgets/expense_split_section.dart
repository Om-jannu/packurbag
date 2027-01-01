import 'package:flutter/material.dart';
import '../data/split_models.dart';
import '../data/split_repository.dart';
import '../theme/app_theme.dart';
import '../utils.dart';
import '../utils/split_share.dart';
import 'people_chooser_sheet.dart';

/// Adds people to the trip's group and saves them on the phone.
typedef AddPeopleCallback = Future<AddPeopleResult?> Function(List<String> names);

/// With more people than this, custom shares are edited in a sheet instead of
/// inline fields.
const maxInlineShareEditors = 6;

/// The state of the "Paid by / Split with" part of the expense form.
/// [paidById] null means the expense is not split. Shares are ratios: all 1 is
/// an equal split; in custom mode each chosen person has their own number.
class ExpenseSplitDraft extends ChangeNotifier {
  /// With [defaultToYou] (a new expense) and at least one person besides You,
  /// the draft starts as "paid by You, split equally between everyone". An
  /// existing expense without a split stays "Not split".
  ExpenseSplitDraft(
    List<SplitPerson> people, {
    ExpenseSplit? existing,
    bool defaultToYou = false,
    this.recentIds = const [],
    this.onAddPeople,
    List<SplitPerson> former = const [],
  }) : _people = List.of(people) {
    // Removed people who took part in this expense stay in it, so editing
    // the expense does not change who paid or who shares.
    if (existing != null) {
      final used = {existing.paidById, ...existing.shares.keys};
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
      custom = !existing.isEqual;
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
  bool custom = false;

  /// Relative share per person taking part.
  final Map<String, double> _shares = {};

  List<SplitPerson> get people => List.unmodifiable(_people);
  int get addedCount => _people.where((p) => !p.isYou).length;
  bool get isSplit => paidById != null;
  Set<String> get chosen => _shares.keys.toSet();
  double shareOf(String personId) => _shares[personId] ?? 0;
  bool get isEveryone => isSplit && _people.isNotEmpty && _shares.length == _people.length;

  SplitPerson? person(String id) {
    for (final p in _people) {
      if (p.id == id) return p;
    }
    return null;
  }

  void setPaidBy(String? id) {
    paidById = id;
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

  void setCustom(bool value) {
    custom = value;
    if (!value) {
      for (final id in _shares.keys.toList()) {
        _shares[id] = 1;
      }
    }
    notifyListeners();
  }

  void setShare(String personId, double? value) {
    if (value == null || !value.isFinite || value <= 0) {
      // An unusable number is kept as 0; validate() flags it.
      _shares[personId] = 0;
    } else {
      _shares[personId] = value;
    }
    notifyListeners();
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
  /// INR each". Unequal shares say "custom shares"; no amount says nothing.
  String summary({double? total, String currency = ''}) {
    final base = peopleSummary;
    if (_shares.isEmpty) return base;
    if (custom) return '$base, custom shares';
    if (total == null || total <= 0) return base;
    final each = formatShareAmount(total / _shares.length);
    return '$base, $each${currency.isEmpty ? '' : ' $currency'} each';
  }

  /// Null when the split can be saved, otherwise what to tell the user.
  String? validate() {
    if (paidById == null) return null;
    if (_shares.isEmpty) return 'Choose who shares this expense.';
    if (custom && _shares.values.any((s) => s <= 0)) return 'Each share must be a number above 0.';
    return null;
  }

  /// The shares to save (relative, clamped by the repository), or null when
  /// the expense is not split.
  Map<String, double>? result() => paidById == null ? null : Map.of(_shares);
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
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              label: 'Paid by ${payer?.name ?? 'nobody, not split'}. Change',
              excludeSemantics: true,
              child: InkWell(
                key: const Key('paidBy'),
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                onTap: () => showPayerChooserSheet(context, draft),
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Paid by',
                    suffixIcon: Icon(Icons.arrow_drop_down),
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 24),
                    child: Text(payer?.name ?? 'Not split', overflow: TextOverflow.ellipsis),
                  ),
                ),
              ),
            ),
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
              SwitchListTile(
                key: const Key('customShares'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Custom shares'),
                subtitle: const Text('For example 2 and 1 and 1 when one person had more.'),
                value: draft.custom,
                onChanged: draft.setCustom,
              ),
              if (draft.custom && draft.chosen.isNotEmpty)
                if (inline)
                  for (final p in draft.people.where((p) => draft.chosen.contains(p.id)))
                    SplitShareRow(draft: draft, person: p, total: total, currency: currency())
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
            ],
          ],
        );
      },
    );
  }
}

/// One person's name, part of the amount and share field (custom shares).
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
    final totalShares = draft.chosen.fold<double>(0, (sum, id) => sum + draft.shareOf(id));
    final amount = total;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(person.name, overflow: TextOverflow.ellipsis),
                if (amount != null && totalShares > 0)
                  Text(
                    '${(amount * draft.shareOf(person.id) / totalShares).toStringAsFixed(2)} $currency',
                    key: Key('part_${person.id}'),
                    style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.6)),
                  ),
              ],
            ),
          ),
          SizedBox(
            width: 88,
            child: Semantics(
              label: 'Share for ${person.name}',
              child: TextFormField(
              key: Key('share_${person.id}'),
              initialValue: formatAmountForInput(draft.shareOf(person.id)),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textAlign: TextAlign.end,
              decoration: const InputDecoration(labelText: 'Share', isDense: true),
              onChanged: (text) => draft.setShare(person.id, parseAmount(text)),
            ),
            ),
          ),
        ],
      ),
    );
  }
}
