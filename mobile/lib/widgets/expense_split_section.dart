import 'package:flutter/material.dart';

import '../data/split_models.dart';
import '../theme/app_theme.dart';
import '../utils.dart';

/// The state of the "Paid by / Split between" part of the expense form.
/// [paidById] null means the expense is not split. Shares are ratios: all 1 is
/// an equal split; in custom mode each chosen person has their own number.
class ExpenseSplitDraft extends ChangeNotifier {
  /// With [defaultToYou] (a new expense) the draft starts as "paid by You,
  /// split equally between everyone including You". An existing expense
  /// without a split stays "Not split".
  ExpenseSplitDraft(this.people, {ExpenseSplit? existing, bool defaultToYou = false}) {
    final known = {for (final p in people) p.id};
    if (existing != null && known.contains(existing.paidById)) {
      paidById = existing.paidById;
      for (final e in existing.shares.entries) {
        if (known.contains(e.key)) _shares[e.key] = e.value;
      }
      custom = !existing.isEqual;
    } else if (existing == null && defaultToYou && known.contains(youPersonId)) {
      setPaidBy(youPersonId);
    }
  }

  final List<SplitPerson> people;
  String? paidById;
  bool custom = false;

  /// Share text typed per person in custom mode (kept so typing is not reset).
  final Map<String, double> _shares = {};

  Set<String> get chosen => _shares.keys.toSet();

  double shareOf(String personId) => _shares[personId] ?? 0;

  void setPaidBy(String? id) {
    paidById = id;
    // Everyone takes part by default, equally.
    if (id != null && _shares.isEmpty) {
      for (final p in people) {
        _shares[p.id] = 1;
      }
    }
    notifyListeners();
  }

  void setChosen(String personId, bool chosen) {
    if (chosen) {
      _shares[personId] = _shares[personId] ?? 1;
    } else {
      _shares.remove(personId);
    }
    notifyListeners();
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
      // An unusable number is kept as the smallest share; validate() flags it.
      _shares[personId] = 0;
    } else {
      _shares[personId] = value;
    }
    notifyListeners();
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

/// "Paid by" and "Split between" for the expense form. Shown only when the
/// trip has at least two people (the form decides).
class ExpenseSplitSection extends StatelessWidget {
  const ExpenseSplitSection({
    super.key,
    required this.draft,
    required this.amount,
    required this.currency,
    this.refresh,
  });

  final ExpenseSplitDraft draft;

  /// Rebuilds the per-person amounts when the form's amount changes.
  final Listenable? refresh;

  /// The amount as typed in the form, so each person's part can be shown.
  final double? Function() amount;
  final String Function() currency;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: refresh == null ? draft : Listenable.merge([draft, refresh!]),
      builder: (context, _) {
        final muted = AppTheme.textMuted(context, opacity: 0.6);
        final totalShares = draft.chosen.fold<double>(0, (sum, id) => sum + draft.shareOf(id));
        final total = amount();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String?>(
              key: const Key('paidBy'),
              initialValue: draft.paidById,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Paid by'),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('Not split')),
                for (final p in draft.people) DropdownMenuItem<String?>(value: p.id, child: Text(p.name)),
              ],
              onChanged: draft.setPaidBy,
            ),
            if (draft.paidById != null) ...[
              const SizedBox(height: 8),
              Text('Split between', style: AppTextStyles.label(color: muted)),
              for (final p in draft.people)
                Row(
                  children: [
                    Expanded(
                      child: CheckboxListTile(
                        key: Key('splitWith_${p.id}'),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(p.name),
                        subtitle: draft.chosen.contains(p.id) && total != null && totalShares > 0
                            ? Text(
                                '${(total * draft.shareOf(p.id) / totalShares).toStringAsFixed(2)} ${currency()}',
                                key: Key('part_${p.id}'),
                              )
                            : null,
                        value: draft.chosen.contains(p.id),
                        onChanged: (v) => draft.setChosen(p.id, v ?? false),
                      ),
                    ),
                    if (draft.custom && draft.chosen.contains(p.id))
                      SizedBox(
                        width: 72,
                        child: TextFormField(
                          key: Key('share_${p.id}'),
                          initialValue: formatAmountForInput(draft.shareOf(p.id)),
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          textAlign: TextAlign.end,
                          decoration: const InputDecoration(labelText: 'Share', isDense: true),
                          onChanged: (text) => draft.setShare(p.id, parseAmount(text)),
                        ),
                      ),
                  ],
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
            ],
          ],
        );
      },
    );
  }
}
