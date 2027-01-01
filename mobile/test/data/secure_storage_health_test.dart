import 'dart:async';

import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/local_vault.dart';
import 'package:packurbag/data/secure_storage_health.dart';

import '../helpers/fake_api.dart';

/// Fake secure storage that reports a fixed upgrade status (or throws).
class UpgradeStatusStorage extends TestFlutterSecureStoragePlatform {
  UpgradeStatusStorage(super.data, {this.status, this.error});

  final SecureStorageUpgradeStatus? status;
  final Object? error;

  @override
  Future<SecureStorageUpgradeStatus> checkUpgradeStatus({
    required Map<String, String> options,
  }) async {
    if (error != null) throw error!;
    return status ?? SecureStorageUpgradeStatus.unsupported;
  }
}

/// Fails the first check of each storage, then reports [status].
class FlakyStorage extends TestFlutterSecureStoragePlatform {
  FlakyStorage(super.data, {required this.status});
  final SecureStorageUpgradeStatus status;
  int calls = 0;

  @override
  Future<SecureStorageUpgradeStatus> checkUpgradeStatus({
    required Map<String, String> options,
  }) async {
    final fail = calls.isEven;
    calls++;
    if (fail) throw StateError('transient');
    return status;
  }
}

class HangingStorage extends TestFlutterSecureStoragePlatform {
  HangingStorage(super.data);

  @override
  Future<SecureStorageUpgradeStatus> checkUpgradeStatus({
    required Map<String, String> options,
  }) => Completer<SecureStorageUpgradeStatus>().future;
}

const _lost = SecureStorageUpgradeStatus(
  state: SecureStorageUpgradeState.legacyDataUnreadable,
  reason: SecureStorageUpgradeReason.removedCipher,
  entryCount: 1,
);

void main() {
  setUp(() {
    setUpStorage();
    LocalVault.resetForTest();
  });

  tearDown(LocalVault.resetForTest);

  test(
    'reports no loss when storage is fine or the check is unsupported',
    () async {
      FlutterSecureStoragePlatform.instance = UpgradeStatusStorage({});
      expect(await checkSecureStorageDataLoss(), isFalse);
    },
  );

  test('a failing check does not block the app', () async {
    FlutterSecureStoragePlatform.instance = UpgradeStatusStorage(
      {},
      error: StateError('no channel'),
    );
    expect(await checkSecureStorageDataLoss(), isFalse);
  });

  test(
    'reports data loss, and the vault then refuses to make a new key',
    () async {
      final secure = <String, String>{};
      FlutterSecureStoragePlatform.instance = UpgradeStatusStorage(
        secure,
        status: _lost,
      );
      expect(await checkSecureStorageDataLoss(), isTrue);

      await expectLater(
        LocalVault().encrypt([1, 2, 3]),
        throwsA(isA<StateError>()),
      );
      expect(secure, isEmpty, reason: 'no new key may be stored');
    },
  );

  test('without a reported loss a first launch still makes the key', () async {
    final secure = <String, String>{};
    FlutterSecureStoragePlatform.instance = UpgradeStatusStorage(secure);
    await checkSecureStorageDataLoss();
    await LocalVault().encrypt([1, 2, 3]);
    expect(secure, isNotEmpty);
  });

  test(
    'after the user confirms, restore can make a key and round trip',
    () async {
      final secure = <String, String>{};
      FlutterSecureStoragePlatform.instance = UpgradeStatusStorage(
        secure,
        status: _lost,
      );
      expect(await checkSecureStorageDataLoss(), isTrue);
      expect(LocalVault.storageUnreadable, isTrue);
      await expectLater(LocalVault().encrypt([9]), throwsA(isA<StateError>()));
      LocalVault.allowNewKeyForRestore();
      final vault = LocalVault();
      final sealed = await vault.encrypt([1, 2, 3]);
      expect(secure, isNotEmpty);
      expect(await vault.decrypt(sealed), [1, 2, 3]);
    },
  );

  test('a hanging check counts as no loss', () async {
    FlutterSecureStoragePlatform.instance = HangingStorage({});
    expect(await checkSecureStorageDataLoss(), isFalse);
  }, timeout: const Timeout(Duration(seconds: 30)));

  test('a check that fails once is retried and still finds the loss', () async {
    final secure = <String, String>{};
    FlutterSecureStoragePlatform.instance = FlakyStorage(secure, status: _lost);
    expect(await checkSecureStorageDataLoss(), isTrue);
  });

  test('re-marking after a failed restore blocks a new key again', () async {
    final secure = <String, String>{};
    FlutterSecureStoragePlatform.instance = UpgradeStatusStorage(
      secure,
      status: _lost,
    );
    await checkSecureStorageDataLoss();
    LocalVault.allowNewKeyForRestore();
    LocalVault.markStorageUnreadable(); // import failed before any key write
    await expectLater(LocalVault().encrypt([1]), throwsA(isA<StateError>()));
    expect(secure, isEmpty);
    LocalVault.allowNewKeyForRestore();
    final vault = LocalVault();
    final sealed = await vault.encrypt([1]);
    LocalVault.markStorageUnreadable(); // key now stored: still readable
    expect(await vault.decrypt(sealed), [1]);
  });
}
