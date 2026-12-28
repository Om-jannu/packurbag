import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/entry_checklist.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../helpers/fake_api.dart';

void main() {
  late EntryChecklistRepository repo;

  setUp(() {
    setUpStorage();
    repo = EntryChecklistRepository();
  });

  test('a trip with nothing saved gets the template, none ticked', () async {
    final list = await repo.load(userId: 'u1', tripId: 't1');
    expect(list.map((e) => e.id), entryChecklistTemplate.map((e) => e.id));
    expect(list.every((e) => !e.done && !e.custom), isTrue);
    expect(list.length, 8);
  });

  test('the wording is prompts, with no visa rules', () {
    final all = entryChecklistTemplate.map((e) => e.text).join(' ').toLowerCase();
    expect(all, contains('check your passport validity against'));
    expect(all, isNot(contains('6 months')));
    expect(all, isNot(contains('six months')));
    expect(entryChecklistDisclaimer, contains('official government site'));
  });

  test('ticking persists across a new repository', () async {
    await repo.setDone(userId: 'u1', tripId: 't1', entryId: 'visa', done: true);
    final again = await EntryChecklistRepository().load(userId: 'u1', tripId: 't1');
    expect(again.firstWhere((e) => e.id == 'visa').done, isTrue);
    expect(again.firstWhere((e) => e.id == 'tickets').done, isFalse);
  });

  test('trips and accounts are separate', () async {
    await repo.setDone(userId: 'u1', tripId: 't1', entryId: 'visa', done: true);
    final otherTrip = await repo.load(userId: 'u1', tripId: 't2');
    final otherUser = await repo.load(userId: 'u2', tripId: 't1');
    expect(otherTrip.any((e) => e.done), isFalse);
    expect(otherUser.any((e) => e.done), isFalse);
  });

  test('add, trim, cap length, ignore blanks, and delete', () async {
    expect((await repo.add(userId: 'u1', tripId: 't1', text: '   ')).length, 8);
    final added = await repo.add(userId: 'u1', tripId: 't1', text: '  Print hotel voucher ');
    expect(added.length, 9);
    expect(added.last.text, 'Print hotel voucher');
    expect(added.last.custom, isTrue);
    final long = await repo.add(userId: 'u1', tripId: 't1', text: 'x' * 500);
    expect(long.last.text.length, 120);
    final removed = await repo.remove(userId: 'u1', tripId: 't1', entryId: added.last.id);
    expect(removed.any((e) => e.text == 'Print hotel voucher'), isFalse);
  });

  test('reset brings the template back', () async {
    await repo.add(userId: 'u1', tripId: 't1', text: 'Mine');
    await repo.setDone(userId: 'u1', tripId: 't1', entryId: 'visa', done: true);
    final list = await repo.reset(userId: 'u1', tripId: 't1');
    expect(list.length, 8);
    expect((await repo.load(userId: 'u1', tripId: 't1')).any((e) => e.done || e.custom), isFalse);
  });

  test('deleting a trip removes only its checklist', () async {
    await repo.setDone(userId: 'u1', tripId: 't1', entryId: 'visa', done: true);
    await repo.setDone(userId: 'u1', tripId: 't2', entryId: 'visa', done: true);
    await repo.deleteForTrip(userId: 'u1', tripId: 't1');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(entryChecklistKey('u1', 't1')), isFalse);
    expect(prefs.containsKey(entryChecklistKey('u1', 't2')), isTrue);
  });

  test('deleting an account removes all its checklists and no one else\'s', () async {
    await repo.setDone(userId: 'u1', tripId: 't1', entryId: 'visa', done: true);
    await repo.setDone(userId: 'u1', tripId: 't2', entryId: 'visa', done: true);
    await repo.setDone(userId: 'u2', tripId: 't1', entryId: 'visa', done: true);
    await repo.deleteAllForUser(userId: 'u1');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), {entryChecklistKey('u2', 't1')});
  });

  test('a damaged saved list falls back to the template', () async {
    SharedPreferences.setMockInitialValues({entryChecklistKey('u1', 't1'): '{oops'});
    expect((await repo.load(userId: 'u1', tripId: 't1')).length, 8);
  });
}
