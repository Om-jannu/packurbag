import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'local_vault.dart';

/// Shown when secure storage could not be read after an app update.
const secureStorageRecoveryMessage =
    'Some saved data could not be read after the update. Your documents are '
    'not deleted. Open Restore from vault backup to get them back.';

/// How long startup waits for one attempt. A check is tried twice, then a
/// hang or error counts as no loss.
const _checkTimeout = Duration(seconds: 5);

/// Asks flutter_secure_storage 11 (read-only, Android) whether the vault key
/// storage lost data written by an older version. Returns true when it did.
/// Call it once at startup, before the first read or write.
///
/// On true it also stops [LocalVault] from making a new key. A failed or
/// slow check (after one retry) returns false: it must never block the app.
/// Accepted residual risk: if the key is lost and both attempts fail, the
/// vault cannot tell and would make a new key. Token loss is only
/// logged: tokens use the default reset, so the user just logs in again and
/// no documents are affected.
Future<bool> checkSecureStorageDataLoss({
  FlutterSecureStorage tokenStorage = const FlutterSecureStorage(),
  FlutterSecureStorage vaultStorage = const FlutterSecureStorage(
    aOptions: LocalVault.androidOptions,
  ),
}) async {
  if (kIsWeb) return false;
  var lost = false;
  for (final (name, storage) in [
    ('tokens', tokenStorage),
    ('vault', vaultStorage),
  ]) {
    try {
      final status = await _check(storage, name);
      if (status == null) continue;
      if (status.hasDataLoss) {
        debugPrint('Secure storage ($name): $status');
        if (name == 'vault') {
          lost = true;
          LocalVault.markStorageUnreadable();
        }
      }
    } catch (error) {
      debugPrint('Secure storage ($name) upgrade check failed: $error');
    }
  }
  return lost;
}

Future<SecureStorageUpgradeStatus?> _check(
  FlutterSecureStorage storage,
  String name,
) async {
  for (var attempt = 1; attempt <= 2; attempt++) {
    try {
      return await storage.checkUpgradeStatus().timeout(_checkTimeout);
    } catch (error) {
      debugPrint(
        'Secure storage ($name) check attempt $attempt failed: $error',
      );
    }
  }
  return null;
}
