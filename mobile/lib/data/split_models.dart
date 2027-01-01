// Expense splitting with named people. Local only: no accounts, no contact
// data, nothing is sent to the server. These plain classes (not freezed)
// never come from the server. Reading is tolerant, because the saved copy is
// plain JSON that could be damaged or edited.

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

/// A person who shares costs on a trip. [id] is local to the trip.
class SplitPerson {
  const SplitPerson({required this.id, required this.name});

  final String id;
  final String name;

  bool get isYou => id == youPersonId;

  /// The signed-in user, always first in a trip's group.
  static const you = SplitPerson(id: youPersonId, name: youPersonName);

  SplitPerson copyWith({String? name}) => SplitPerson(id: id, name: name ?? this.name);

  Map<String, dynamic> toJson() => {'id': id, 'name': name};

  static SplitPerson? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final name = cleanSplitName(json['name']);
    if (id is! String || id.isEmpty || id.length > 64 || name == null) return null;
    return SplitPerson(id: id, name: name);
  }

  @override
  bool operator ==(Object other) => other is SplitPerson && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);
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

/// Who paid for one expense and how it is shared. [shares] maps each person
/// who takes part to a relative share: every share 1 is an equal split, 2:1:1
/// gives the first person half.
class ExpenseSplit {
  const ExpenseSplit({required this.expenseId, required this.paidById, required this.shares});

  final String expenseId;
  final String paidById;
  final Map<String, double> shares;

  bool get isEqual => shares.values.every((s) => s == shares.values.first);

  Map<String, dynamic> toJson() => {'paidBy': paidById, 'shares': shares};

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
    return ExpenseSplit(expenseId: expenseId, paidById: paidBy, shares: shares);
  }
}

double clampSplitShare(double value) => value.clamp(minSplitShare, maxSplitShare).toDouble();

/// Everyone and every split of one trip.
///
/// [people] always starts with 'You' (see [withYou]). Only the people added by
/// the user count toward [maxSplitPeople].
class TripSplit {
  const TripSplit({
    this.people = const [SplitPerson.you],
    this.splits = const {},
    this.former = const [],
  });

  /// People removed from the group. They stay here so the expenses they took
  /// part in or paid keep their shares and names; pickers and the people list
  /// do not show them, and they do not count toward [maxSplitPeople].
  final List<SplitPerson> former;

  /// Current and former people: everyone an expense can refer to.
  List<SplitPerson> get everyone => former.isEmpty ? people : [...people, ...former];

  TripSplit copyWith({List<SplitPerson>? people, Map<String, ExpenseSplit>? splits, List<SplitPerson>? former}) =>
      TripSplit(people: people ?? this.people, splits: splits ?? this.splits, former: former ?? this.former);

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
      seen.add(split.paidById);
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

  Map<String, dynamic> toJson() => {
        'people': [for (final p in people) p.toJson()],
        if (former.isNotEmpty) 'former': [for (final p in former) p.toJson()],
        'splits': {for (final e in splits.entries) e.key: e.value.toJson()},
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
    return TripSplit(people: withYou(people), splits: splits, former: former);
  }
}
