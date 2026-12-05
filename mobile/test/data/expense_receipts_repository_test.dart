import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:packurbag/data/local_vault.dart';
import 'package:packurbag/data/repositories/expense_receipts_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_path_provider.dart';

const userId = 'u1';
const prefsKey = 'expense_receipts_$userId';

void main() {
  late FakePathProvider paths;
  late LocalVault vault;
  late ExpenseReceiptsRepository repo;

  final receiptBytes = utf8.encode('fake receipt bytes');

  File plainFile(String name) {
    final folder = Directory('${paths.documents.path}/expense_receipts')..createSync(recursive: true);
    return File('${folder.path}/$name')..writeAsBytesSync(receiptBytes);
  }

  Future<Map<String, dynamic>> storedMap() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final raw = prefs.getString(prefsKey);
    return raw == null ? {} : jsonDecode(raw) as Map<String, dynamic>;
  }

  void freshLaunch() {
    LocalVault.resetForTest();
    vault = LocalVault();
    repo = ExpenseReceiptsRepository(vault);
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
    test('encrypts legacy receipt photos and deletes the plain files', () async {
      final photo = plainFile('1700_bill.jpg');
      final missing = '${paths.documents.path}/expense_receipts/gone.jpg';
      SharedPreferences.setMockInitialValues({
        prefsKey: jsonEncode({
          'e1': [photo.path, missing],
        }),
      });

      final receipts = await repo.fetchReceiptPhotos(userId: userId, expenseId: 'e1');

      expect(receipts, ['${photo.path}.enc', missing]);
      expect(photo.existsSync(), isFalse);
      expect(await vault.readDecrypted(receipts.first), receiptBytes);
      expect(await storedMap(), {
        'e1': ['${photo.path}.enc', missing],
      });
    });

    test('running again changes nothing', () async {
      final photo = plainFile('1700_bill.jpg');
      SharedPreferences.setMockInitialValues({
        prefsKey: jsonEncode({
          'e1': [photo.path],
        }),
      });
      final first = await repo.fetchReceiptPhotos(userId: userId, expenseId: 'e1');
      final mapAfterFirst = await storedMap();
      final encBytes = File(first.single).readAsBytesSync();

      freshLaunch();
      final second = await repo.fetchReceiptPhotos(userId: userId, expenseId: 'e1');

      expect(second, first);
      expect(await storedMap(), mapAfterFirst);
      expect(File(second.single).readAsBytesSync(), encBytes);
    });

    test('an interrupted run (map saved, plain file left) is cleaned up next time', () async {
      final photo = plainFile('1700_bill.jpg');
      final encPath = await vault.encryptExistingFile(photo.path);
      SharedPreferences.setMockInitialValues({
        prefsKey: jsonEncode({
          'e1': [encPath],
        }),
      });

      final receipts = await repo.fetchReceiptPhotos(userId: userId, expenseId: 'e1');

      expect(receipts, [encPath]);
      expect(photo.existsSync(), isFalse);
      expect(await vault.readDecrypted(encPath), receiptBytes);
    });
  });

  group('save and delete', () {
    test('saveReceiptPhotos stores new photos encrypted and deletes removed ones', () async {
      await repo.saveReceiptPhotos(
        userId: userId,
        expenseId: 'e1',
        existingPhotoPaths: const [],
        newPhotos: [pick('a.jpg', [1]), pick('b.jpg', [2])],
      );
      final [keep, remove] = await repo.fetchReceiptPhotos(userId: userId, expenseId: 'e1');
      expect(keep, endsWith('_a.jpg.enc'));
      expect(File(keep).readAsBytesSync(), isNot([1]));
      expect(await vault.readDecrypted(keep), [1]);

      await repo.saveReceiptPhotos(
        userId: userId,
        expenseId: 'e1',
        existingPhotoPaths: [keep],
        newPhotos: [pick('c.jpg', [3])],
      );

      final paths = await repo.fetchReceiptPhotos(userId: userId, expenseId: 'e1');
      expect(paths, hasLength(2));
      expect(paths.first, keep);
      expect(await vault.readDecrypted(paths.last), [3]);
      expect(File(remove).existsSync(), isFalse);
    });

    test('deleteReceiptPhotos removes one expense and its files', () async {
      await repo.saveReceiptPhotos(userId: userId, expenseId: 'e1', existingPhotoPaths: const [], newPhotos: [pick('a.jpg', [1])]);
      await repo.saveReceiptPhotos(userId: userId, expenseId: 'e2', existingPhotoPaths: const [], newPhotos: [pick('b.jpg', [2])]);
      final e1 = await repo.fetchReceiptPhotos(userId: userId, expenseId: 'e1');
      final e2 = await repo.fetchReceiptPhotos(userId: userId, expenseId: 'e2');

      await repo.deleteReceiptPhotos(userId: userId, expenseId: 'e1');

      expect(await repo.fetchReceiptPhotos(userId: userId, expenseId: 'e1'), isEmpty);
      expect(await repo.fetchReceiptPhotos(userId: userId, expenseId: 'e2'), e2);
      expect(File(e1.single).existsSync(), isFalse);
      expect(File(e2.single).existsSync(), isTrue);
    });

    test('deleteReceiptsForExpenses removes only the listed expenses', () async {
      for (final id in ['e1', 'e2', 'e3']) {
        await repo.saveReceiptPhotos(userId: userId, expenseId: id, existingPhotoPaths: const [], newPhotos: [pick('$id.jpg', [1])]);
      }
      final e1 = await repo.fetchReceiptPhotos(userId: userId, expenseId: 'e1');
      final e2 = await repo.fetchReceiptPhotos(userId: userId, expenseId: 'e2');
      final e3 = await repo.fetchReceiptPhotos(userId: userId, expenseId: 'e3');

      await repo.deleteReceiptsForExpenses(userId: userId, expenseIds: ['e1', 'e2']);

      expect((await storedMap()).keys, ['e3']);
      expect(File(e1.single).existsSync(), isFalse);
      expect(File(e2.single).existsSync(), isFalse);
      expect(File(e3.single).existsSync(), isTrue);
    });

    test('deleteAllForUser removes the map and every file', () async {
      await repo.saveReceiptPhotos(userId: userId, expenseId: 'e1', existingPhotoPaths: const [], newPhotos: [pick('a.jpg', [1])]);
      final e1 = await repo.fetchReceiptPhotos(userId: userId, expenseId: 'e1');

      await repo.deleteAllForUser(userId: userId);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(prefsKey), isFalse);
      expect(File(e1.single).existsSync(), isFalse);
    });
  });
}
