import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/leave_checklist.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_api.dart';

void main() {
  late LeaveChecklistRepository repo;

  setUp(() {
    setUpStorage();
    repo = LeaveChecklistRepository();
  });

  test('templates: general has 12 lines, the others extend it, ids are unique and stable', () {
    final general = leaveTemplateEntries(LeaveTemplate.general);
    final international = leaveTemplateEntries(LeaveTemplate.international);
    final domestic = leaveTemplateEntries(LeaveTemplate.domestic);
    expect(general.length, 12);
    expect(international.length, 18);
    expect(domestic.length, 15);
    for (final list in [general, international, domestic]) {
      expect(list.map((e) => e.id).toSet().length, list.length);
      expect(list.every((e) => !e.done && !e.custom), isTrue);
    }
    expect(international.map((e) => e.id), containsAll(general.map((e) => e.id)));
    expect(international.map((e) => e.id), contains('passport_visa'));
    expect(domestic.map((e) => e.id), contains('id_proof'));
    expect(general.map((e) => e.id), contains('windows'));
  });

  test('nothing saved means no template picked yet', () async {
    expect(await repo.load(userId: 'u1', tripId: 't1'), isNull);
  });

  test('choosing a template saves it and ticks persist', () async {
    final chosen = await repo.choose(userId: 'u1', tripId: 't1', template: LeaveTemplate.international);
    expect(chosen.entries.length, 18);
    await repo.setDone(userId: 'u1', tripId: 't1', entryId: 'windows', done: true);
    final loaded = (await repo.load(userId: 'u1', tripId: 't1'))!;
    expect(loaded.template, LeaveTemplate.international);
    expect(loaded.entries.firstWhere((e) => e.id == 'windows').done, isTrue);
    expect(loaded.entries.where((e) => e.done).length, 1);
  });

  test('custom lines: trimmed, cut to 120 characters, blank ignored, capped at 60, removable', () async {
    await repo.choose(userId: 'u1', tripId: 't1', template: LeaveTemplate.general);
    await repo.add(userId: 'u1', tripId: 't1', text: '   ');
    expect((await repo.load(userId: 'u1', tripId: 't1'))!.entries.length, 12);
    final withLong = (await repo.add(userId: 'u1', tripId: 't1', text: 'x' * 300))!;
    final added = withLong.entries.last;
    expect(added.text.length, 120);
    expect(added.custom, isTrue);
    for (var i = 0; i < 70; i++) {
      await repo.add(userId: 'u1', tripId: 't1', text: 'line $i');
    }
    final full = (await repo.load(userId: 'u1', tripId: 't1'))!;
    expect(full.entries.length, 60);
    final removed = (await repo.remove(userId: 'u1', tripId: 't1', entryId: added.id))!;
    expect(removed.entries.length, 59);
  });

  test('reset goes back to the chosen template and drops ticks and custom lines', () async {
    await repo.choose(userId: 'u1', tripId: 't1', template: LeaveTemplate.domestic);
    await repo.setDone(userId: 'u1', tripId: 't1', entryId: 'id_proof', done: true);
    await repo.add(userId: 'u1', tripId: 't1', text: 'Mine');
    final reset = (await repo.reset(userId: 'u1', tripId: 't1'))!;
    expect(reset.template, LeaveTemplate.domestic);
    expect(reset.entries.length, 15);
    expect(reset.entries.any((e) => e.done || e.custom), isFalse);
  });

  test('changes before a template is chosen do nothing', () async {
    expect(await repo.add(userId: 'u1', tripId: 't1', text: 'x'), isNull);
    expect(await repo.setDone(userId: 'u1', tripId: 't1', entryId: 'windows', done: true), isNull);
    expect(await repo.reset(userId: 'u1', tripId: 't1'), isNull);
    expect(await repo.load(userId: 'u1', tripId: 't1'), isNull);
  });

  test('damaged JSON falls back to the picker state', () async {
    final prefs = await SharedPreferences.getInstance();
    for (final bad in ['not json', '[]', '{"template":"nope","entries":[]}', '{"template":"general"}']) {
      await prefs.setString(leaveChecklistKey('u1', 't1'), bad);
      expect(await repo.load(userId: 'u1', tripId: 't1'), isNull, reason: bad);
    }
  });

  test('deleteForTrip and deleteAllForUser only remove what they should', () async {
    for (final (u, t) in [('u1', 't1'), ('u1', 't2'), ('u2', 't1')]) {
      await repo.choose(userId: u, tripId: t, template: LeaveTemplate.general);
    }
    await repo.deleteForTrip(userId: 'u1', tripId: 't1');
    expect(await repo.load(userId: 'u1', tripId: 't1'), isNull);
    expect(await repo.load(userId: 'u1', tripId: 't2'), isNotNull);
    await repo.deleteAllForUser(userId: 'u1');
    expect(await repo.load(userId: 'u1', tripId: 't2'), isNull);
    expect(await repo.load(userId: 'u2', tripId: 't1'), isNotNull);
  });
}
