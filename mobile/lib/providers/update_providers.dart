import 'dart:async';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../data/apk_updater.dart';
import '../data/update_checker.dart';

/// The installed app's version, e.g. `1.4.0` (without the build number).
final installedVersionProvider = FutureProvider<String>((ref) async {
  return (await PackageInfo.fromPlatform()).version;
});

/// The phone's CPU types, best first. Empty when they cannot be read.
final supportedAbisProvider = FutureProvider<List<String>>((ref) async {
  try {
    return (await DeviceInfoPlugin().androidInfo).supportedAbis;
  } catch (_) {
    return const <String>[];
  }
});

/// Separate from the app's own [ApiClient]: this one talks to GitHub, carries
/// no tokens and gives up quickly.
final updateDioProvider = Provider<Dio>((ref) {
  return Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 6),
    sendTimeout: const Duration(seconds: 6),
    receiveTimeout: const Duration(seconds: 8),
    headers: {
      'Accept': 'application/vnd.github+json',
      'User-Agent': 'Packurbag-Android-update-check',
    },
  ));
});

/// Opens [uri] in the browser or download manager. Replaced in tests.
final urlOpenerProvider = Provider<Future<bool> Function(Uri uri)>((ref) {
  return (uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
});

final updateCheckerProvider = Provider<UpdateChecker>((ref) {
  return UpdateChecker(
    dio: ref.watch(updateDioProvider),
    installedVersion: () => ref.read(installedVersionProvider.future),
    supportedAbis: () => ref.read(supportedAbisProvider.future),
  );
});

final updateControllerProvider =
    NotifierProvider<UpdateController, UpdateOffer?>(UpdateController.new);

/// The update the banner is showing, or null for none.
class UpdateController extends Notifier<UpdateOffer?> {
  @override
  UpdateOffer? build() => null;

  /// Fire-and-forget check for app start. Failures leave the banner hidden.
  Future<void> checkOnLaunch() async {
    final offer = await ref.read(updateCheckerProvider).checkIfDue();
    if (offer != null) state = offer;
  }

  /// The Profile "Check for updates" row.
  Future<UpdateResult> checkNow() => ref.read(updateCheckerProvider).checkNow();

  /// "Later": hide the banner. The next daily check can show it again.
  void later() => state = null;

  Future<void> skip(UpdateOffer offer) async {
    state = null;
    await ref.read(updateCheckerProvider).skipVersion(offer.release.version);
  }

  /// Opens the offer's download link. False when nothing could open it.
  Future<bool> download(UpdateOffer offer) async {
    final uri = Uri.tryParse(offer.downloadUrl);
    if (uri == null || !isAllowedDownloadUrl(offer.downloadUrl)) return false;
    try {
      return await ref.read(urlOpenerProvider)(uri);
    } catch (_) {
      return false;
    }
  }
}

final apkInstallerPlatformProvider =
    Provider<ApkInstallerPlatform>((ref) => MethodChannelApkInstaller());

final apkUpdaterProvider = Provider<ApkUpdater>((ref) {
  return ApkUpdater(
    dio: ref.watch(updateDioProvider),
    platform: ref.watch(apkInstallerPlatformProvider),
  );
});

enum ApkInstallPhase { idle, downloading, verifying, needsPermission, installing, failed, done }

class ApkInstallState {
  const ApkInstallState({this.phase = ApkInstallPhase.idle, this.progress = 0, this.message});
  final ApkInstallPhase phase;

  /// 0 to 1 while downloading.
  final double progress;

  /// A plain sentence for [ApkInstallPhase.failed].
  final String? message;

  bool get busy =>
      phase == ApkInstallPhase.downloading ||
      phase == ApkInstallPhase.verifying ||
      phase == ApkInstallPhase.installing;
}

final apkInstallControllerProvider =
    NotifierProvider<ApkInstallController, ApkInstallState>(ApkInstallController.new);

/// Runs one in-app install at a time: download, check, hand to Android.
class ApkInstallController extends Notifier<ApkInstallState> {
  /// How long to wait for Android's result before offering a retry.
  static Duration waitTimeout = const Duration(seconds: 90);

  /// After the app returns to the foreground, how long a result may still be
  /// on its way before Install is offered again.
  static Duration resumeGrace = const Duration(seconds: 2);

  static const _noResultMessage =
      'Android did not report a result. If the install screen is open, finish it there, or try again.';

  CancelToken? _cancel;
  StreamSubscription<InstallStatus>? _statusSub;
  Timer? _timeout;

  /// True from the moment Android took the file until a result, a timeout or
  /// a new start. A result is only accepted while it is true.
  bool _awaiting = false;

  /// A result that arrived while the file was still being handed over.
  InstallStatus? _early;

  @override
  ApkInstallState build() {
    final watcher = _ResumeWatcher(() => unawaited(onResumed()));
    WidgetsBinding.instance.addObserver(watcher);
    ref.onDispose(() {
      WidgetsBinding.instance.removeObserver(watcher);
      _timeout?.cancel();
      _statusSub?.cancel();
      _cancel?.cancel();
    });
    return const ApkInstallState();
  }

  Future<void> start(UpdateOffer offer) async {
    if (state.busy) return;
    final updater = ref.read(apkUpdaterProvider);
    final token = _cancel = CancelToken();
    // Listen before anything can make Android send a result.
    _awaiting = false;
    _early = null;
    _timeout?.cancel();
    _listen(updater);
    state = const ApkInstallState(phase: ApkInstallPhase.downloading);
    final result = await updater.install(
      offer,
      cancelToken: token,
      onProgress: (fraction) {
        if (state.phase == ApkInstallPhase.downloading) {
          state = ApkInstallState(phase: ApkInstallPhase.downloading, progress: fraction.clamp(0.0, 1.0));
        }
      },
      onVerifying: () => state = const ApkInstallState(phase: ApkInstallPhase.verifying),
    );
    _cancel = null;
    switch (result.kind) {
      case UpdateInstallKind.started:
        _awaiting = true;
        state = const ApkInstallState(phase: ApkInstallPhase.installing);
        _timeout = Timer(waitTimeout, () => unawaited(_giveUpWaiting(updater)));
        final early = _early;
        _early = null;
        if (early != null) {
          await _finish(updater, early);
        } else {
          // A result may have been sent before this side was listening.
          await _checkLast(updater);
        }
      case UpdateInstallKind.needsPermission:
        _stopListening();
        state = const ApkInstallState(phase: ApkInstallPhase.needsPermission);
      case UpdateInstallKind.cancelled:
        _stopListening();
        state = const ApkInstallState();
      default:
        _stopListening();
        state = ApkInstallState(phase: ApkInstallPhase.failed, message: result.message);
    }
  }

  void _listen(ApkUpdater updater) {
    _statusSub?.cancel();
    _statusSub = updater.platform.statusStream.listen((status) {
      if (_awaiting) {
        unawaited(_finish(updater, status));
      } else if (state.busy) {
        _early = status;
      }
    });
  }

  void _stopListening() {
    _awaiting = false;
    _early = null;
    _timeout?.cancel();
    _statusSub?.cancel();
    _statusSub = null;
  }

  Future<void> _checkLast(ApkUpdater updater) async {
    final last = await updater.platform.lastStatus();
    if (last != null && _awaiting) await _finish(updater, last);
  }

  Future<void> _finish(ApkUpdater updater, InstallStatus status) async {
    if (!_awaiting) return;
    _stopListening();
    await updater.cleanUp();
    if (status.isSuccess) {
      state = const ApkInstallState(phase: ApkInstallPhase.done);
    } else if (status.code == 'cancelled') {
      state = const ApkInstallState();
    } else {
      state = ApkInstallState(
        phase: ApkInstallPhase.failed,
        message: UpdateInstallResult(UpdateInstallKind.installFailed, status.code).message,
      );
    }
  }

  /// No result in time: ask Android once more, then offer Install again. The
  /// listener stays on, so a late result is still shown.
  Future<void> _giveUpWaiting(ApkUpdater updater) async {
    if (!_awaiting) return;
    await _checkLast(updater);
    if (!_awaiting) return;
    _timeout?.cancel();
    await updater.cleanUp();
    if (state.phase == ApkInstallPhase.installing) {
      state = const ApkInstallState(phase: ApkInstallPhase.failed, message: _noResultMessage);
    }
  }

  /// The app is in the foreground again. While still waiting, ask Android for
  /// the result; if there is none after a short grace, offer Install again.
  Future<void> onResumed() async {
    if (!_awaiting || state.phase != ApkInstallPhase.installing) return;
    final updater = ref.read(apkUpdaterProvider);
    await _checkLast(updater);
    if (!_awaiting) return;
    await Future<void>.delayed(resumeGrace);
    if (!_awaiting || state.phase != ApkInstallPhase.installing) return;
    await _checkLast(updater);
    if (!_awaiting || state.phase != ApkInstallPhase.installing) return;
    await _giveUpWaiting(updater);
  }

  /// Stops a download in progress and deletes the partial file.
  void cancel() {
    _cancel?.cancel();
  }

  /// Opens the system page where the user allows installs from this app.
  Future<void> openInstallSettings() async {
    await ref.read(apkUpdaterProvider).openInstallSettings();
    state = const ApkInstallState();
  }

  /// Hides a shown error or permission prompt.
  void reset() {
    if (!state.busy) state = const ApkInstallState();
  }
}

class _ResumeWatcher with WidgetsBindingObserver {
  _ResumeWatcher(this._onResumed);
  final void Function() _onResumed;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _onResumed();
  }
}

/// Deletes update files left in the cache by a killed app. Watched once from
/// the app root; runs at start.
final updateCacheSweepProvider = Provider<void>((ref) {
  unawaited(ref.read(apkUpdaterProvider).sweep());
});
