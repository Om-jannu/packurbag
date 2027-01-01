// Expense splitting with named people. Local only: no accounts, no contact
// data, nothing is sent to the server. These plain classes (not freezed)
// never come from the server. Reading is tolerant, because the saved copy is
// plain JSON that could be damaged or edited.

import '../utils/upi_id.dart';

/// Most people a user can add besides themselves ("You" is always extra).
const maxSplitPeople = 50;

/// Most removed (former) people kept for old expenses.
const maxFormerSplitPeople = 200;

/// Reserved id of the signed-in user inside every trip's split group.
const youPersonId = 'you';
const youPersonName = 'You';
const maxSplitNameLength = 40;
const minSplitShare = 0.01;
const maxSplitShare = 1000.0;

/// A person who shares costs on a trip. [id] is local to the trip. [upi] is
/// the person's UPI id, typed by the user and kept on this phone only.
class SplitPerson {
  const SplitPerson({required this.id, required this.name, this.upi});

  final String id;
  final String name;
  final String? upi;

  bool get isYou => id == youPersonId;

  /// The signed-in user, always first in a trip's group.
  static const you = SplitPerson(id: youPersonId, name: youPersonName);

  SplitPerson copyWith({String? name, String? upi, bool clearUpi = false}) =>
      SplitPerson(id: id, name: name ?? this.name, upi: clearUpi ? null : (upi ?? this.upi));

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'upi': ?upi};

  static SplitPerson? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = cleanSplitName(json['name']);
    if (id is! String || id.isEmpty || id.length > 64 || name == null) return null;
    final rawUpi = json['upi'];
    return SplitPerson(id: id, name: name, upi: rawUpi is String ? normalizeUpiId(rawUpi) : null);
  }

  @override
  bool operator ==(Object other) =>
      other is SplitPerson && other.id == id && other.name == name && other.upi == upi;

  @override
  int get hashCode => Object.hash(id, name, upi);
}

/// Trims [raw] and cuts it to [maxSplitNameLength]; null when nothing is left.
String? cleanSplitName(Object? raw) {
  if (raw is! String) return null;
  final collapsed = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (collapsed.isEmpty) return null;
  return collapsed.length > maxSplitNameLength ? collapsed.substring(0, maxSplitNameLength).trimRight() : collapsed;
}

/// Most names read from one typed or pasted input.
const maxSplitNamesPerInput = 200;

/// Names typed or pasted in one go ("Asha, Ravi; Meena" or one per line):
/// split at commas, semicolons and line breaks, each one cleaned with
/// [cleanSplitName], blanks dropped and repeats (any letter case) removed.
List<String> parseSplitNames(String raw) {
  final seen = <String>{};
  final names = <String>[];
  for (final part in raw.split(RegExp(r'[,;\n\r]'))) {
    final name = cleanSplitName(part);
    if (name == null || !seen.add(name.toLowerCase())) continue;
    names.add(name);
    if (names.length >= maxSplitNamesPerInput) break;
  }
  return names;
}

/// How the shares of an expense were entered. Equal and shares are ratios
/// (all 1, or the user's numbers); percent and exact are saved as ratios too
/// (the percentages, or amount / total * 100), so one code path does the maths.
enum SplitMode { equal, shares, percent, exact }

/// Smallest payer part (percent of the total) that is kept.
const minPayerPercent = 0.000001;

/// Who paid for one expense and how it is shared. [shares] maps each person
/// who takes part to a relative share: every share 1 is an equal split, 2:1:1
/// gives the first person half. [payers], when several people paid, maps each
/// payer to the percent of the total they paid (summing to 100); [paidById] is
/// then the largest payer, so an older build that only knows one payer still
/// loads the data.
class ExpenseSplit {
  const ExpenseSplit({
    required this.expenseId,
    required this.paidById,
    required this.shares,
    SplitMode? mode,
    this.payers,
  }) : _mode = mode;

  final String expenseId;
  final String paidById;
  final Map<String, double> shares;
  final Map<String, double>? payers;
  final SplitMode? _mode;

  bool get isEqual => shares.values.every((s) => s == shares.values.first);

  SplitMode get _defaultMode => isEqual ? SplitMode.equal : SplitMode.shares;

  SplitMode get mode => _mode ?? _defaultMode;

  /// Everyone who paid: the payers, or just [paidById].
  List<String> get payerIds => payers == null ? [paidById] : payers!.keys.toList();

  /// The person with the largest part of [payers] (first on ties).
  static String largestPayer(Map<String, double> payers) {
    String? best;
    for (final e in payers.entries) {
      if (best == null || e.value > payers[best]!) best = e.key;
    }
    return best!;
  }

  /// [raw] payers cleaned: known ids only, each above 0 and at most 100,
  /// summing to 100 within 0.01; null when that is not the case.
  static Map<String, double>? cleanPayers(Object? raw, Set<String> personIds) {
    if (raw is! Map || raw.isEmpty) return null;
    final out = <String, double>{};
    var sum = 0.0;
    for (final e in raw.entries) {
      final k = e.key;
      final v = e.value;
      if (k is! String || !personIds.contains(k) || v is! num || !v.isFinite) return null;
      final d = v.toDouble();
      if (d < minPayerPercent || d > 100.000001) return null;
      out[k] = d;
      sum += d;
    }
    if ((sum - 100).abs() > 0.01 + 1e-9) return null;
    return out;
  }

  Map<String, dynamic> toJson() => {
        'paidBy': paidById,
        'shares': shares,
        if (mode != _defaultMode) 'mode': mode.name,
        'payers': ?payers,
      };

  static ExpenseSplit? fromJson(String expenseId, Object? json, Set<String> personIds) {
    if (json is! Map) return null;
    final paidBy = json['paidBy'];
    final rawShares = json['shares'];
    if (paidBy is! String || !personIds.contains(paidBy) || rawShares is! Map) return null;
    final shares = <String, double>{};
    for (final entry in rawShares.entries) {
      final key = entry.key;
      final value = entry.value;
      if (key is! String || !personIds.contains(key) || value is! num || !value.isFinite) continue;
      shares[key] = clampSplitShare(value.toDouble());
    }
    if (shares.isEmpty) return null;
    final rawMode = json['mode'];
    SplitMode? mode;
    for (final m in SplitMode.values) {
      if (m.name == rawMode) mode = m;
    }
    // Damaged payers fall back to the single payer written next to them.
    final payers = cleanPayers(json['payers'], personIds);
    return ExpenseSplit(
      expenseId: expenseId,
      paidById: payers == null ? paidBy : largestPayer(payers),
      shares: shares,
      mode: mode,
      payers: payers,
    );
  }
}

double clampSplitShare(double value) => value.clamp(minSplitShare, maxSplitShare).toDouble();

/// Most settlements kept per trip (the newest).
const maxSettlements = 500;
const maxSettlementNoteLength = 120;
const maxSettlementMinor = 100000000000;

/// How a [Settlement] got into the ledger. Both are written by the user: the
/// app never sees or confirms a payment.
enum SettlementSource { manual, upiPrompt }

/// A payment between two people of a trip, written down by the user. [fromId]
/// paid [toId] [amountMinor] hundredths of [currency].
class Settlement {
  const Settlement({
    required this.id,
    required this.fromId,
    required this.toId,
    required this.amountMinor,
    required this.currency,
    required this.date,
    this.note,
    this.source = SettlementSource.manual,
  });

  final String id;
  final String fromId;
  final String toId;
  final int amountMinor;
  final String currency;

  /// The calendar day of the payment (no time).
  final DateTime date;
  final String? note;
  final SettlementSource source;

  double get amount => amountMinor / 100;

  Map<String, dynamic> toJson() => {
        'id': id,
        'from': fromId,
        'to': toId,
        'amount': amountMinor,
        'cur': currency,
        'date': _dateOnly(date),
        'note': ?note,
        if (source != SettlementSource.manual) 'src': source.name,
      };

  /// Null when the row is damaged or refers to someone unknown.
  static Settlement? fromJson(Object? json, Set<String> personIds) {
    if (json is! Map) return null;
    final id = json['id'];
    final from = json['from'];
    final to = json['to'];
    final amount = json['amount'];
    final cur = json['cur'];
    final rawDate = json['date'];
    if (id is! String || id.isEmpty || id.length > 64) return null;
    if (from is! String || to is! String || from == to) return null;
    if (!personIds.contains(from) || !personIds.contains(to)) return null;
    if (amount is! int || amount < 1 || amount > maxSettlementMinor) return null;
    if (cur is! String || !RegExp(r'^[A-Z]{3}$').hasMatch(cur)) return null;
    final parsed = rawDate is String ? DateTime.tryParse(rawDate) : null;
    if (parsed == null) return null;
    return Settlement(
      id: id,
      fromId: from,
      toId: to,
      amountMinor: amount,
      currency: cur,
      date: clampSettlementDate(parsed),
      note: cleanSettlementNote(json['note']),
      source: json['src'] == SettlementSource.upiPrompt.name ? SettlementSource.upiPrompt : SettlementSource.manual,
    );
  }
}

String _dateOnly(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// The calendar day of [d], kept inside 1900..2200.
DateTime clampSettlementDate(DateTime d) {
  final day = DateTime(d.year, d.month, d.day);
  if (day.year < 1900) return DateTime(1900);
  if (day.year > 2200) return DateTime(2200, 12, 31);
  return day;
}

/// A note trimmed and cut to [maxSettlementNoteLength]; null when blank.
String? cleanSettlementNote(Object? raw) {
  if (raw is! String) return null;
  final t = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.isEmpty) return null;
  return t.length > maxSettlementNoteLength ? t.substring(0, maxSettlementNoteLength).trimRight() : t;
}

/// Everyone and every split of one trip.
///
/// [people] always starts with 'You' (see [withYou]). Only the people added by
/// the user count toward [maxSplitPeople].
class TripSplit {
  const TripSplit({
    this.people = const [SplitPerson.you],
    this.splits = const {},
    this.former = const [],
    this.settlements = const [],
  });

  /// Payments the user recorded, in the order they were recorded.
  final List<Settlement> settlements;

  /// People removed from the group. They stay here so the expenses they took
  /// part in or paid keep their shares and names; pickers and the people list
  /// do not show them, and they do not count toward [maxSplitPeople].
  final List<SplitPerson> former;

  /// Current and former people: everyone an expense can refer to.
  List<SplitPerson> get everyone => former.isEmpty ? people : [...people, ...former];

  TripSplit copyWith({
    List<SplitPerson>? people,
    Map<String, ExpenseSplit>? splits,
    List<SplitPerson>? former,
    List<Settlement>? settlements,
  }) =>
      TripSplit(
        people: people ?? this.people,
        splits: splits ?? this.splits,
        former: former ?? this.former,
        settlements: settlements ?? this.settlements,
      );

  /// Number of people added besides 'You'.
  int get addedCount => people.where((p) => !p.isYou).length;

  /// [people] with 'You' first: added when missing (saved data from 1.5.0
  /// builds), moved to the front otherwise. Nobody else is touched, and the
  /// splits are never changed, so an old expense keeps its original
  /// participants and 'You' is not silently added to it.
  static List<SplitPerson> withYou(Iterable<SplitPerson> people) => [
        SplitPerson.you,
        for (final p in people)
          if (!p.isYou) p,
      ];

  final List<SplitPerson> people;

  /// Keyed by expense id.
  final Map<String, ExpenseSplit> splits;

  /// Person ids ordered by how recently they were used in a saved split (the
  /// latest saved expense first, payer before the people sharing it).
  List<String> get recentIds {
    final seen = <String>{};
    for (final split in splits.values.toList().reversed) {
      seen.addAll(split.payerIds);
      seen.addAll(split.shares.keys);
    }
    return seen.toList();
  }

  SplitPerson? person(String id) {
    for (final p in everyone) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Version 2 added settlements, UPI ids, modes and several payers. Data
  /// without 'v' is version 1 and reads the same way.
  Map<String, dynamic> toJson() => {
        'v': 2,
        'people': [for (final p in people) p.toJson()],
        if (former.isNotEmpty) 'former': [for (final p in former) p.toJson()],
        'splits': {for (final e in splits.entries) e.key: e.value.toJson()},
        if (settlements.isNotEmpty) 'settlements': [for (final x in settlements) x.toJson()],
      };

  /// Reads saved JSON, dropping anything invalid and capping the people.
  static TripSplit fromJson(Object? json) {
    if (json is! Map) return const TripSplit();
    final people = <SplitPerson>[];
    final ids = <String>{};
    final rawPeople = json['people'];
    if (rawPeople is List) {
      for (final raw in rawPeople) {
        final person = SplitPerson.fromJson(raw);
        // The reserved id is always rebuilt as 'You' (a saved rename is dropped).
        if (person == null || person.isYou || !ids.add(person.id)) continue;
        if (people.length >= maxSplitPeople) break;
        people.add(person);
      }
    }
    ids.add(youPersonId);
    final former = <SplitPerson>[];
    final rawFormer = json['former'];
    if (rawFormer is List) {
      for (final raw in rawFormer) {
        final person = SplitPerson.fromJson(raw);
        if (person == null || person.isYou || !ids.add(person.id)) continue;
        if (former.length >= maxFormerSplitPeople) break;
        former.add(person);
      }
    }
    final splits = <String, ExpenseSplit>{};
    final rawSplits = json['splits'];
    if (rawSplits is Map) {
      for (final entry in rawSplits.entries) {
        final key = entry.key;
        if (key is! String || key.isEmpty) continue;
        final split = ExpenseSplit.fromJson(key, entry.value, ids);
        if (split != null) splits[key] = split;
      }
    }
    final settlements = <Settlement>[];
    final settlementIds = <String>{};
    final rawSettlements = json['settlements'];
    if (rawSettlements is List) {
      for (final raw in rawSettlements) {
        final row = Settlement.fromJson(raw, ids);
        if (row != null && settlementIds.add(row.id)) settlements.add(row);
      }
    }
    return TripSplit(
      people: withYou(people),
      splits: splits,
      former: former,
      settlements: settlements.length > maxSettlements
          ? settlements.sublist(settlements.length - maxSettlements)
          : settlements,
    );
  }
}
