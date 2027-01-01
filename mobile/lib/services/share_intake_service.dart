import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/auth_provider.dart';

/// A screenshot shared to the app, waiting for the main screen to open the
/// "Add expense from screenshot" screen with it. Only a file path.
class PendingSharedImage extends Notifier<String?> {
  @override
  String? build() => null;

  void request(String path) => state = path;

  /// Returns the pending path and clears it, so it is acted on once.
  String? consume() {
    final path = state;
    state = null;
    return path;
  }
}

final pendingSharedImageProvider =
    NotifierProvider<PendingSharedImage, String?>(PendingSharedImage.new);

/// Deletes the cache copy of a shared image. Replaced in tests.
final sharedImageDeleterProvider = Provider<Future<void> Function(String path)>(
  (ref) => deleteSharedImageFile,
);

/// Only files the native side copied into `cache/shared_in` are ever read or
/// deleted, whatever path a caller passes.
bool isSharedImagePath(String path) {
  if (path.isEmpty || !path.startsWith('/')) return false;
  final parts = path.split('/');
  return !parts.contains('..') && parts.length >= 2 && parts[parts.length - 2] == 'shared_in';
}

/// Whether a shared image may open the screenshot screen over [currentPath].
/// The SOS screen is never covered: a share that arrives there is discarded.
bool canOpenSharedImageOver(String currentPath) => currentPath != '/sos';

Future<void> deleteSharedImageFile(String path) async {
  if (!isSharedImagePath(path)) return;
  try {
    final file = File(path);
    if (await file.exists()) await file.delete();
  } on Object {
    // The cache is swept by the native side after a day anyway.
  }
}

/// Receives an image shared to the app (Share -> Packurbag) from MainActivity
/// and hands the copied file's path to [onPath]. On a cold start the path is
/// read once from `getInitialSharedImage`; while the app runs it arrives as a
/// `sharedImage` call.
class ShareIntakeService {
  ShareIntakeService({
    MethodChannel channel = const MethodChannel(shareChannelName),
    required this.onPath,
  }) : _channel = channel;

  static const shareChannelName = 'com.packurbag.app/share';

  final MethodChannel _channel;
  final void Function(String path) onPath;

  Future<void> start() async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'sharedImage' && call.arguments is String) {
        onPath(call.arguments as String);
      }
      return null;
    });
    try {
      final initial = await _channel.invokeMethod<String>('getInitialSharedImage');
      if (initial != null) onPath(initial);
    } on MissingPluginException {
      // Not Android (or a test without a handler): nothing to read.
    } on PlatformException catch (error) {
      if (kDebugMode) debugPrint('Shared image unavailable: ${error.code}');
    }
  }
}

/// Wires the share channel to [pendingSharedImageProvider]. Watched once from
/// the app root.
///
/// A share made while signed out (or while the session is still being
/// restored) is kept: the router sends the user to sign in and the main screen
/// opens the screen afterwards. Signing out or deleting the account discards
/// it and deletes the file.
final shareIntakeServiceProvider = Provider<ShareIntakeService>((ref) {
  void request(String path) {
    if (!isSharedImagePath(path)) return;
    final previous = ref.read(pendingSharedImageProvider);
    if (previous != null && previous != path) {
      ref.read(sharedImageDeleterProvider)(previous);
    }
    ref.read(pendingSharedImageProvider.notifier).request(path);
  }

  ref.listen(authProvider, (previous, next) {
    final signedOut = !next.isLoading && next.value == null;
    final wasSignedIn = previous?.value != null;
    if (signedOut && wasSignedIn) {
      final path = ref.read(pendingSharedImageProvider.notifier).consume();
      if (path != null) ref.read(sharedImageDeleterProvider)(path);
    }
  });
  final service = ShareIntakeService(onPath: request);
  service.start();
  return service;
});
