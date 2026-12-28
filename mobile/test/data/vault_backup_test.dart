import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/vault_backup.dart';

// Tests use a low iteration count so they run fast; decodeBackup's
// minIterations is lowered to match. One test measures the real count.
const fast = 1000;

Uint8List bytes(List<int> b) => Uint8List.fromList(b);

final docs = [
  BackupDocument(
    id: 'd1',
    tripId: 't1',
    title: 'Passport',
    notes: 'Renew soon',
    expiryDate: '2031-03-12',
    reminderLeadDays: 30,
    files: [
      BackupFile(name: 'passport.jpg', mime: 'image/jpeg', bytes: bytes(List.generate(3000, (i) => i % 256))),
      BackupFile(name: 'visa.pdf', mime: 'application/pdf', bytes: bytes(utf8.encode('%PDF-1.4 fake'))),
    ],
  ),
  const BackupDocument(id: 'd2', tripId: 't2', title: 'पासपोर्ट 京都 Ž', files: []),
];

Future<Uint8List> seal([String password = 'correct horse']) =>
    encodeBackup(docs, password, iterations: fast, now: DateTime.utc(2026, 1, 2));

Future<DecodedBackup> open(Uint8List file, [String password = 'correct horse']) =>
    decodeBackup(file, password, minIterations: fast);

Matcher throwsBackup(String message) =>
    throwsA(isA<BackupException>().having((e) => e.message, 'message', message));

void main() {
  test('round trip keeps every field and byte, including non-Latin titles', () async {
    final decoded = await open(await seal());
    expect(decoded.createdAt, DateTime.utc(2026, 1, 2));
    expect(decoded.documents, hasLength(2));
    final a = decoded.documents[0];
    expect(a.id, 'd1');
    expect(a.tripId, 't1');
    expect(a.title, 'Passport');
    expect(a.notes, 'Renew soon');
    expect(a.expiryDate, '2031-03-12');
    expect(a.reminderLeadDays, 30);
    expect(a.files.map((f) => f.name), ['passport.jpg', 'visa.pdf']);
    expect(a.files.map((f) => f.mime), ['image/jpeg', 'application/pdf']);
    expect(a.files[0].bytes, docs[0].files[0].bytes);
    expect(a.files[1].bytes, docs[0].files[1].bytes);
    final b = decoded.documents[1];
    expect(b.title, 'पासपोर्ट 京都 Ž');
    expect(b.expiryDate, isNull);
    expect(b.reminderLeadDays, isNull);
    expect(b.files, isEmpty);
  });

  test('the header is laid out as documented', () async {
    final file = await seal();
    expect(ascii.decode(file.sublist(0, 4)), 'PKBV');
    expect(file[4], 1);
    expect(file[5], 1);
    expect(ByteData.sublistView(file, 6, 10).getUint32(0), fast);
  });

  test('the default iteration count is 600000', () {
    expect(defaultBackupIterations, 600000);
  });

  test('nothing readable is in the file', () async {
    final text = latin1.decode(await seal());
    for (final secret in ['Passport', 'Renew', 'passport.jpg', '2031-03-12', '%PDF']) {
      expect(text, isNot(contains(secret)));
    }
  });

  test('a wrong password fails with the shared message', () async {
    await expectLater(open(await seal(), 'wrong horse'),
        throwsBackup(BackupException.wrongPasswordOrDamaged));
  });

  test('one flipped byte anywhere in the header, ciphertext or tag fails', () async {
    final file = await seal();
    // Byte 4 (version) and 5 (KDF) get their own checks; the rest go to GCM.
    for (final index in [7, 12, 30, 40, file.length ~/ 2, file.length - 1]) {
      final damaged = Uint8List.fromList(file)..[index] ^= 0x01;
      await expectLater(open(damaged), throwsBackup(BackupException.wrongPasswordOrDamaged),
          reason: 'byte $index');
    }
  });

  test('a changed iteration count fails (the header is authenticated)', () async {
    final file = await seal();
    ByteData.sublistView(file, 6, 10).setUint32(0, fast + 1);
    await expectLater(open(file), throwsBackup(BackupException.wrongPasswordOrDamaged));
  });

  test('a truncated file fails', () async {
    final file = await seal();
    await expectLater(open(file.sublist(0, file.length - 5)),
        throwsBackup(BackupException.wrongPasswordOrDamaged));
    await expectLater(open(file.sublist(0, 20)), throwsBackup(BackupException.wrongPasswordOrDamaged));
  });

  test('a file that is not a backup says so', () async {
    await expectLater(open(bytes(utf8.encode('%PDF-1.4 hello world, not a backup at all'))),
        throwsBackup(BackupException.notABackup));
    await expectLater(open(bytes([])), throwsBackup(BackupException.notABackup));
  });

  test('a version 2 file asks for an app update', () async {
    final file = await seal();
    file[4] = 2;
    await expectLater(open(file), throwsBackup(BackupException.newerVersion));
  });

  test('an unknown KDF id fails', () async {
    final file = await seal();
    file[5] = 9;
    await expectLater(open(file), throwsBackup(BackupException.wrongPasswordOrDamaged));
  });

  test('iteration counts outside the accepted range are rejected before any work', () async {
    final file = await seal();
    await expectLater(decodeBackup(file, 'correct horse'),
        throwsBackup(BackupException.wrongPasswordOrDamaged),
        reason: '1000 is below the real minimum of 100000');
    ByteData.sublistView(file, 6, 10).setUint32(0, maxBackupIterations + 1);
    await expectLater(open(file), throwsBackup(BackupException.wrongPasswordOrDamaged));
  });

  test('two exports of the same data differ (random salt and nonce)', () async {
    final a = await seal();
    final b = await seal();
    expect(a.sublist(10, 26), isNot(b.sublist(10, 26)));
    expect(a.sublist(26, 38), isNot(b.sublist(26, 38)));
    expect(a, isNot(b));
  });

  test('the vault key never appears in the file', () async {
    // The backup takes only documents and a password: there is no way to pass
    // the vault key in. Check that a key-shaped value in a title is sealed too.
    const vaultKey = 'q2V0ZXN0LXZhdWx0LWtleS0zMi1ieXRlcy1sb25nIQ==';
    final file = await encodeBackup(
      [const BackupDocument(id: 'k', tripId: 't', title: vaultKey)],
      'password1',
      iterations: fast,
    );
    expect(latin1.decode(file), isNot(contains(vaultKey)));
    expect(latin1.decode(file), isNot(contains(base64Decode(vaultKey).map((b) => b.toRadixString(16)).join())));
  });

  test('an export over the size cap is refused', () async {
    final big = BackupDocument(
      id: 'big',
      tripId: 't',
      title: 'Big',
      files: [BackupFile(name: 'a', mime: '', bytes: Uint8List(maxBackupPlaintextBytes))],
    );
    await expectLater(encodeBackup([big], 'password1', iterations: fast),
        throwsBackup(BackupException.tooLargeToExport));
  });

  test('a file over the import cap is refused without decrypting', () async {
    final huge = Uint8List(maxBackupFileBytes + 1);
    huge.setAll(0, ascii.encode('PKBV'));
    await expectLater(open(huge), throwsBackup(BackupException.tooLargeToImport));
  });

  test('600000 PBKDF2 iterations on this machine (timing, recorded in results)', () async {
    final watch = Stopwatch()..start();
    final file = await encodeBackup(docs, 'correct horse', now: DateTime.utc(2026));
    final encodeMs = watch.elapsedMilliseconds;
    watch.reset();
    final decoded = await decodeBackup(file, 'correct horse');
    final decodeMs = watch.elapsedMilliseconds;
    expect(decoded.documents, hasLength(2));
    // ignore: avoid_print
    print('PBKDF2 600000: export ${encodeMs}ms, restore ${decodeMs}ms');
  }, timeout: const Timeout(Duration(minutes: 3)));
}
