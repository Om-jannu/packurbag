import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/ai_chat_storage.dart';
import '../data/token_storage.dart';
import '../models/user.dart';
import 'account_providers.dart';
import '../services/trip_widget_service.dart';
import 'budget_alert_provider.dart';
import 'repository_providers.dart';

const _sessionPrefsKey = 'session_user';

final authProvider = AsyncNotifierProvider<AuthNotifier, User?>(
  AuthNotifier.new,
);

/// Holds the signed-in [User] (or null when logged out), persisted to
/// SharedPreferences so the splash screen can restore a session on launch.
/// The actual credentials backing that session (access/refresh tokens) live
/// separately in [TokenStorage] — a cached profile with no refresh token is
/// treated as logged out, since there's no way to authenticate requests.
class AuthNotifier extends AsyncNotifier<User?> {
  @override
  Future<User?> build() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_sessionPrefsKey);
    if (raw == null) return null;

    final refreshToken = await TokenStorage.instance.refreshToken;
    if (refreshToken == null) {
      await prefs.remove(_sessionPrefsKey);
      return null;
    }
    return User.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> login({
    required String userEmail,
    required String password,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final user = await ref
          .read(authRepositoryProvider)
          .login(userEmail: userEmail, password: password);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_sessionPrefsKey, jsonEncode(user.toJson()));
      return user;
    });
  }

  /// Registers a new account. Does not sign the user in — matches the
  /// original flow where registering returns you to the login screen.
  Future<void> register({
    required String username,
    required String userEmail,
    required String password,
  }) {
    return ref.read(authRepositoryProvider).register(
          username: username,
          userEmail: userEmail,
          password: password,
        );
  }

  /// Signs out on the server and on this phone. AI chats, documents,
  /// receipt photos and the saved copy of the trips stay on the phone under
  /// this account's id, so they come back on the next sign-in and the next
  /// account to sign in can't see them.
  Future<void> logout() async {
    final refreshToken = await TokenStorage.instance.refreshToken;
    await ref.read(authRepositoryProvider).logout(refreshToken);
    await _cancelCheckInQuietly();
    await _clearWidgetQuietly();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionPrefsKey);
    state = const AsyncData(null);
  }

  /// The home-screen widget shows a trip title, so it is cleared when the
  /// account signs out (it then reads "Open Packurbag").
  Future<void> _clearWidgetQuietly() async {
    try {
      await ref.read(tripWidgetServiceProvider).clear();
    } catch (_) {}
  }

  /// The check-in timer is device-level, so it must not outlive the account
  /// that started it (the next user would get a stray SOS alert).
  Future<void> _cancelCheckInQuietly() async {
    try {
      await ref.read(notificationServiceProvider).cancelCheckIn();
    } catch (_) {}
  }

  /// Deletes the account on the server, then everything this account left
  /// on the device: travel documents, receipt photos, the saved copy of the
  /// trips, AI chat history, the session and tokens. Throws (and changes nothing locally) if the server refuses,
  /// e.g. a wrong password. Emergency SOS contacts are a device setting,
  /// not account data, so they stay.
  Future<void> deleteAccount({required String password}) async {
    final user = state.value;
    await ref.read(accountRepositoryProvider).deleteAccount(password: password);
    if (user != null) {
      // Each step on its own: the account is already gone on the server, so
      // one failing cleanup must neither skip the others nor keep the user
      // stuck signed in to a deleted account.
      final cleanups = <Future<void> Function()>[
        () => ref.read(documentsRepositoryProvider).deleteAllForUser(userId: user.id),
        () => ref.read(notificationServiceProvider).cancelAllDocumentReminders(),
        () => ref.read(expenseReceiptsRepositoryProvider).deleteAllForUser(userId: user.id),
        () => ref.read(tripsCacheRepositoryProvider).deleteForUser(userId: user.id),
        () => deleteAiChatHistory(user.id),
        () => ref.read(notificationServiceProvider).cancelCheckIn(),
        () => ref.read(emergencyCardRepositoryProvider).delete(user.id),
        () => ref.read(entryChecklistRepositoryProvider).deleteAllForUser(userId: user.id),
        () => ref.read(splitRepositoryProvider).deleteAllForUser(userId: user.id),
        () => ref.read(budgetAlertStoreProvider).deleteAllForUser(userId: user.id),
        () => ref.read(notificationServiceProvider).cancelAllBudgetAlerts(),
        () => ref.read(splitRequestSeenStoreProvider).deleteAllForUser(user.id),
        () => ref.read(notificationServiceProvider).cancelAllSplitRequestNotices(),
        () => ref.read(leaveChecklistRepositoryProvider).deleteAllForUser(userId: user.id),
        () => ref.read(tripZoneRepositoryProvider).deleteAllForUser(userId: user.id),
        () => ref.read(lostPhoneCardRepositoryProvider).delete(user.id),
        () async {
          final prefs = await SharedPreferences.getInstance();
          await prefs.remove(recoveryPromptShownKey(user.id));
        },
      ];
      for (final cleanup in cleanups) {
        try {
          await cleanup();
        } catch (_) {
          // Best effort, see above.
        }
      }
    }
    await clearSessionLocally();
  }

  /// Called when a background request discovers the refresh token itself is
  /// dead (expired, revoked, or reused) — clears local session state
  /// without another round-trip, since there's nothing valid left to revoke.
  Future<void> clearSessionLocally() async {
    await _clearWidgetQuietly();
    await TokenStorage.instance.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionPrefsKey);
    state = const AsyncData(null);
  }

  /// Mirrors the discoverability flag locally after toggling it via
  /// [DiscoveryRepository], so the rest of the UI stays in sync without
  /// re-fetching the whole session.
  Future<void> setDiscoverableLocally(bool isDiscoverable) async {
    final current = state.value;
    if (current == null) return;
    final updated = current.copyWith(isDiscoverable: isDiscoverable);
    state = AsyncData(updated);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionPrefsKey, jsonEncode(updated.toJson()));
  }
}
