import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:packurbag/data/local_vault.dart';

import '../helpers/fake_api.dart';
import '../helpers/fake_path_provider.dart';

const keyName = 'packurbag_local_files_key_v1';

/// Secure storage whose reads fail, like a Keystore that can't be opened.
class FailingReadStorage extends TestFlutterSecureStoragePlatform {
  FailingReadStorage(super.data);

  @override
  Future<String?> read({required String key, required Map<String, String> options}) =>
      throw PlatformException(code: 'read-failed');
}

void main() {
  late FakePathProvider paths;
  late Map<String, String> secure;
  late LocalVault vault;

  setUp(() {
    setUpStorage();
    secure = {};
    FlutterSecureStoragePlatform.instance = TestFlutterSecureStoragePlatform(secure);
    paths = installFakePathProvider();
    LocalVault.resetForTest();
    vault = LocalVault();
  });

  tearDown(() => paths.dispose());

  final data = utf8.encode('passport number X1234567');

  // On IO, XFile.name comes from the path; the bytes come from the data.
  XFile pick(String name, List<int> bytes) =>
      XFile.fromData(Uint8List.fromList(bytes), path: '/picked/$name');

  test('encrypt then decrypt round-trips', () async {
    expect(await vault.decrypt(await vault.encrypt(data)), data);
  });

  test('large payloads (background isolate) round-trip too', () async {
    final big = Uint8List.fromList(List.generate(200 * 1024, (i) => i % 251));
    expect(await vault.decrypt(await vault.encrypt(big)), big);
  });

  test('the same data encrypts differently each time and never in the clear', () async {
    final a = await vault.encrypt(data);
    final b = await vault.encrypt(data);
    expect(a, isNot(b));
    expect(a.length, data.length + 12 + 16);
    for (final sealed in [a, b]) {
      expect(latin1.decode(sealed).contains('passport'), isFalse);
    }
  });

  test('a changed byte makes decrypt throw', () async {
    final sealed = await vault.encrypt(data);
    sealed[20] ^= 0x01;
    await expectLater(vault.decrypt(sealed), throwsA(anything));
  });

  test('the key is created once, stored, and reused after a restart', () async {
    final sealed = await vault.encrypt(data);
    final stored = secure[keyName];
    expect(stored, isNotNull);
    expect(base64Decode(stored!), hasLength(32));

    LocalVault.resetForTest();
    expect(await LocalVault().decrypt(sealed), data);
    expect(secure[keyName], stored);
  });

  test('two first uses at once share one key', () async {
    final results = await Future.wait([LocalVault().encrypt(data), LocalVault().encrypt(data)]);
    LocalVault.resetForTest();
    for (final sealed in results) {
      expect(await LocalVault().decrypt(sealed), data);
    }
  });

  test('an existing key is never replaced', () async {
    final existing = base64Encode(List.generate(32, (i) => i));
    secure[keyName] = existing;
    final sealed = await vault.encrypt(data);
    expect(secure[keyName], existing);
    LocalVault.resetForTest();
    expect(await LocalVault().decrypt(sealed), data);
  });

  test('a stored key that is not base64 is a StateError and is not replaced', () async {
    secure[keyName] = 'not base64!!';
    await expectLater(vault.encrypt(data), throwsA(isA<StateError>()));
    expect(secure[keyName], 'not base64!!');
  });
  test('a stored key of the wrong length is a StateError and is not replaced', () async {
    final short = base64Encode([1, 2, 3]);
    secure[keyName] = short;
    await expectLater(vault.encrypt(data), throwsA(isA<StateError>()));
    expect(secure[keyName], short);
  });
  test('a secure-storage read error is surfaced and no new key is written', () async {
    final failing = <String, String>{};
    FlutterSecureStoragePlatform.instance = FailingReadStorage(failing);
    await expectLater(vault.encrypt(data), throwsA(isA<PlatformException>()));
    expect(failing, isEmpty);

    // Once storage works again, the next use retries instead of keeping the error.
    FlutterSecureStoragePlatform.instance = TestFlutterSecureStoragePlatform(secure);
    expect(await vault.decrypt(await vault.encrypt(data)), data);
  });

  test('encryptText has the enc1: prefix and round-trips', () async {
    final sealed = await vault.encryptText('{"title":"Visa"}');
    expect(sealed, startsWith('enc1:'));
    expect(sealed, isNot(contains('Visa')));
    expect(LocalVault.isEncryptedText(sealed), isTrue);
    expect(LocalVault.isEncryptedText('{"title":"Visa"}'), isFalse);
    expect(await vault.decryptText(sealed), '{"title":"Visa"}');
  });

  test('saveEncrypted writes only an encrypted .enc file', () async {
    final path = await vault.saveEncrypted(
      pick('a.jpg', data),
      'travel_documents',
    );
    expect(path, startsWith('${paths.documents.path}/travel_documents/'));
    expect(path, endsWith('_a.jpg.enc'));
    expect(File(path).readAsBytesSync(), isNot(data));
    expect(await vault.readDecrypted(path), data);
    expect(File('$path.tmp').existsSync(), isFalse);
  });

  test('withDecryptedCopies gives the original names and bytes', () async {
    final first = await vault.saveEncrypted(
      pick('passport.jpg', data),
      'travel_documents',
    );
    final second = await vault.saveEncrypted(
      pick('passport.jpg', [1, 2, 3]),
      'travel_documents',
    );
    final plain = File('${paths.documents.path}/legacy.png')..writeAsBytesSync([9, 9]);

    final shared = await vault.withDecryptedCopies([first, second, plain.path], (files) async {
      return [for (final f in files) (f.name, f.path, await f.readAsBytes())];
    });

    expect(shared.map((s) => s.$1), ['passport.jpg', 'passport.jpg', 'legacy.png']);
    expect(shared[0].$3, data);
    expect(shared[1].$3, [1, 2, 3]);
    expect(shared[0].$2, startsWith('${paths.temporary.path}/shared_decrypted/'));
    expect(shared[2].$2, plain.path);
  });

  test('a new share deletes the copies of earlier shares', () async {
    final path = await vault.saveEncrypted(
      pick('a.jpg', data),
      'travel_documents',
    );
    final firstCopy = await vault.withDecryptedCopies([path], (files) async => files.single.path);
    expect(File(firstCopy).existsSync(), isTrue);
    await vault.withDecryptedCopies([path], (files) async {});
    expect(File(firstCopy).existsSync(), isFalse);

    await vault.cleanUpSharedCopies();
    expect(Directory('${paths.temporary.path}/shared_decrypted').existsSync(), isFalse);
  });

  test('deleteFiles removes files and ignores missing ones', () async {
    final file = File('${paths.documents.path}/x.enc')..writeAsBytesSync([1]);
    await vault.deleteFiles([file.path, '${paths.documents.path}/missing.enc']);
    expect(file.existsSync(), isFalse);
  });

}
