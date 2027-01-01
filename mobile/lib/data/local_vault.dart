import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../widgets/attachment_thumbnail.dart';

const _nonceLength = 12;
const _macLength = 16;

/// Payloads smaller than this are encrypted on the calling isolate. Spawning
/// an isolate costs more than encrypting a document's title and notes, and
/// the documents list decrypts one entry per document on every read.
const _isolateThreshold = 64 * 1024;

// Top-level so compute() can run them in a background isolate: AES in pure
// Dart is slow enough on a multi-megabyte photo to freeze the UI otherwise.
// The output is nonce (12 bytes) + ciphertext + MAC (16 bytes).
Future<Uint8List> _seal((List<int>, List<int>) input) async {
  final (key, data) = input;
  final box = await AesGcm.with256bits().encrypt(data, secretKey: SecretKey(key));
  return box.concatenation();
}

Future<Uint8List> _open((List<int>, List<int>) input) async {
  final (key, data) = input;
  final box = SecretBox.fromConcatenation(
    data,
    nonceLength: _nonceLength,
    macLength: _macLength,
  );
  final clear = await AesGcm.with256bits().decrypt(box, secretKey: SecretKey(key));
  return Uint8List.fromList(clear);
}

/// Encrypts travel-document and receipt files (and document metadata) kept
/// on this device, with AES-256-GCM and one random key stored in the
/// platform's secure storage (the Android Keystore on Android).
///
/// Not used on web: there is no persistent file system there and the web
/// build isn't released, so the repositories keep their plain behavior.
class LocalVault {
  static const _keyName = 'packurbag_local_files_key_v1';
  // resetOnError is true by default on Android: a failed Keystore read
  // deletes the stored value and returns null, and the vault would then make
  // a new key and lose every encrypted file. With it off, the error reaches
  // _loadKey and is rethrown. The own namespace keeps a reset of the default
  // storage (TokenStorage's tokens) from erasing this key.
  static const androidOptions = AndroidOptions(
    resetOnError: false,
    storageNamespace: 'packurbag_local_vault',
  );
  static const _storage = FlutterSecureStorage(aOptions: androidOptions);
  static const _textPrefix = 'enc1:';
  static const _sharedFolder = 'shared_decrypted';

  // Static so every LocalVault shares one key, and two first uses at the
  // same time can't each generate (and store) a different key.
  static Future<Uint8List>? _keyFuture;
  static Future<void>? _launchCleanup;

  // Set when checkUpgradeStatus() reports stored data this plugin version
  // cannot read. While set, a missing key is an error, never a reason to make
  // a new key: that would orphan every file encrypted with the old one.
  static bool _storageUnreadable = false;

  /// Called by the startup check when secure storage lost or cannot read data.
  static void markStorageUnreadable() {
    _storageUnreadable = true;
    _keyFuture = null;
  }

  /// True while the startup check found the vault key unreadable.
  static bool get storageUnreadable => _storageUnreadable;

  /// Only after the user confirmed on the restore screen: lets the vault make
  /// a new key so a backup can be imported. Files encrypted with the lost key
  /// stay unreadable, so only the backup's contents come back.
  static void allowNewKeyForRestore() {
    _storageUnreadable = false;
    _keyFuture = null;
  }

  @visibleForTesting
  static void resetForTest() {
    _keyFuture = null;
    _launchCleanup = null;
    _storageUnreadable = false;
  }

  Future<Uint8List> _key() {
    return _keyFuture ??= _loadKey().catchError((Object error, StackTrace stack) {
      // Forget the failure so the next use asks secure storage again.
      _keyFuture = null;
      Error.throwWithStackTrace(error, stack);
    });
  }

  Future<Uint8List> _loadKey() async {
    // A read error is rethrown, never answered with a new key: replacing the
    // key would make every file already encrypted with it unreadable.
    final stored = await _storage.read(key: _keyName);
    if (stored != null) {
      // A FormatException from here would reach isUndecryptable, which reads
      // it as damaged data and hides every document. A damaged key has to
      // show as an error instead, so it becomes the same StateError as a key
      // of the wrong length.
      final Uint8List bytes;
      try {
        bytes = base64Decode(stored);
      } on FormatException {
        throw StateError('The stored file encryption key is damaged.');
      }
      if (bytes.length != 32) {
        throw StateError('The stored file encryption key is damaged.');
      }
      return bytes;
    }
    if (_storageUnreadable) {
      throw StateError('The file encryption key could not be read after the update.');
    }
    final random = Random.secure();
    final key = Uint8List.fromList(List.generate(32, (_) => random.nextInt(256)));
    await _storage.write(key: _keyName, value: base64Encode(key));
    return key;
  }

  Future<Uint8List> encrypt(List<int> data) async {
    final key = await _key();
    if (data.length < _isolateThreshold) return _seal((key, data));
    return compute(_seal, (key, data));
  }

  /// Throws if [data] was changed or was encrypted with another key.
  Future<Uint8List> decrypt(List<int> data) async {
    final key = await _key();
    if (data.length < _isolateThreshold) return _open((key, data));
    return compute(_open, (key, data));
  }

  Future<String> encryptText(String text) async =>
      '$_textPrefix${base64Encode(await encrypt(utf8.encode(text)))}';

  Future<String> decryptText(String value) async {
    if (!isEncryptedText(value)) {
      throw const FormatException('Not encrypted text');
    }
    final bytes = await decrypt(base64Decode(value.substring(_textPrefix.length)));
    return utf8.decode(bytes);
  }

  static bool isEncryptedText(String value) => value.startsWith(_textPrefix);

  /// True when [error] from [decrypt]/[decryptText] means the data itself
  /// can't be opened (changed, truncated, or sealed with another key), as
  /// opposed to the key being unavailable (a `PlatformException` from secure
  /// storage, or a `StateError` for a damaged key), which is rethrown.
  static bool isUndecryptable(Object error) =>
      error is SecretBoxAuthenticationError || error is FormatException || error is ArgumentError;

  /// Encrypts a freshly picked file into `<app documents>/<folderName>/` and
  /// returns the new `.enc` path.
  Future<String> saveEncrypted(XFile picked, String folderName) async {
    final bytes = await picked.readAsBytes();
    final docsDir = await getApplicationDocumentsDirectory();
    final folder = Directory('${docsDir.path}/$folderName');
    if (!await folder.exists()) await folder.create(recursive: true);
    final fileName = '${DateTime.now().microsecondsSinceEpoch}_${picked.name}.enc';
    final path = '${folder.path}/$fileName';
    await _writeAtomically(path, await encrypt(bytes));
    return path;
  }

  /// Writes an encrypted copy of [plainPath] next to it and returns its path
  /// (`<plainPath>.enc`). The plain file is left in place: the caller deletes
  /// it only after the metadata points at the encrypted copy.
  Future<String> encryptExistingFile(String plainPath) async {
    final bytes = await File(plainPath).readAsBytes();
    final encPath = '$plainPath.enc';
    await _writeAtomically(encPath, await encrypt(bytes));
    return encPath;
  }

  Future<Uint8List> readDecrypted(String path) async =>
      decrypt(await File(path).readAsBytes());

  /// Migration step for one stored path: returns the `.enc` path to store
  /// instead, and adds the plain path to [toDelete]. Paths already `.enc` or
  /// whose file is missing are returned unchanged. If the file can't be read
  /// or written, its plain path is kept so nothing is lost; any other error
  /// (such as the key being unavailable) is rethrown so the migration is
  /// retried later.
  Future<String> encryptLegacyPath(String path, List<String> toDelete) async {
    if (path.endsWith('.enc')) return path;
    try {
      if (!await File(path).exists()) return path;
      final encPath = await encryptExistingFile(path);
      toDelete.add(path);
      return encPath;
    } on FileSystemException {
      return path;
    }
  }

  /// Deletes the plain copy left next to an `.enc` file when an earlier
  /// migration stopped after saving the metadata but before deleting it.
  /// The plain copy is only deleted when the `.enc` file is really there.
  Future<void> deletePlainSiblings(Iterable<String> paths) async {
    for (final path in paths) {
      if (!path.endsWith('.enc')) continue;
      try {
        final plain = File(path.substring(0, path.length - '.enc'.length));
        if (await plain.exists() && await File(path).exists()) await plain.delete();
      } catch (_) {
        // Best effort: the next launch tries again.
      }
    }
  }

  /// Best-effort cleanup of persisted files backing removed/deleted photos.
  /// No-op on web (paths are blob: URLs, nothing to delete on the device) and
  /// swallows errors — a stale metadata entry pointing at an already-missing
  /// file must never block the delete the user actually asked for.
  Future<void> deleteFiles(Iterable<String> paths) async {
    if (kIsWeb) return;
    for (final path in paths) {
      evictAttachmentThumbnail(path);
      try {
        final file = File(path);
        if (await file.exists()) await file.delete();
      } catch (_) {
        // Best-effort — a missing/locked file shouldn't block deletion.
      }
    }
  }

  /// Decrypts [paths] into temporary files with their original names, hands
  /// them to [use] (the share sheet), and deletes them 10 minutes later.
  /// Paths that aren't encrypted are passed through as they are.
  Future<T> withDecryptedCopies<T>(
    List<String> paths,
    Future<T> Function(List<XFile> files) use,
  ) async {
    if (kIsWeb) return use(paths.map(XFile.new).toList());
    await cleanUpSharedCopies();
    final tempDir = await getTemporaryDirectory();
    final folder = Directory(
      '${tempDir.path}/$_sharedFolder/${DateTime.now().microsecondsSinceEpoch}',
    );
    await folder.create(recursive: true);
    try {
      final files = <XFile>[];
      final usedNames = <String>{};
      for (final path in paths) {
        if (!path.endsWith('.enc')) {
          files.add(XFile(path));
          continue;
        }
        final name = _originalName(path);
        // Two photos can share a name (image.jpg); give the second its own
        // subfolder so both keep the name the user picked.
        final dir = usedNames.add(name) ? folder.path : '${folder.path}/${files.length}';
        await Directory(dir).create(recursive: true);
        final copy = File('$dir/$name');
        await copy.writeAsBytes(await readDecrypted(path), flush: true);
        files.add(XFile(copy.path));
      }
      return await use(files);
    } finally {
      // Not deleted right away: on Android the share sheet returns while the
      // receiving app may still be reading the file. Anything a killed app
      // leaves behind is removed before the next share or at the next launch.
      Timer(const Duration(minutes: 10), () => _deleteQuietly(folder));
    }
  }

  /// Deletes every decrypted copy left from earlier shares.
  Future<void> cleanUpSharedCopies() async {
    if (kIsWeb) return;
    try {
      final tempDir = await getTemporaryDirectory();
      await _deleteQuietly(Directory('${tempDir.path}/$_sharedFolder'));
    } catch (_) {
      // Best effort: the temp folder may not exist yet.
    }
  }

  /// [cleanUpSharedCopies] at most once per app launch, called by the
  /// repositories' first access.
  Future<void> cleanUpSharedCopiesOnLaunch() =>
      _launchCleanup ??= cleanUpSharedCopies();

  /// `1712_passport.jpg.enc` → `passport.jpg`.
  static String _originalName(String path) {
    var name = path.split(Platform.pathSeparator).last.split('/').last;
    if (name.endsWith('.enc')) name = name.substring(0, name.length - 4);
    return name.replaceFirst(RegExp(r'^\d+_'), '');
  }

  // Written to a .tmp file and renamed, so a crash mid-write never leaves a
  // half-written .enc file that would fail to decrypt.
  static Future<void> _writeAtomically(String path, List<int> bytes) async {
    final tmp = File('$path.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(path);
  }

  static Future<void> _deleteQuietly(Directory dir) async {
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {
      // Best effort.
    }
  }
}
