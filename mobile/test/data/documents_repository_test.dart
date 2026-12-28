import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:packurbag/data/local_vault.dart';
import 'package:packurbag/data/repositories/documents_repository.dart';
import 'package:packurbag/data/vault_backup.dart';
import 'package:packurbag/models/travel_document.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_path_provider.dart';

const userId = 'u1';
const prefsKey = 'travel_documents_$userId';
const keyName = 'packurbag_local_files_key_v1';

void main() {
  late FakePathProvider paths;
  late LocalVault vault;
  late DocumentsRepository repo;

  final photoBytes = utf8.encode('fake jpeg bytes');

  File plainFile(String name, [List<int>? bytes]) {
    final folder = Directory('${paths.documents.path}/travel_documents')..createSync(recursive: true);
    return File('${folder.path}/$name')..writeAsBytesSync(bytes ?? photoBytes);
  }

  String legacyEntry({
    String id = 'd1',
    String tripId = 't1',
    String title = 'Passport scan',
    String notes = 'Renew in 2027',
    List<String> imagePaths = const [],
  }) =>
      jsonEncode({'id': id, 'tripId': tripId, 'title': title, 'notes': notes, 'imagePaths': imagePaths});

  Future<List<String>> storedEntries() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return prefs.getStringList(prefsKey) ?? [];
  }

  void freshLaunch() {
    LocalVault.resetForTest();
    vault = LocalVault();
    repo = DocumentsRepository(vault);
  }

  // On IO, XFile.name comes from the path; the bytes come from the data.
  XFile pick(String name, List<int> bytes) =>
      XFile.fromData(Uint8List.fromList(bytes), path: '/picked/$name');

  setUp(() {
    setUpStorage();
    paths = installFakePathProvider();
    freshLaunch();
  });

  tearDown(() => paths.dispose());

  group('migration', () {
    test('encrypts a legacy document and its photo, then deletes the plain file', () async {
      final photo = plainFile('1700_passport.jpg');
      SharedPreferences.setMockInitialValues({
        prefsKey: [legacyEntry(imagePaths: [photo.path])],
      });

      final docs = await repo.fetchAllDocuments(userId: userId);

      expect(docs, hasLength(1));
      expect(docs.single.title, 'Passport scan');
      expect(docs.single.notes, 'Renew in 2027');
      expect(docs.single.imagePaths, ['${photo.path}.enc']);
      expect(photo.existsSync(), isFalse);
      expect(await vault.readDecrypted(docs.single.imagePaths.single), photoBytes);

      final entries = await storedEntries();
      expect(entries, hasLength(1));
      expect(entries.single, startsWith('enc1:'));
      expect(entries.single, isNot(contains('Passport')));
      expect(entries.single, isNot(contains('Renew')));
    });

    test('running again changes nothing', () async {
      final photo = plainFile('1700_passport.jpg');
      SharedPreferences.setMockInitialValues({
        prefsKey: [legacyEntry(imagePaths: [photo.path])],
      });
      final first = await repo.fetchAllDocuments(userId: userId);
      final entriesAfterFirst = await storedEntries();
      final encBytes = File(first.single.imagePaths.single).readAsBytesSync();

      freshLaunch();
      final second = await repo.fetchAllDocuments(userId: userId);

      expect(second.single.imagePaths, first.single.imagePaths);
      expect(await storedEntries(), entriesAfterFirst);
      expect(File(second.single.imagePaths.single).readAsBytesSync(), encBytes);
    });

    test('an interrupted run (metadata saved, plain file left) is cleaned up next time', () async {
      final photo = plainFile('1700_passport.jpg');
      final encPath = await vault.encryptExistingFile(photo.path);
      final entry = await vault.encryptText(legacyEntry(imagePaths: [encPath]));
      SharedPreferences.setMockInitialValues({prefsKey: [entry]});

      final docs = await repo.fetchAllDocuments(userId: userId);

      expect(docs.single.imagePaths, [encPath]);
      expect(photo.existsSync(), isFalse);
      expect(await vault.readDecrypted(encPath), photoBytes);
    });

    test('a legacy entry whose file is missing keeps its path', () async {
      final missing = '${paths.documents.path}/travel_documents/gone.jpg';
      SharedPreferences.setMockInitialValues({
        prefsKey: [legacyEntry(imagePaths: [missing])],
      });

      final docs = await repo.fetchAllDocuments(userId: userId);

      expect(docs.single.imagePaths, [missing]);
      expect((await storedEntries()).single, startsWith('enc1:'));
    });
  });

  group('CRUD', () {
    test('addDocument stores the photo encrypted and the entry encrypted', () async {
      final doc = await repo.addDocument(
        userId: userId,
        tripId: 't1',
        title: 'Visa',
        notes: 'Embassy copy',
        photos: [pick('a.jpg', photoBytes)],
      );

      final path = doc.imagePaths.single;
      expect(path, endsWith('_a.jpg.enc'));
      expect(File(path).readAsBytesSync(), isNot(photoBytes));
      expect(await vault.readDecrypted(path), photoBytes);
      final entries = await storedEntries();
      expect(entries.single, startsWith('enc1:'));
      expect(entries.single, isNot(contains('Visa')));

      final fetched = await repo.fetchDocuments(userId: userId, tripId: 't1');
      expect(fetched.single.title, 'Visa');
      expect(fetched.single.notes, 'Embassy copy');
      expect(await repo.fetchDocuments(userId: userId, tripId: 'other'), isEmpty);
    });

    test('updateDocument keeps chosen photos, adds new ones and deletes removed ones', () async {
      final doc = await repo.addDocument(
        userId: userId,
        tripId: 't1',
        title: 'Day 1',
        photos: [pick('a.jpg', [1]), pick('b.jpg', [2])],
      );
      final [keep, remove] = doc.imagePaths;

      await repo.updateDocument(
        userId: userId,
        documentId: doc.id,
        title: 'Day 1 (beach)',
        notes: 'Sunny',
        existingPhotoPaths: [keep],
        newPhotos: [pick('c.jpg', [3])],
      );

      final updated = (await repo.fetchAllDocuments(userId: userId)).single;
      expect(updated.title, 'Day 1 (beach)');
      expect(updated.notes, 'Sunny');
      expect(updated.imagePaths, hasLength(2));
      expect(updated.imagePaths.first, keep);
      expect(await vault.readDecrypted(updated.imagePaths.last), [3]);
      expect(File(remove).existsSync(), isFalse);
      expect(File(keep).existsSync(), isTrue);
    });

    test('deleteDocument removes the entry and its files', () async {
      final a = await repo.addDocument(userId: userId, tripId: 't1', title: 'A', photos: [pick('a.jpg', [1])]);
      final b = await repo.addDocument(userId: userId, tripId: 't1', title: 'B', photos: [pick('b.jpg', [2])]);

      await repo.deleteDocument(userId: userId, documentId: a.id);

      final remaining = await repo.fetchAllDocuments(userId: userId);
      expect(remaining.map((d) => d.id), [b.id]);
      expect(File(a.imagePaths.single).existsSync(), isFalse);
      expect(File(b.imagePaths.single).existsSync(), isTrue);
    });

    test('deleteDocumentsForTrip removes only that trip', () async {
      final a = await repo.addDocument(userId: userId, tripId: 't1', title: 'A', photos: [pick('a.jpg', [1])]);
      final b = await repo.addDocument(userId: userId, tripId: 't2', title: 'B', photos: [pick('b.jpg', [2])]);

      await repo.deleteDocumentsForTrip(userId: userId, tripId: 't1');

      final remaining = await repo.fetchAllDocuments(userId: userId);
      expect(remaining.map((d) => d.id), [b.id]);
      expect(File(a.imagePaths.single).existsSync(), isFalse);
      expect(File(b.imagePaths.single).existsSync(), isTrue);
    });

    test('an entry that cannot be decrypted is hidden but kept, and the rest still works', () async {
      final a = await repo.addDocument(userId: userId, tripId: 't1', title: 'A');
      final damaged = 'enc1:${base64Encode(List.filled(48, 7))}';
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(prefsKey, [...await storedEntries(), damaged]);
      freshLaunch();

      expect((await repo.fetchAllDocuments(userId: userId)).map((d) => d.id), [a.id]);
      final b = await repo.addDocument(userId: userId, tripId: 't1', title: 'B');
      await repo.deleteDocument(userId: userId, documentId: a.id);

      expect((await repo.fetchAllDocuments(userId: userId)).map((d) => d.id), [b.id]);
      expect(await storedEntries(), contains(damaged));
    });

    test('deleteAllForUser removes every entry and file', () async {
      final a = await repo.addDocument(userId: userId, tripId: 't1', title: 'A', photos: [pick('a.jpg', [1])]);
      final b = await repo.addDocument(userId: userId, tripId: 't2', title: 'B', photos: [pick('b.jpg', [2])]);

      await repo.deleteAllForUser(userId: userId);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(prefsKey), isFalse);
      expect(File(a.imagePaths.single).existsSync(), isFalse);
      expect(File(b.imagePaths.single).existsSync(), isFalse);
    });
    test('deleteAllForUser deletes plain legacy photos when the key is damaged', () async {
      final photo = plainFile('1700_passport.jpg');
      setUpStorage(
        secure: {keyName: 'not base64!!'},
        prefs: {
          prefsKey: [legacyEntry(imagePaths: [photo.path])],
        },
      );
      freshLaunch();
      await expectLater(repo.deleteAllForUser(userId: userId), throwsA(isA<StateError>()));
      expect(photo.existsSync(), isFalse);
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      expect(prefs.containsKey(prefsKey), isFalse);
    });
    test('a damaged key is an error, not a list with every document hidden', () async {
      final entries = ['enc1:${base64Encode(List.filled(48, 7))}'];
      setUpStorage(secure: {keyName: 'not base64!!'}, prefs: {prefsKey: entries});
      freshLaunch();
      await expectLater(repo.fetchAllDocuments(userId: userId), throwsA(isA<StateError>()));
      expect(await storedEntries(), entries);
    });
  });

  group('expiry fields', () {
    test('an expiry and reminder round-trip through the encrypted entry', () async {
      final added = await repo.addDocument(
        userId: userId,
        tripId: 't1',
        title: 'Passport',
        expiryDate: DateTime.utc(2031, 3, 12),
        reminderLeadDays: 45,
      );
      expect(added.expiryDate, DateTime.utc(2031, 3, 12));
      freshLaunch();
      final read = (await repo.fetchAllDocuments(userId: userId)).single;
      expect(read.expiryDate, DateTime.utc(2031, 3, 12));
      expect(read.reminderLeadDays, 45);
      // Stored as a plain calendar day inside the encrypted JSON.
      expect(read.toJson()['expiryDate'], '2031-03-12');
    });

    test('entries saved before expiry existed load without it', () async {
      SharedPreferences.setMockInitialValues({prefsKey: [legacyEntry()]});
      final doc = (await repo.fetchAllDocuments(userId: userId)).single;
      expect(doc.expiryDate, isNull);
      expect(doc.reminderLeadDays, isNull);
      expect(doc.toJson().containsKey('expiryDate'), isFalse);
      expect(doc.toJson().containsKey('reminderLeadDays'), isFalse);
    });

    test('an entry without an expiry stores no reminder either', () async {
      final added = await repo.addDocument(
        userId: userId,
        tripId: 't1',
        title: 'Ticket',
        reminderLeadDays: 30,
      );
      expect(added.reminderLeadDays, isNull);
    });

    test('updating can set and clear the expiry', () async {
      final added = await repo.addDocument(userId: userId, tripId: 't1', title: 'Visa');
      await repo.updateDocument(
        userId: userId,
        documentId: added.id,
        title: 'Visa',
        expiryDate: DateTime.utc(2030, 1, 5),
        reminderLeadDays: 7,
      );
      var doc = (await repo.fetchAllDocuments(userId: userId)).single;
      expect(doc.expiryDate, DateTime.utc(2030, 1, 5));
      expect(doc.reminderLeadDays, 7);
      await repo.updateDocument(userId: userId, documentId: added.id, title: 'Visa');
      doc = (await repo.fetchAllDocuments(userId: userId)).single;
      expect(doc.expiryDate, isNull);
      expect(doc.reminderLeadDays, isNull);
    });

    test('expiryNeedsAttention is true inside the lead time and after expiry', () {
      final doc = TravelDocument(
        id: 'a',
        tripId: 't',
        title: 'Passport',
        expiryDate: DateTime.utc(2030, 3, 12),
        reminderLeadDays: 30,
      );
      expect(doc.expiryNeedsAttention(DateTime.utc(2029, 12, 1)), isFalse);
      expect(doc.expiryNeedsAttention(DateTime.utc(2030, 2, 20)), isTrue);
      expect(doc.expiryNeedsAttention(DateTime.utc(2030, 3, 13)), isTrue);
      final noReminder = TravelDocument(
        id: 'b',
        tripId: 't',
        title: 'Visa',
        expiryDate: DateTime.utc(2030, 3, 12),
      );
      expect(noReminder.expiryNeedsAttention(DateTime.utc(2030, 3, 1)), isFalse);
      expect(noReminder.expiryNeedsAttention(DateTime.utc(2030, 3, 13)), isTrue);
    });
  });

  group('backup and restore', () {
    test('readAllForBackup returns entries with their files decrypted', () async {
      await repo.addDocument(
        userId: userId,
        tripId: 't1',
        title: 'Passport',
        notes: 'n',
        expiryDate: DateTime.utc(2031, 3, 12),
        reminderLeadDays: 30,
        photos: [pick('scan.jpg', [1, 2, 3]), pick('visa.pdf', [4, 5])],
      );
      final backup = await repo.readAllForBackup(userId: userId);
      expect(backup.skipped, 0);
      final doc = backup.documents.single;
      expect(doc.title, 'Passport');
      expect(doc.expiryDate, '2031-03-12');
      expect(doc.reminderLeadDays, 30);
      expect(doc.files.map((f) => f.name), ['scan.jpg', 'visa.pdf']);
      expect(doc.files.map((f) => f.mime), ['image/jpeg', 'application/pdf']);
      expect(doc.files[0].bytes, [1, 2, 3]);
      expect(doc.files[1].bytes, [4, 5]);
    });

    test('import adds new entries encrypted with this phone\'s key', () async {
      final result = await repo.importFromBackup(
        userId: userId,
        documents: [
          BackupDocument(
            id: 'b1',
            tripId: 't1',
            title: 'Restored',
            expiryDate: '2030-05-01',
            reminderLeadDays: 14,
            files: [BackupFile(name: 'p.jpg', mime: 'image/jpeg', bytes: Uint8List.fromList([9, 8]))],
          ),
        ],
        existingTripIds: {'t1'},
      );
      expect(result.imported, 1);
      final doc = (await repo.fetchAllDocuments(userId: userId)).single;
      expect(doc.id, 'b1');
      expect(doc.expiryDate, DateTime.utc(2030, 5, 1));
      expect(doc.reminderLeadDays, 14);
      expect(doc.imagePaths.single, endsWith('p.jpg.enc'));
      expect(File(doc.imagePaths.single).readAsBytesSync(), isNot([9, 8]));
      expect(await vault.readDecrypted(doc.imagePaths.single), [9, 8]);
      for (final entry in await storedEntries()) {
        expect(entry, startsWith('enc1:'));
      }
    });

    test('import never overwrites an entry that is already here', () async {
      final existing = await repo.addDocument(userId: userId, tripId: 't1', title: 'Mine');
      final result = await repo.importFromBackup(
        userId: userId,
        documents: [
          BackupDocument(id: existing.id, tripId: 't1', title: 'From backup'),
          const BackupDocument(id: 'new', tripId: 't1', title: 'New'),
        ],
        existingTripIds: {'t1'},
      );
      expect(result.imported, 1);
      expect(result.alreadyHere, 1);
      final docs = await repo.fetchAllDocuments(userId: userId);
      expect(docs.firstWhere((d) => d.id == existing.id).title, 'Mine');
      expect(docs.map((d) => d.id), containsAll([existing.id, 'new']));
    });

    test('entries for unknown trips are skipped, or moved to the chosen trip', () async {
      const entries = [BackupDocument(id: 'x', tripId: 'gone', title: 'Orphan')];
      final skipped = await repo.importFromBackup(
        userId: userId,
        documents: entries,
        existingTripIds: {'t1'},
      );
      expect(skipped.imported, 0);
      expect(skipped.skippedNoTrip, 1);
      expect(await repo.fetchAllDocuments(userId: userId), isEmpty);

      final moved = await repo.importFromBackup(
        userId: userId,
        documents: entries,
        existingTripIds: {'t1'},
        fallbackTripId: 't1',
      );
      expect(moved.imported, 1);
      expect((await repo.fetchAllDocuments(userId: userId)).single.tripId, 't1');
    });

    test('a file name from the backup cannot escape the documents folder', () async {
      await repo.importFromBackup(
        userId: userId,
        documents: [
          BackupDocument(
            id: 'evil',
            tripId: 't1',
            title: 'Evil',
            files: [BackupFile(name: '../../../etc/passwd', mime: '', bytes: Uint8List.fromList([1]))],
          ),
        ],
        existingTripIds: {'t1'},
      );
      final path = (await repo.fetchAllDocuments(userId: userId)).single.imagePaths.single;
      expect(path, startsWith('${paths.documents.path}/travel_documents/'));
      expect(path, isNot(contains('..')));
    });

    test('export then import on a fresh phone gives back the same entries', () async {
      await repo.addDocument(
        userId: userId,
        tripId: 't1',
        title: 'Ticket',
        photos: [pick('t.png', [7, 7, 7])],
      );
      final backup = await repo.readAllForBackup(userId: userId);
      final file = await encodeBackup(backup.documents, 'password1', iterations: 1000);
      // A new phone: empty storage and a new vault key.
      setUpStorage();
      freshLaunch();
      final decoded = await decodeBackup(file, 'password1', minIterations: 1000);
      final result = await repo.importFromBackup(
        userId: userId,
        documents: decoded.documents,
        existingTripIds: {'t1'},
      );
      expect(result.imported, 1);
      final doc = (await repo.fetchAllDocuments(userId: userId)).single;
      expect(doc.title, 'Ticket');
      expect(await vault.readDecrypted(doc.imagePaths.single), [7, 7, 7]);
    });
  });
}
