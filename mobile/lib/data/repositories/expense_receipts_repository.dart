import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../local_vault.dart';

/// Receipt photos for expenses never leave the device — the expense record
/// itself syncs to the backend, but its attached bill photos are kept purely
/// local, correlated by the expense's (server-assigned) id, mirroring
/// [DocumentsRepository]'s storage pattern. The photos are stored encrypted
/// (`.enc`); the metadata only maps expense ids to paths, so it stays plain.
class ExpenseReceiptsRepository {
  ExpenseReceiptsRepository(this._vault);

  final LocalVault _vault;

  /// One migration per user per launch. A failed run is removed so the next
  /// access retries it.
  final _migrations = <String, Future<void>>{};

  static const _folderName = 'expense_receipts';

  String _prefsKey(String userId) => 'expense_receipts_$userId';

  Future<List<String>> fetchReceiptPhotos({
    required String userId,
    required String expenseId,
  }) async {
    await _ensureMigrated(userId);
    final map = await _readMap(userId);
    return map[expenseId] ?? const [];
  }

  Future<void> saveReceiptPhotos({
    required String userId,
    required String expenseId,
    required List<String> existingPhotoPaths,
    List<XFile> newPhotos = const [],
  }) async {
    await _ensureMigrated(userId);
    final newPaths = await Future.wait(newPhotos.map(_persistImage));
    final photoPaths = [...existingPhotoPaths, ...newPaths];
    final map = await _readMap(userId);
    final removedPaths = (map[expenseId] ?? const <String>[])
        .where((p) => !existingPhotoPaths.contains(p))
        .toList();
    map[expenseId] = photoPaths;
    await _writeMap(userId, map);
    await _vault.deleteFiles(removedPaths);
  }

  Future<void> deleteReceiptPhotos({
    required String userId,
    required String expenseId,
  }) async {
    await _ensureMigrated(userId);
    final map = await _readMap(userId);
    final removed = map.remove(expenseId);
    await _writeMap(userId, map);
    if (removed != null) await _vault.deleteFiles(removed);
  }

  /// Called when a whole trip (and its expenses) is deleted, so receipt
  /// photos for expenses that no longer exist don't stay orphaned forever.
  Future<void> deleteReceiptsForExpenses({
    required String userId,
    required List<String> expenseIds,
  }) async {
    await _ensureMigrated(userId);
    final map = await _readMap(userId);
    final removed = <String>[];
    for (final expenseId in expenseIds) {
      removed.addAll(map.remove(expenseId) ?? const []);
    }
    await _writeMap(userId, map);
    await _vault.deleteFiles(removed);
  }

  /// Removes every receipt photo this user saved on this device. Used when
  /// the account is deleted.
  Future<void> deleteAllForUser({required String userId}) async {
    await _ensureMigrated(userId);
    final map = await _readMap(userId);
    for (final paths in map.values) {
      await _vault.deleteFiles(paths);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey(userId));
  }

  Future<Map<String, List<String>>> _readMap(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey(userId));
    if (raw == null) return {};
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return decoded.map((key, value) => MapEntry(key, (value as List<dynamic>).cast<String>()));
  }

  Future<void> _writeMap(String userId, Map<String, List<String>> map) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey(userId), jsonEncode(map));
  }

  Future<String> _persistImage(XFile picked) async {
    if (kIsWeb) return picked.path;
    return _vault.saveEncrypted(picked, _folderName);
  }

  Future<void> _ensureMigrated(String userId) {
    if (kIsWeb) return Future.value();
    return _migrations[userId] ??= _migrate(userId).catchError((Object error, StackTrace stack) {
      _migrations.remove(userId);
      Error.throwWithStackTrace(error, stack);
    });
  }

  /// Encrypts receipt photos older versions stored in plain form. The order
  /// makes an interrupted run safe to repeat: until step 2 the map still
  /// points at the plain files (any `.enc` copies are simply rewritten next
  /// time), and after step 2 nothing is lost if step 3 doesn't finish,
  /// because the sweep in step 4 deletes the plain leftovers on the next
  /// launch.
  Future<void> _migrate(String userId) async {
    await _vault.cleanUpSharedCopiesOnLaunch();
    final map = await _readMap(userId);

    // 1. Write an encrypted copy of every plain file that still exists. A
    // file that is missing or can't be encrypted keeps its old path.
    final toDelete = <String>[];
    var changed = false;
    final migrated = <String, List<String>>{};
    for (final MapEntry(key: expenseId, value: oldPaths) in map.entries) {
      final paths = <String>[];
      for (final path in oldPaths) {
        paths.add(await _vault.encryptLegacyPath(path, toDelete));
      }
      if (!listEquals(paths, oldPaths)) changed = true;
      migrated[expenseId] = paths;
    }

    // 2. Save the map once, pointing at the encrypted copies.
    if (changed) await _writeMap(userId, migrated);

    // 3. Only now delete the plain files the map no longer uses.
    await _vault.deleteFiles(toDelete);

    // 4. Remove plain files an earlier run left behind between 2 and 3.
    await _vault.deletePlainSiblings(migrated.values.expand((paths) => paths));
  }
}
