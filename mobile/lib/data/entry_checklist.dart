import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// One line of a trip's entry checklist.
class ChecklistEntry {
  const ChecklistEntry({
    required this.id,
    required this.text,
    this.done = false,
    this.custom = false,
  });

  final String id;
  final String text;
  final bool done;

  /// True for lines the user added, false for lines from the template.
  final bool custom;

  ChecklistEntry copyWith({bool? done}) =>
      ChecklistEntry(id: id, text: text, done: done ?? this.done, custom: custom);

  Map<String, dynamic> toJson() => {'id': id, 'text': text, 'done': done, 'custom': custom};

  static ChecklistEntry? fromJson(Object? value) {
    if (value is! Map) return null;
    final id = value['id'];
    final text = value['text'];
    if (id is! String || text is! String || text.trim().isEmpty) return null;
    return ChecklistEntry(
      id: id,
      text: text,
      done: value['done'] == true,
      custom: value['custom'] == true,
    );
  }
}

/// Prompts only. They say what to check, never what the rules are: visa and
/// entry rules differ by country and nationality and change without notice.
const entryChecklistTemplate = <({String id, String text})>[
  (id: 'passport', text: "Check your passport validity against your destination's rules"),
  (id: 'visa', text: 'Visa or e-visa arranged, if needed'),
  (id: 'tickets', text: 'Onward or return ticket'),
  (id: 'insurance', text: 'Travel insurance'),
  (id: 'accommodation', text: 'Accommodation booking'),
  (id: 'health', text: 'Vaccination or health requirements checked'),
  (id: 'customs', text: 'Customs and currency limits checked'),
  (id: 'contacts', text: 'Emergency contacts shared'),
];

const entryChecklistDisclaimer =
    "Rules differ by country and nationality. Check your destination's official government site.";

const _maxCustomLength = 120;
const _maxEntries = 60;

/// The default checklist for a trip.
List<ChecklistEntry> templateChecklist() => [
      for (final item in entryChecklistTemplate) ChecklistEntry(id: item.id, text: item.text),
    ];

String entryChecklistKey(String userId, String tripId) => 'entryChecklist_${userId}_$tripId';

/// Checklists live on the phone only, one per trip and account. Nothing is
/// sent to the server.
class EntryChecklistRepository {
  /// The saved checklist, or the template when none is saved yet (or the
  /// saved copy is damaged).
  Future<List<ChecklistEntry>> load({required String userId, required String tripId}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(entryChecklistKey(userId, tripId));
    if (raw == null) return templateChecklist();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return templateChecklist();
      return [
        for (final item in decoded) ?ChecklistEntry.fromJson(item),
      ];
    } on Object {
      return templateChecklist();
    }
  }

  Future<void> save({
    required String userId,
    required String tripId,
    required List<ChecklistEntry> entries,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      entryChecklistKey(userId, tripId),
      jsonEncode([for (final entry in entries) entry.toJson()]),
    );
  }

  /// Adds a user line and returns the new list. Blank text is ignored; long
  /// text is cut to 120 characters; the list is capped at 60 lines.
  Future<List<ChecklistEntry>> add({
    required String userId,
    required String tripId,
    required String text,
  }) async {
    final entries = await load(userId: userId, tripId: tripId);
    final trimmed = text.trim();
    if (trimmed.isEmpty || entries.length >= _maxEntries) return entries;
    final clipped = trimmed.length > _maxCustomLength ? trimmed.substring(0, _maxCustomLength) : trimmed;
    final next = [
      ...entries,
      ChecklistEntry(
        id: 'c${DateTime.now().microsecondsSinceEpoch}',
        text: clipped,
        custom: true,
      ),
    ];
    await save(userId: userId, tripId: tripId, entries: next);
    return next;
  }

  Future<List<ChecklistEntry>> setDone({
    required String userId,
    required String tripId,
    required String entryId,
    required bool done,
  }) async {
    final entries = await load(userId: userId, tripId: tripId);
    final next = [for (final e in entries) e.id == entryId ? e.copyWith(done: done) : e];
    await save(userId: userId, tripId: tripId, entries: next);
    return next;
  }

  Future<List<ChecklistEntry>> remove({
    required String userId,
    required String tripId,
    required String entryId,
  }) async {
    final entries = await load(userId: userId, tripId: tripId);
    final next = [for (final e in entries) if (e.id != entryId) e];
    await save(userId: userId, tripId: tripId, entries: next);
    return next;
  }

  /// Back to the template: your own lines and ticks are removed.
  Future<List<ChecklistEntry>> reset({required String userId, required String tripId}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(entryChecklistKey(userId, tripId));
    return templateChecklist();
  }

  /// Called when a trip is deleted.
  Future<void> deleteForTrip({required String userId, required String tripId}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(entryChecklistKey(userId, tripId));
  }

  /// Called when the account is deleted: every checklist of [userId].
  Future<void> deleteAllForUser({required String userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final prefix = 'entryChecklist_${userId}_';
    for (final key in prefs.getKeys().where((k) => k.startsWith(prefix)).toList()) {
      await prefs.remove(key);
    }
  }
}
