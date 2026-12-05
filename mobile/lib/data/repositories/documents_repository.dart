import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/travel_document.dart';
import '../local_vault.dart';

/// Travel documents never leave the device — no backend calls here. Metadata
/// is kept in SharedPreferences, one encrypted entry per document (titles and
/// notes can be personal); photos and files are stored encrypted (`.enc`) in
/// the app's documents directory on Android/iOS. On web there's no persistent
/// filesystem, so entries stay plain and the picked file's blob URL is kept
/// as-is for the session.
class DocumentsRepository {
  DocumentsRepository(this._vault);

  final LocalVault _vault;

  /// One migration per user per launch. A failed run is removed so the next
  /// access retries it.
  final _migrations = <String, Future<void>>{};

  static const _folderName = 'travel_documents';

  String _prefsKey(String userId) => 'travel_documents_$userId';

  Future<List<TravelDocument>> fetchDocuments({
    required String userId,
    required String tripId,
  }) async {
    final documents = await fetchAllDocuments(userId: userId);
    return documents.where((doc) => doc.tripId == tripId).toList();
  }

  Future<List<TravelDocument>> fetchAllDocuments({required String userId}) async {
    await _ensureMigrated(userId);
    return _readAll(userId);
  }

  Future<TravelDocument> addDocument({
    required String userId,
    required String tripId,
    required String title,
    String notes = '',
    List<XFile> photos = const [],
  }) async {
    await _ensureMigrated(userId);
    final imagePaths = await Future.wait(photos.map(_persistImage));
    final document = TravelDocument(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      tripId: tripId,
      title: title,
      notes: notes,
      imagePaths: imagePaths,
    );
    final read = await _readEntries(userId);
    await _writeAll(userId, [...read.documents, document], unreadable: read.unreadable);
    return document;
  }

  /// [existingPhotoPaths] are the already-persisted photos the user chose to
  /// keep (already excludes anything they removed in the editor);
  /// [newPhotos] are freshly picked and still need persisting.
  Future<void> updateDocument({
    required String userId,
    required String documentId,
    required String title,
    String notes = '',
    List<String> existingPhotoPaths = const [],
    List<XFile> newPhotos = const [],
  }) async {
    await _ensureMigrated(userId);
    final read = await _readEntries(userId);
    final newPaths = await Future.wait(newPhotos.map(_persistImage));
    final imagePaths = [...existingPhotoPaths, ...newPaths];
    final removedPaths = <String>[];
    final updated = <TravelDocument>[];
    for (final doc in read.documents) {
      if (doc.id != documentId) {
        updated.add(doc);
        continue;
      }
      removedPaths.addAll(doc.imagePaths.where((p) => !existingPhotoPaths.contains(p)));
      updated.add(doc.copyWith(title: title, notes: notes, imagePaths: imagePaths));
    }
    // Saved before the removed files are deleted, so a failure in between
    // never leaves an entry pointing at a deleted file.
    await _writeAll(userId, updated, unreadable: read.unreadable);
    await _vault.deleteFiles(removedPaths);
  }

  Future<void> deleteDocument({
    required String userId,
    required String documentId,
  }) async {
    await _removeWhere(userId, (doc) => doc.id == documentId);
  }

  /// Called when a whole trip is deleted, so its photo-journal entries don't
  /// stay orphaned in this user's SharedPreferences list forever.
  Future<void> deleteDocumentsForTrip({
    required String userId,
    required String tripId,
  }) async {
    await _removeWhere(userId, (doc) => doc.tripId == tripId);
  }

  /// Removes every document and photo this user saved on this device. Used
  /// when the account is deleted. If the key can't be read, the plain photos
  /// of entries older versions saved are still deleted and the error is
  /// rethrown. The entries are removed in every case, so nothing about the
  /// deleted account stays readable later.
  Future<void> deleteAllForUser({required String userId}) async {
    try {
      final documents = await fetchAllDocuments(userId: userId);
      for (final doc in documents) {
        await _vault.deleteFiles(doc.imagePaths);
      }
    } on Object catch (_) {
      // Without the key the migration never ran, so plain entries still
      // point at plain photos that anyone can open without the key. The
      // privacy page promises these are deleted with the account.
      try {
        final prefs = await SharedPreferences.getInstance();
        final paths = <String>[];
        for (final entry in prefs.getStringList(_prefsKey(userId)) ?? <String>[]) {
          if (LocalVault.isEncryptedText(entry)) continue;
          try {
            final doc = TravelDocument.fromJson(jsonDecode(entry) as Map<String, dynamic>);
            paths.addAll(doc.imagePaths);
          } catch (_) {
            // A damaged entry has no paths to delete; the rest still are.
          }
        }
        await _vault.deleteFiles(paths);
      } catch (_) {
        // Best effort: the original error below is what the caller sees.
      }
      rethrow;
    } finally {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefsKey(userId));
    }
  }

  Future<void> _removeWhere(String userId, bool Function(TravelDocument doc) test) async {
    await _ensureMigrated(userId);
    final read = await _readEntries(userId);
    final removed = read.documents.where(test).toList();
    await _writeAll(
      userId,
      read.documents.where((doc) => !test(doc)).toList(),
      unreadable: read.unreadable,
    );
    for (final doc in removed) {
      await _vault.deleteFiles(doc.imagePaths);
    }
  }

  Future<String> _persistImage(XFile picked) async {
    if (kIsWeb) return picked.path;
    return _vault.saveEncrypted(picked, _folderName);
  }

  Future<List<TravelDocument>> _readAll(String userId) async =>
      (await _readEntries(userId)).documents;

  /// Reads every entry. `enc1:` entries are decrypted; anything else is the
  /// plain JSON written by older versions (and on web), reported through
  /// `hasPlainEntries` so the migration rewrites it.
  ///
  /// An `enc1:` entry that can't be decrypted (damaged, or written with a
  /// key this device no longer has) is left out of `documents` and returned
  /// as-is in `unreadable`, so one bad entry doesn't lock the whole list and
  /// [_writeAll] keeps it instead of dropping it. A key that can't be read
  /// at all still throws.
  Future<({List<TravelDocument> documents, bool hasPlainEntries, List<String> unreadable})>
      _readEntries(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_prefsKey(userId)) ?? [];
    var hasPlainEntries = false;
    final documents = <TravelDocument>[];
    final unreadable = <String>[];
    for (final entry in raw) {
      final String json;
      if (LocalVault.isEncryptedText(entry)) {
        try {
          json = await _vault.decryptText(entry);
        } on Object catch (error) {
          if (!LocalVault.isUndecryptable(error)) rethrow;
          unreadable.add(entry);
          continue;
        }
      } else {
        json = entry;
        hasPlainEntries = true;
      }
      documents.add(TravelDocument.fromJson(jsonDecode(json) as Map<String, dynamic>));
    }
    return (documents: documents, hasPlainEntries: hasPlainEntries, unreadable: unreadable);
  }

  Future<void> _writeAll(
    String userId,
    List<TravelDocument> documents, {
    required List<String> unreadable,
  }) async {
    final entries = kIsWeb
        ? documents.map((d) => jsonEncode(d.toJson())).toList()
        : await Future.wait(documents.map((d) => _vault.encryptText(jsonEncode(d.toJson()))));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_prefsKey(userId), [...unreadable, ...entries]);
  }

  Future<void> _ensureMigrated(String userId) {
    if (kIsWeb) return Future.value();
    return _migrations[userId] ??= _migrate(userId).catchError((Object error, StackTrace stack) {
      _migrations.remove(userId);
      Error.throwWithStackTrace(error, stack);
    });
  }

  /// Encrypts what older versions stored in plain form. The order makes an
  /// interrupted run safe to repeat: until step 2 the metadata still points
  /// at the plain files (any `.enc` copies are simply rewritten next time),
  /// and after step 2 nothing is lost if step 3 doesn't finish, because the
  /// sweep in step 4 deletes the plain leftovers on the next launch.
  Future<void> _migrate(String userId) async {
    await _vault.cleanUpSharedCopiesOnLaunch();
    final read = await _readEntries(userId);

    // 1. Write an encrypted copy of every plain file that still exists. A
    // file that is missing or can't be encrypted keeps its old path.
    final toDelete = <String>[];
    var changed = read.hasPlainEntries;
    final migrated = <TravelDocument>[];
    for (final doc in read.documents) {
      final paths = <String>[];
      for (final path in doc.imagePaths) {
        paths.add(await _vault.encryptLegacyPath(path, toDelete));
      }
      if (!listEquals(paths, doc.imagePaths)) changed = true;
      migrated.add(doc.copyWith(imagePaths: paths));
    }

    // 2. Save all metadata once, fully encrypted, pointing at the copies.
    if (changed) await _writeAll(userId, migrated, unreadable: read.unreadable);

    // 3. Only now delete the plain files the metadata no longer uses.
    await _vault.deleteFiles(toDelete);

    // 4. Remove plain files an earlier run left behind between 2 and 3.
    await _vault.deletePlainSiblings(migrated.expand((doc) => doc.imagePaths));
  }
}
