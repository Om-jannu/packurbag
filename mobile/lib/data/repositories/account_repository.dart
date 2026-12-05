import '../api_client.dart';
import '../app_exception.dart';
import '../token_storage.dart';

class RecoveryCodesStatus {
  const RecoveryCodesStatus({required this.remaining, required this.total, this.generatedAt});

  final int remaining;
  final int total;
  final DateTime? generatedAt;

  bool get isSetUp => generatedAt != null;
  bool get isRunningLow => isSetUp && remaining <= 2;
}

/// Password and account-recovery calls. See server/src/routes/account.routes.ts
/// and the /reset-password route in auth.routes.ts.
class AccountRepository {
  AccountRepository(this._client);
  final ApiClient _client;

  Future<RecoveryCodesStatus> fetchRecoveryCodesStatus() async {
    final response = await _client.get('/account/recovery-codes');
    final data = response['data'];
    if (response['success'] != true || data is! Map<String, dynamic>) {
      throw AppException(response['message'] as String? ?? 'Couldn\'t load recovery codes');
    }
    final generatedAt = data['generatedAt'] as String?;
    return RecoveryCodesStatus(
      remaining: (data['remaining'] as num?)?.toInt() ?? 0,
      total: (data['total'] as num?)?.toInt() ?? 8,
      generatedAt: generatedAt == null ? null : DateTime.tryParse(generatedAt),
    );
  }

  /// Creates a new set of codes, replacing any old ones. The server only
  /// returns the plain codes this once.
  Future<List<String>> generateRecoveryCodes({required String password}) async {
    final response = await _client.post('/account/recovery-codes', data: {'password': password});
    final codes = (response['data'] as Map<String, dynamic>?)?['codes'];
    if (response['success'] != true || codes is! List) {
      throw AppException(response['message'] as String? ?? 'Couldn\'t create recovery codes');
    }
    return codes.cast<String>();
  }

  /// Other devices are logged out; this one gets a new session.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final response = await _client.post('/account/change-password', data: {
      'currentPassword': currentPassword,
      'newPassword': newPassword,
    });
    final accessToken = response['accessToken'];
    final refreshToken = response['refreshToken'];
    if (response['success'] != true || accessToken is! String || refreshToken is! String) {
      throw AppException(response['message'] as String? ?? 'Couldn\'t change your password');
    }
    await TokenStorage.instance.saveTokens(accessToken: accessToken, refreshToken: refreshToken);
  }

  /// Permanently deletes the account on the server: trips, messages,
  /// recovery codes and every session. Local data is cleared separately
  /// (see AuthNotifier.deleteAccount).
  Future<void> deleteAccount({required String password}) async {
    final response = await _client.delete('/account', data: {'password': password});
    if (response['success'] != true) {
      throw AppException(response['message'] as String? ?? 'Couldn\'t delete your account');
    }
  }

  /// Returns how many recovery codes are left after this one is used up.
  Future<int> resetPassword({
    required String userEmail,
    required String recoveryCode,
    required String newPassword,
  }) async {
    final response = await _client.post('/reset-password', data: {
      'userEmail': userEmail,
      'recoveryCode': recoveryCode,
      'newPassword': newPassword,
    });
    if (response['success'] != true) {
      throw AppException(response['message'] as String? ?? 'Couldn\'t reset your password');
    }
    return (response['recoveryCodesRemaining'] as num?)?.toInt() ?? 0;
  }
}
