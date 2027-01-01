import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import 'apk_platform.dart';
import 'update_checker.dart';

export 'apk_platform.dart';

/// Largest APK the app will download or install.
const maxApkBytes = 150 * 1024 * 1024;

/// Most redirects followed for one download.
const maxDownloadRedirects = 5;

/// Folder inside the app's private cache that holds the download. The native
/// installer refuses any file outside it.
const updatesDirName = 'updates';

enum UpdateInstallKind {
  /// Android's confirmation was opened; the user decides there.
  started,
  needsPermission,
  cancelled,
  storage,
  network,
  blockedHost,
  tooLarge,
  digestMismatch,
  notVerified,
  installFailed,
}

class UpdateInstallResult {
  const UpdateInstallResult(this.kind, [this.code = '']);
  final UpdateInstallKind kind;

  /// The native check or installer code, for [notVerified] and [installFailed].
  final String code;

  /// A plain sentence for the user. One place, so every screen says the same.
  String get message {
    switch (kind) {
      case UpdateInstallKind.started:
        return 'Waiting for Android to ask you to confirm.';
      case UpdateInstallKind.needsPermission:
        return 'Allow Packurbag to install updates first.';
      case UpdateInstallKind.cancelled:
        return 'The update was cancelled.';
      case UpdateInstallKind.storage:
        return 'Not enough storage to download the update.';
      case UpdateInstallKind.network:
        return "Couldn't download the update. Check your connection and try again.";
      case UpdateInstallKind.blockedHost:
        return 'The download link was not trusted, so nothing was downloaded.';
      case UpdateInstallKind.tooLarge:
        return 'The update file is larger than expected, so it was not installed.';
      case UpdateInstallKind.digestMismatch:
        return "The downloaded file doesn't match what was published, so it was not installed.";
      case UpdateInstallKind.notVerified:
        return _notVerifiedMessage(code);
      case UpdateInstallKind.installFailed:
        return _installFailedMessage(code);
    }
  }
}

String _notVerifiedMessage(String code) {
  switch (code) {
    case 'signature_mismatch':
      return "This update isn't signed by Packurbag's release key, so it was not installed.";
    case 'wrong_package':
      return "This file isn't Packurbag, so it was not installed.";
    case 'not_newer':
      return 'This file is not newer than the version you have, so it was not installed.';
    case 'digest_mismatch':
      return "The downloaded file doesn't match what was published, so it was not installed.";
    case 'too_large':
      return 'The update file is larger than expected, so it was not installed.';
    default:
      return "The update file couldn't be checked, so it was not installed.";
  }
}

String _installFailedMessage(String code) {
  switch (code) {
    case 'cancelled':
      return 'The update was cancelled.';
    case 'storage':
      return 'Not enough storage to install the update.';
    case 'blocked':
      return 'Android or a security app blocked the install.';
    case 'conflict':
    case 'incompatible':
      return "Android says this update can't be installed over your version.";
    default:
      return "The update couldn't be installed. You can still use Download.";
  }
}

/// Downloads the update APK from GitHub into the app's private cache,
/// checks it and hands it to the native installer. A file is installed only
/// after both native checks (`verify`, then `install` which checks again)
/// pass; any failure, cancel or finished install deletes it.
class ApkUpdater {
  ApkUpdater({
    required Dio dio,
    required ApkInstallerPlatform platform,
    Future<Directory> Function()? cacheDir,
  })  : _dio = dio,
        _platform = platform,
        _cacheDir = cacheDir ?? getApplicationCacheDirectory;

  final Dio _dio;
  final ApkInstallerPlatform _platform;
  final Future<Directory> Function() _cacheDir;

  ApkInstallerPlatform get platform => _platform;

  Future<Directory> _updatesDir() async {
    final dir = Directory('${(await _cacheDir()).path}/$updatesDirName');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Deletes everything in the updates folder (files left by a killed app).
  Future<void> sweep() async {
    try {
      final dir = Directory('${(await _cacheDir()).path}/$updatesDirName');
      if (await dir.exists()) await dir.delete(recursive: true);
    } on Object {
      // Nothing useful to do; the next attempt sweeps again.
    }
  }

  /// Opens the "Install unknown apps" page for this app.
  Future<bool> openInstallSettings() => _platform.openInstallSettings();

  /// Removes the downloaded file after the installer has reported back.
  Future<void> cleanUp() => sweep();

  Future<UpdateInstallResult> install(
    UpdateOffer offer, {
    void Function(double fraction)? onProgress,
    void Function()? onVerifying,
    CancelToken? cancelToken,
  }) async {
    final asset = offer.apkAsset;
    if (asset == null || !isAllowedDownloadUrl(asset.url)) {
      return const UpdateInstallResult(UpdateInstallKind.blockedHost);
    }
    final size = asset.size;
    if (size == null || size > maxApkBytes) {
      return const UpdateInstallResult(UpdateInstallKind.tooLarge);
    }
    // Fail closed: no usable digest means no download.
    if (asset.sha256Invalid || asset.sha256 == null) {
      return const UpdateInstallResult(UpdateInstallKind.digestMismatch);
    }
    if (parseVersion(offer.release.version) == null) {
      return const UpdateInstallResult(UpdateInstallKind.notVerified, 'unreadable');
    }
    if (!await _platform.canInstall()) {
      return const UpdateInstallResult(UpdateInstallKind.needsPermission);
    }

    await sweep();
    File? part;
    try {
      final dir = await _updatesDir();
      final version = parseVersion(offer.release.version)!.join('.');
      part = File('${dir.path}/packurbag-$version.apk.part');
      final failure = await _download(asset.url, size, part, onProgress, cancelToken);
      if (failure != null) {
        await sweep();
        return failure;
      }
      final apk = await part.rename('${dir.path}/packurbag-$version.apk');
      onVerifying?.call();
      final check = await _platform.verify(apk.path, asset.sha256);
      if (!check.ok) {
        await sweep();
        return _fromCheck(check.code);
      }
      final started = await _platform.install(apk.path, asset.sha256);
      if (!started.ok) {
        await sweep();
        return _fromCheck(started.code, installStep: true);
      }
      return const UpdateInstallResult(UpdateInstallKind.started);
    } on FileSystemException {
      await sweep();
      return const UpdateInstallResult(UpdateInstallKind.storage);
    } on Object {
      await sweep();
      return const UpdateInstallResult(UpdateInstallKind.network);
    }
  }

  UpdateInstallResult _fromCheck(String code, {bool installStep = false}) {
    if (code == 'digest_mismatch') {
      return const UpdateInstallResult(UpdateInstallKind.digestMismatch);
    }
    if (code == 'install_error') {
      return const UpdateInstallResult(UpdateInstallKind.installFailed, 'failed');
    }
    return UpdateInstallResult(UpdateInstallKind.notVerified, code);
  }

  /// Downloads [url] to [target]. Returns null on success, else the failure.
  /// Redirects are followed by hand, at most [maxDownloadRedirects], and each
  /// target must pass [isAllowedDownloadUrl].
  Future<UpdateInstallResult?> _download(
    String url,
    int size,
    File target,
    void Function(double fraction)? onProgress,
    CancelToken? cancelToken,
  ) async {
    var current = Uri.parse(url);
    Response<ResponseBody>? response;
    try {
      for (var hop = 0; hop <= maxDownloadRedirects; hop++) {
        if (!isAllowedDownloadUrl(current.toString())) {
          return const UpdateInstallResult(UpdateInstallKind.blockedHost);
        }
        response = await _dio.getUri<ResponseBody>(
          current,
          cancelToken: cancelToken,
          options: Options(
            responseType: ResponseType.stream,
            followRedirects: false,
            validateStatus: (status) => status != null && status >= 200 && status < 400,
            headers: {'Accept': 'application/octet-stream'},
          ),
        );
        final status = response.statusCode ?? 0;
        if (status >= 300) {
          final location = response.headers.value('location');
          // The redirect body is not needed.
          unawaited(response.data?.stream.listen(null).cancel());
          if (location == null || hop == maxDownloadRedirects) {
            return const UpdateInstallResult(UpdateInstallKind.blockedHost);
          }
          final next = current.resolve(location);
          if (!isAllowedDownloadUrl(next.toString())) {
            return const UpdateInstallResult(UpdateInstallKind.blockedHost);
          }
          current = next;
          response = null;
          continue;
        }
        break;
      }
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) {
        return const UpdateInstallResult(UpdateInstallKind.cancelled);
      }
      return const UpdateInstallResult(UpdateInstallKind.network);
    }
    final body = response?.data;
    if (body == null) return const UpdateInstallResult(UpdateInstallKind.network);

    final declared = int.tryParse(response!.headers.value(Headers.contentLengthHeader) ?? '');
    if (declared != null && declared > size) {
      return const UpdateInstallResult(UpdateInstallKind.tooLarge);
    }

    final sink = target.openWrite();
    var received = 0;
    try {
      await for (final chunk in body.stream) {
        if (cancelToken?.isCancelled ?? false) {
          return const UpdateInstallResult(UpdateInstallKind.cancelled);
        }
        received += chunk.length;
        if (received > size || received > maxApkBytes) {
          return const UpdateInstallResult(UpdateInstallKind.tooLarge);
        }
        sink.add(chunk);
        onProgress?.call(received / size);
      }
      await sink.flush();
    } on DioException catch (e) {
      return CancelToken.isCancel(e)
          ? const UpdateInstallResult(UpdateInstallKind.cancelled)
          : const UpdateInstallResult(UpdateInstallKind.network);
    } finally {
      try {
        await sink.close();
      } on Object {
        // Reported by the write above if it mattered.
      }
    }
    if (cancelToken?.isCancelled ?? false) {
      return const UpdateInstallResult(UpdateInstallKind.cancelled);
    }
    if (received != size) return const UpdateInstallResult(UpdateInstallKind.network);
    return null;
  }
}
