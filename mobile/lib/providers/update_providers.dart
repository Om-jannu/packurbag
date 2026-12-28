import 'package:device_info_plus/device_info_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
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
