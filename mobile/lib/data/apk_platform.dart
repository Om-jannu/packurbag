import 'dart:async';

import 'package:flutter/services.dart';

/// The answer of the native `verify` and `install` calls.
class PlatformCheck {
  const PlatformCheck({required this.ok, required this.code});
  final bool ok;

  /// `ok`, or why not: `not_in_cache`, `too_large`, `digest_mismatch`,
  /// `unreadable`, `wrong_package`, `not_newer`, `signature_mismatch`,
  /// `install_error`.
  final String code;
}

/// What Android's installer reported after the user's decision.
class InstallStatus {
  const InstallStatus({required this.status, required this.code});
  final int status;

  /// `success`, `cancelled`, `storage`, `blocked`, `conflict`,
  /// `incompatible`, `invalid` or `failed`.
  final String code;
  bool get isSuccess => code == 'success';
}

/// The Android side of an in-app install. Replaced in tests.
abstract class ApkInstallerPlatform {
  /// Whether the user has allowed this app to install packages.
  Future<bool> canInstall();

  /// Opens the system page for "Install unknown apps" for this app.
  Future<bool> openInstallSettings();

  /// Checks the file (location, size, SHA-256 when given, package name,
  /// newer version code, same signing certificates) without installing.
  Future<PlatformCheck> verify(String path, String? sha256);

  /// Runs the same checks again and, only if all pass, hands the file to
  /// Android's installer, which asks the user to confirm.
  Future<PlatformCheck> install(String path, String? sha256);

  /// Results of started installs (confirmed, cancelled, failed).
  Stream<InstallStatus> get statusStream;

  /// The latest result of the current install session, or null when Android
  /// has not reported one. Covers a result sent while nothing was listening.
  Future<InstallStatus?> lastStatus();
}

class MethodChannelApkInstaller implements ApkInstallerPlatform {
  MethodChannelApkInstaller({MethodChannel channel = const MethodChannel(channelName)})
      : _channel = channel {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'installStatus' && call.arguments is Map) {
        final args = call.arguments as Map;
        final code = args['code'];
        final status = args['status'];
        if (code is String && status is int) {
          _statuses.add(InstallStatus(status: status, code: code));
        }
      }
      return null;
    });
  }

  static const channelName = 'com.packurbag.app/installer';

  final MethodChannel _channel;
  final _statuses = StreamController<InstallStatus>.broadcast();

  @override
  Stream<InstallStatus> get statusStream => _statuses.stream;

  @override
  Future<InstallStatus?> lastStatus() async {
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>('lastInstallStatus');
      final code = raw?['code'];
      final status = raw?['status'];
      if (code is String && status is int) return InstallStatus(status: status, code: code);
    } on PlatformException {
      // Treated as no status.
    } on MissingPluginException {
      // Treated as no status.
    }
    return null;
  }

  Future<bool> _bool(String method) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<bool> canInstall() => _bool('canInstall');

  @override
  Future<bool> openInstallSettings() => _bool('openInstallSettings');

  @override
  Future<PlatformCheck> verify(String path, String? sha256) => _call('verify', path, sha256);

  @override
  Future<PlatformCheck> install(String path, String? sha256) => _call('install', path, sha256);

  Future<PlatformCheck> _call(String method, String path, String? sha256) async {
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        method,
        {'path': path, 'sha256': sha256},
      );
      final ok = raw?['ok'] == true;
      final code = raw?['code'];
      return PlatformCheck(ok: ok && code == 'ok', code: code is String ? code : 'unreadable');
    } on PlatformException {
      return const PlatformCheck(ok: false, code: 'unreadable');
    } on MissingPluginException {
      return const PlatformCheck(ok: false, code: 'unreadable');
    }
  }
}
