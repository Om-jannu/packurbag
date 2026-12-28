import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/emergency_card.dart';
import '../local_vault.dart';

String emergencyCardKey(String userId) => 'emergencyCard_$userId';

/// The emergency card lives on this phone only. It is one string in
/// SharedPreferences, encrypted with [LocalVault] (AES-GCM, Keystore-backed
/// key) because it holds medical details, and it is excluded from Android
/// backups like the rest of the vault. Nothing is sent to a server.
class EmergencyCardRepository {
  EmergencyCardRepository(this._vault);

  final LocalVault _vault;

  /// The saved card, or null when there is none or it cannot be read (see
  /// [hasStoredData] to tell the two apart). An unavailable Keystore key is
  /// rethrown, not treated as "no card", so a temporary failure never leads
  /// to the card being replaced.
  Future<EmergencyCard?> load(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(emergencyCardKey(userId));
    if (raw == null) return null;
    try {
      if (!LocalVault.isEncryptedText(raw)) return null;
      return EmergencyCard.fromJson(jsonDecode(await _vault.decryptText(raw)));
    } on Object catch (error) {
      if (LocalVault.isUndecryptable(error)) return null;
      rethrow;
    }
  }

  Future<bool> hasStoredData(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey(emergencyCardKey(userId));
  }

  Future<void> save(String userId, EmergencyCard card) async {
    final sealed = await _vault.encryptText(jsonEncode(card.toJson()));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(emergencyCardKey(userId), sealed);
  }

  Future<void> delete(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(emergencyCardKey(userId));
  }
}
