import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/account_repository.dart';
import 'auth_provider.dart';
import 'repository_providers.dart';

/// SharedPreferences key recording that the one-time "set up recovery
/// codes" prompt (MainScreen) was shown to [userId] on this device.
String recoveryPromptShownKey(String userId) => 'recovery_prompt_shown_$userId';

/// Recovery code status for the signed-in user. Invalidate it after
/// generating new codes. Re-fetched when the signed-in user changes.
final recoveryCodesStatusProvider = FutureProvider<RecoveryCodesStatus?>((ref) async {
  final userId = ref.watch(authProvider.select((auth) => auth.value?.id));
  if (userId == null) return null;
  return ref.watch(accountRepositoryProvider).fetchRecoveryCodesStatus();
});
