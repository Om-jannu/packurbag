import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/app_config.dart';
import 'update_providers.dart';

class ForcedUpdateState {
  const ForcedUpdateState({this.blocked = false, this.minVersion});

  /// True when the installed version is older than the server's minimum.
  final bool blocked;
  final String? minVersion;
}

final appConfigRepositoryProvider =
    Provider<AppConfigRepository>((ref) => AppConfigRepository());

/// The clock used for the "re-check after an hour" rule. Replaced in tests.
final forcedUpdateClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// How long a good answer is trusted before the app asks again on resume.
const forcedUpdateRecheckAfter = Duration(hours: 1);

final forcedUpdateProvider =
    NotifierProvider<ForcedUpdateController, ForcedUpdateState>(
  ForcedUpdateController.new,
);

/// Decides whether this version is below the server's minimum. It fails
/// open: an unreachable server, a bad answer or an unreadable version leaves
/// [ForcedUpdateState.blocked] false, and nothing is cached, so an offline
/// phone is never locked out. Checks once at start and again when the app
/// resumes if the last good answer is over an hour old.
class ForcedUpdateController extends Notifier<ForcedUpdateState> {
  DateTime? _lastGoodAnswer;
  bool _checking = false;

  @override
  ForcedUpdateState build() {
    final listener = AppLifecycleListener(onResume: onResumed);
    ref.onDispose(listener.dispose);
    check();
    return const ForcedUpdateState();
  }

  /// Called when the app returns to the foreground.
  Future<void> onResumed() async {
    final last = _lastGoodAnswer;
    final now = ref.read(forcedUpdateClockProvider)();
    // A clock set back counts as due.
    if (last != null && !now.isBefore(last) && now.difference(last) < forcedUpdateRecheckAfter) {
      return;
    }
    await check();
  }

  /// Never throws and never delays anything.
  Future<void> check() async {
    if (_checking) return;
    _checking = true;
    try {
      // No answer: keep the current state (fail open).
      final answer = await ref.read(appConfigRepositoryProvider).fetch();
      if (answer == null) return;
      final installed = await ref.read(installedVersionProvider.future);
      _lastGoodAnswer = ref.read(forcedUpdateClockProvider)();
      state = ForcedUpdateState(
        blocked: isBelowMinimum(installed, answer.minVersion),
        minVersion: answer.minVersion,
      );
    } catch (_) {
      // Keep the current state.
    } finally {
      _checking = false;
    }
  }
}
