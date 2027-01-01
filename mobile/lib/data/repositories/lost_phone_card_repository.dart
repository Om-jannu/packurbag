import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../models/lost_phone_card.dart';
import '../local_vault.dart';

String lostPhoneCardKey(String userId) => 'lostPhoneCard_$userId';

/// The lost-phone card lives on this phone only. It is one string in
/// SharedPreferences, encrypted with [LocalVault] like the emergency card,
/// because it holds contact details. Nothing is sent to a server.
class LostPhoneCardRepository {
  LostPhoneCardRepository(this._vault);

  final LocalVault _vault;

  /// The saved card, or null when there is none or it cannot be read (see
  /// [hasStoredData] to tell the two apart). An unavailable Keystore key is
  /// rethrown, not treated as "no card", so a temporary failure never leads
  /// to the card being replaced.
  Future<LostPhoneCard?> load(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(lostPhoneCardKey(userId));
    if (raw == null) return null;
    try {
      if (!LocalVault.isEncryptedText(raw)) return null;
      return LostPhoneCard.fromJson(jsonDecode(await _vault.decryptText(raw)));
    } on Object catch (error) {
      if (LocalVault.isUndecryptable(error)) return null;
      rethrow;
    }
  }

  Future<bool> hasStoredData(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey(lostPhoneCardKey(userId));
  }

  Future<void> save(String userId, LostPhoneCard card) async {
    final sealed = await _vault.encryptText(jsonEncode(card.toJson()));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(lostPhoneCardKey(userId), sealed);
  }

  Future<void> delete(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(lostPhoneCardKey(userId));
  }
}
