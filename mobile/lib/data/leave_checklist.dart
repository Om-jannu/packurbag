import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'entry_checklist.dart';

/// Starting lists for "Before you leave". The user picks one the first time
/// the screen opens for a trip.
enum LeaveTemplate {
  general('General', 'Home and the basics, for any trip'),
  international('International', 'General plus passport, visa, money and roaming'),
  domestic('Domestic', 'General plus ID proof, tickets and a local SIM check');

  const LeaveTemplate(this.label, this.description);
  final String label;
  final String description;

  static LeaveTemplate? byName(Object? name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return null;
  }
}

typedef _Line = ({String id, String text});

const _general = <_Line>[
  (id: 'windows', text: 'Lock windows and doors'),
  (id: 'gas_water', text: 'Switch off gas and water'),
  (id: 'bin_fridge', text: 'Empty the bin and the fridge'),
  (id: 'bills_mail', text: 'Pay bills and sort out mail'),
  (id: 'charge', text: 'Charge your phone and power bank'),
  (id: 'maps', text: 'Download offline maps'),
  (id: 'keys', text: 'Leave a spare key with someone you trust'),
  (id: 'tell_family', text: 'Tell family or friends your plan'),
  (id: 'medicines', text: 'Pack your medicines'),
  (id: 'copies', text: 'Keep copies of your documents'),
  (id: 'bank', text: 'Tell your bank you are travelling'),
  (id: 'cash_cards', text: 'Cash and cards'),
];

const _international = <_Line>[
  (id: 'passport_visa', text: 'Passport and visa in hand'),
  (id: 'insurance', text: 'Travel insurance'),
  (id: 'forex', text: 'Foreign currency or an international card'),
  (id: 'roaming', text: 'Roaming pack or eSIM'),
  (id: 'adapter', text: 'Power adapter for the destination'),
  (id: 'vaccination', text: 'Vaccination papers, if needed'),
];

const _domestic = <_Line>[
  (id: 'id_proof', text: 'ID proof'),
  (id: 'tickets', text: 'Tickets downloaded'),
  (id: 'local_sim', text: 'Check your SIM works at the destination'),
];

/// The lines of [template], in order, none ticked.
List<ChecklistEntry> leaveTemplateEntries(LeaveTemplate template) {
  final lines = switch (template) {
    LeaveTemplate.general => _general,
    LeaveTemplate.international => [..._general, ..._international],
    LeaveTemplate.domestic => [..._general, ..._domestic],
  };
  return [for (final line in lines) ChecklistEntry(id: line.id, text: line.text)];
}

/// A trip's chosen template and its lines.
class LeaveChecklist {
  const LeaveChecklist({required this.template, required this.entries});
  final LeaveTemplate template;
  final List<ChecklistEntry> entries;
}

const leaveChecklistMaxEntries = 60;
const leaveChecklistMaxLength = 120;

String leaveChecklistKey(String userId, String tripId) => 'leaveChecklist_${userId}_$tripId';

/// "Before you leave" lists live on this phone only, one per trip and
/// account. Nothing is sent to the server.
class LeaveChecklistRepository {
  /// The saved list, or null when the user has not picked a template yet (or
  /// the saved copy is damaged, which shows the template picker again).
  Future<LeaveChecklist?> load({required String userId, required String tripId}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(leaveChecklistKey(userId, tripId));
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final template = LeaveTemplate.byName(decoded['template']);
      final items = decoded['entries'];
      if (template == null || items is! List) return null;
      return LeaveChecklist(
        template: template,
        entries: [for (final item in items) ?ChecklistEntry.fromJson(item)],
      );
    } on Object {
      return null;
    }
  }

  Future<void> _save(String userId, String tripId, LeaveChecklist list) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      leaveChecklistKey(userId, tripId),
      jsonEncode({
        'template': list.template.name,
        'entries': [for (final entry in list.entries) entry.toJson()],
      }),
    );
  }

  /// Starts the list from [template]; replaces whatever was saved.
  Future<LeaveChecklist> choose({
    required String userId,
    required String tripId,
    required LeaveTemplate template,
  }) async {
    final list = LeaveChecklist(template: template, entries: leaveTemplateEntries(template));
    await _save(userId, tripId, list);
    return list;
  }

  Future<LeaveChecklist?> _update(
    String userId,
    String tripId,
    List<ChecklistEntry> Function(List<ChecklistEntry>) change,
  ) async {
    final current = await load(userId: userId, tripId: tripId);
    if (current == null) return null;
    final next = LeaveChecklist(template: current.template, entries: change(current.entries));
    await _save(userId, tripId, next);
    return next;
  }

  Future<LeaveChecklist?> setDone({
    required String userId,
    required String tripId,
    required String entryId,
    required bool done,
  }) =>
      _update(userId, tripId, (entries) => [
            for (final e in entries) e.id == entryId ? e.copyWith(done: done) : e,
          ]);

  /// Adds a user line. Blank text is ignored, long text is cut to 120
  /// characters, and the list is capped at 60 lines.
  Future<LeaveChecklist?> add({
    required String userId,
    required String tripId,
    required String text,
  }) {
    final trimmed = text.trim();
    return _update(userId, tripId, (entries) {
      if (trimmed.isEmpty || entries.length >= leaveChecklistMaxEntries) return entries;
      final clipped = trimmed.length > leaveChecklistMaxLength
          ? trimmed.substring(0, leaveChecklistMaxLength)
          : trimmed;
      return [
        ...entries,
        ChecklistEntry(id: 'c${DateTime.now().microsecondsSinceEpoch}', text: clipped, custom: true),
      ];
    });
  }

  Future<LeaveChecklist?> remove({
    required String userId,
    required String tripId,
    required String entryId,
  }) =>
      _update(userId, tripId, (entries) => [for (final e in entries) if (e.id != entryId) e]);

  /// Back to the chosen template: the user's own lines and ticks are removed.
  Future<LeaveChecklist?> reset({required String userId, required String tripId}) async {
    final current = await load(userId: userId, tripId: tripId);
    if (current == null) return null;
    return choose(userId: userId, tripId: tripId, template: current.template);
  }

  Future<void> deleteForTrip({required String userId, required String tripId}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(leaveChecklistKey(userId, tripId));
  }

  Future<void> deleteAllForUser({required String userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final prefix = 'leaveChecklist_${userId}_';
    for (final key in prefs.getKeys().where((k) => k.startsWith(prefix)).toList()) {
      await prefs.remove(key);
    }
  }
}
