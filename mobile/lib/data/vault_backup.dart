import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

// Encrypted backup of the travel documents vault: one file the user saves or
// shares themselves. Pure crypto and file format; no UI, storage or network.
//
// File format, version 1 (extension .pkbvault; integers are big-endian):
//
//   offset  size  field
//   0       4     magic "PKBV"
//   4       1     format version (1)
//   5       1     KDF id (1 = PBKDF2-HMAC-SHA256)
//   6       4     KDF iterations (written 600000; readers accept 100000..5000000)
//   10      16    random salt
//   26      12    random AES-GCM nonce
//   38      n     AES-256-GCM ciphertext
//   38+n    16    GCM authentication tag
//
//   key       = PBKDF2-HMAC-SHA256(UTF-8 bytes of the password, salt, iterations), 32 bytes
//   AAD       = bytes 0..37 (the whole header), so changing any header byte
//               fails authentication
//   plaintext = u32 manifest length | manifest JSON (UTF-8) | file bytes, in
//               manifest order, back to back
//   manifest  = {"v":1,"createdAt":"<ISO 8601>","documents":[{"id","tripId",
//               "title","notes","expiryDate"?,"reminderLeadDays"?,
//               "files":[{"name","mime","size"}]}]}
//
// The salt and nonce are new for every export. The phone's own vault key is
// never written: files are decrypted with it and sealed again under the
// password-derived key. A wrong password and a damaged file both fail the
// GCM check and cannot be told apart, so both report the same message.
// The whole payload is held in memory (single-shot AES-GCM), so exports are
// capped at [maxBackupPlaintextBytes] and imports at [maxBackupFileBytes].

const backupFileExtension = 'pkbvault';
const backupMimeType = 'application/octet-stream';

const _magic = [0x50, 0x4B, 0x42, 0x56]; // "PKBV"
const backupFormatVersion = 1;
const _kdfPbkdf2Sha256 = 1;

/// OWASP's 2023 guidance for PBKDF2-HMAC-SHA256. Stored in the header, so it
/// can change later without a new format version.
const defaultBackupIterations = 600000;
const minBackupIterations = 100000;
const maxBackupIterations = 5000000;

const _saltLength = 16;
const _nonceLength = 12;
const _tagLength = 16;
const backupHeaderLength = 38;

const maxBackupPlaintextBytes = 64 * 1024 * 1024;
const maxBackupFileBytes = 96 * 1024 * 1024;

const minBackupPasswordLength = 8;

class BackupException implements Exception {
  const BackupException(this.message);
  final String message;

  static const wrongPasswordOrDamaged = 'Wrong password or damaged file';
  static const notABackup = 'Not a Packurbag backup';
  static const newerVersion = 'Made by a newer app version. Update Packurbag to open it.';
  static const tooLargeToExport = 'Too large to back up in one file';
  static const tooLargeToImport = 'This file is too large to restore';

  @override
  String toString() => 'BackupException: $message';
}

class BackupFile {
  const BackupFile({required this.name, required this.mime, required this.bytes});
  final String name;
  final String mime;
  final Uint8List bytes;
}

class BackupDocument {
  const BackupDocument({
    required this.id,
    required this.tripId,
    required this.title,
    this.notes = '',
    this.expiryDate,
    this.reminderLeadDays,
    this.files = const [],
  });

  final String id;
  final String tripId;
  final String title;
  final String notes;

  /// `yyyy-MM-dd`, as the entry stores it.
  final String? expiryDate;
  final int? reminderLeadDays;
  final List<BackupFile> files;
}

class DecodedBackup {
  const DecodedBackup({required this.createdAt, required this.documents});
  final DateTime? createdAt;
  final List<BackupDocument> documents;
}

/// Seals [documents] under [password]. Runs the key derivation and the
/// encryption on a background isolate.
Future<Uint8List> encodeBackup(
  List<BackupDocument> documents,
  String password, {
  int iterations = defaultBackupIterations,
  DateTime? now,
}) async {
  if (iterations < 1) throw ArgumentError.value(iterations, 'iterations');
  final plaintext = _buildPlaintext(documents, now ?? DateTime.now());
  final random = Random.secure();
  final salt = Uint8List.fromList(List.generate(_saltLength, (_) => random.nextInt(256)));
  final nonce = Uint8List.fromList(List.generate(_nonceLength, (_) => random.nextInt(256)));
  final header = BytesBuilder()
    ..add(_magic)
    ..addByte(backupFormatVersion)
    ..addByte(_kdfPbkdf2Sha256)
    ..add(_u32(iterations))
    ..add(salt)
    ..add(nonce);
  return compute(_seal, (header.toBytes(), utf8.encode(password), plaintext));
}

/// Opens a backup made by [encodeBackup]. Throws [BackupException] for a file
/// that is not a backup, comes from a newer app, or fails to decrypt.
/// [minIterations] is lowered only by tests, to use small iteration counts.
Future<DecodedBackup> decodeBackup(
  Uint8List file,
  String password, {
  int minIterations = minBackupIterations,
}) async {
  if (file.length > maxBackupFileBytes) {
    throw const BackupException(BackupException.tooLargeToImport);
  }
  if (file.length < 4 || !listEquals(file.sublist(0, 4), _magic)) {
    throw const BackupException(BackupException.notABackup);
  }
  if (file.length < 5) throw const BackupException(BackupException.wrongPasswordOrDamaged);
  if (file[4] > backupFormatVersion) {
    throw const BackupException(BackupException.newerVersion);
  }
  if (file[4] != backupFormatVersion ||
      file.length < backupHeaderLength + _tagLength + 4 ||
      file[5] != _kdfPbkdf2Sha256) {
    throw const BackupException(BackupException.wrongPasswordOrDamaged);
  }
  final iterations = ByteData.sublistView(file, 6, 10).getUint32(0);
  if (iterations < minIterations || iterations > maxBackupIterations) {
    throw const BackupException(BackupException.wrongPasswordOrDamaged);
  }
  final Uint8List plaintext;
  try {
    plaintext = await compute(_open, (file, utf8.encode(password), iterations));
  } on Object {
    throw const BackupException(BackupException.wrongPasswordOrDamaged);
  }
  return _parsePlaintext(plaintext);
}

// ---- Plaintext -------------------------------------------------------------

Uint8List _buildPlaintext(List<BackupDocument> documents, DateTime now) {
  var fileBytes = 0;
  for (final doc in documents) {
    for (final f in doc.files) {
      fileBytes += f.bytes.length;
    }
  }
  final manifest = utf8.encode(jsonEncode({
    'v': 1,
    'createdAt': now.toUtc().toIso8601String(),
    'documents': [
      for (final doc in documents)
        {
          'id': doc.id,
          'tripId': doc.tripId,
          'title': doc.title,
          'notes': doc.notes,
          if (doc.expiryDate != null) 'expiryDate': doc.expiryDate,
          if (doc.reminderLeadDays != null) 'reminderLeadDays': doc.reminderLeadDays,
          'files': [
            for (final f in doc.files) {'name': f.name, 'mime': f.mime, 'size': f.bytes.length},
          ],
        },
    ],
  }));
  if (4 + manifest.length + fileBytes > maxBackupPlaintextBytes) {
    throw const BackupException(BackupException.tooLargeToExport);
  }
  final out = BytesBuilder(copy: false)
    ..add(_u32(manifest.length))
    ..add(manifest);
  for (final doc in documents) {
    for (final f in doc.files) {
      out.add(f.bytes);
    }
  }
  return out.toBytes();
}

DecodedBackup _parsePlaintext(Uint8List plain) {
  const damaged = BackupException(BackupException.wrongPasswordOrDamaged);
  try {
    if (plain.length < 4) throw damaged;
    final manifestLength = ByteData.sublistView(plain, 0, 4).getUint32(0);
    if (4 + manifestLength > plain.length) throw damaged;
    final manifest = jsonDecode(utf8.decode(plain.sublist(4, 4 + manifestLength)));
    if (manifest is! Map<String, dynamic> || manifest['v'] != 1) throw damaged;
    final rawDocs = manifest['documents'];
    if (rawDocs is! List) throw damaged;
    var offset = 4 + manifestLength;
    final documents = <BackupDocument>[];
    for (final raw in rawDocs) {
      if (raw is! Map<String, dynamic>) throw damaged;
      final id = raw['id'];
      final tripId = raw['tripId'];
      final title = raw['title'];
      final notes = raw['notes'] ?? '';
      final expiry = raw['expiryDate'];
      final lead = raw['reminderLeadDays'];
      final rawFiles = raw['files'] ?? const [];
      if (id is! String || id.isEmpty || tripId is! String || title is! String || notes is! String) {
        throw damaged;
      }
      if (expiry != null && (expiry is! String || DateTime.tryParse(expiry) == null)) throw damaged;
      if (lead != null && (lead is! int || lead < 0 || lead > 3650)) throw damaged;
      if (rawFiles is! List) throw damaged;
      final files = <BackupFile>[];
      for (final rf in rawFiles) {
        if (rf is! Map<String, dynamic>) throw damaged;
        final name = rf['name'];
        final mime = rf['mime'] ?? '';
        final size = rf['size'];
        if (name is! String || mime is! String || size is! int || size < 0) throw damaged;
        if (offset + size > plain.length) throw damaged;
        files.add(BackupFile(
          name: name,
          mime: mime,
          bytes: Uint8List.sublistView(plain, offset, offset + size),
        ));
        offset += size;
      }
      documents.add(BackupDocument(
        id: id,
        tripId: tripId,
        title: title,
        notes: notes,
        expiryDate: expiry as String?,
        reminderLeadDays: lead as int?,
        files: files,
      ));
    }
    if (offset != plain.length) throw damaged;
    final createdAt = manifest['createdAt'];
    return DecodedBackup(
      createdAt: createdAt is String ? DateTime.tryParse(createdAt) : null,
      documents: documents,
    );
  } on BackupException {
    rethrow;
  } on Object {
    throw damaged;
  }
}

// ---- Crypto (top-level so compute() can run it on another isolate) --------

Uint8List _u32(int value) => (ByteData(4)..setUint32(0, value)).buffer.asUint8List();

Future<SecretKey> _deriveKey(List<int> password, List<int> salt, int iterations) {
  return Pbkdf2.hmacSha256(iterations: iterations, bits: 256)
      .deriveKey(secretKey: SecretKey(password), nonce: salt);
}

Future<Uint8List> _seal((Uint8List, List<int>, Uint8List) input) async {
  final (header, password, plaintext) = input;
  final iterations = ByteData.sublistView(header, 6, 10).getUint32(0);
  final salt = header.sublist(10, 10 + _saltLength);
  final nonce = header.sublist(26, 26 + _nonceLength);
  final key = await _deriveKey(password, salt, iterations);
  final box = await AesGcm.with256bits().encrypt(
    plaintext,
    secretKey: key,
    nonce: nonce,
    aad: header,
  );
  return (BytesBuilder(copy: false)
        ..add(header)
        ..add(box.cipherText)
        ..add(box.mac.bytes))
      .toBytes();
}

Future<Uint8List> _open((Uint8List, List<int>, int) input) async {
  final (file, password, iterations) = input;
  final header = file.sublist(0, backupHeaderLength);
  final salt = header.sublist(10, 10 + _saltLength);
  final nonce = header.sublist(26, 26 + _nonceLength);
  final key = await _deriveKey(password, salt, iterations);
  final box = SecretBox(
    file.sublist(backupHeaderLength, file.length - _tagLength),
    nonce: nonce,
    mac: Mac(file.sublist(file.length - _tagLength)),
  );
  final clear = await AesGcm.with256bits().decrypt(box, secretKey: key, aad: header);
  return Uint8List.fromList(clear);
}
