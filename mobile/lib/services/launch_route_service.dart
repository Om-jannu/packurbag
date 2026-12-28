import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/auth_provider.dart';
import '../providers/repository_providers.dart';

/// The route name the native side and the check-in alert use for the SOS screen.
const sosLaunchRoute = 'sos';

/// A launch request waiting for the main screen to act on it. It only ever
/// holds a route name: opening the SOS screen starts its own countdown, which
/// the user can cancel. Nothing here calls or texts anyone.
class PendingLaunchRoute extends Notifier<String?> {
  @override
  String? build() => null;

  void request(String route) => state = route;

  /// Returns the pending route and clears it, so it is acted on once.
  String? consume() {
    final route = state;
    state = null;
    return route;
  }
}

final pendingLaunchRouteProvider =
    NotifierProvider<PendingLaunchRoute, String?>(PendingLaunchRoute.new);

/// Receives "open SOS" from the Android Quick Settings tile and home-screen
/// widget (through MainActivity) and hands it to [onRoute].
class LaunchRouteService {
  LaunchRouteService({
    MethodChannel channel = const MethodChannel(launchChannelName),
    required this.onRoute,
  }) : _channel = channel;

  static const launchChannelName = 'com.packurbag.app/launch';

  final MethodChannel _channel;
  final void Function(String route) onRoute;

  /// Starts listening and reads the action the app was launched with.
  Future<void> start() async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'openSos') onRoute(sosLaunchRoute);
      return null;
    });
    try {
      final initial = await _channel.invokeMethod<String>('getInitialAction');
      if (initial == sosLaunchRoute) onRoute(sosLaunchRoute);
    } on MissingPluginException {
      // Not Android (or a test without a handler): nothing to read.
    } on PlatformException catch (error) {
      if (kDebugMode) debugPrint('Launch action unavailable: ${error.code}');
    }
  }
}

/// Wires the launch channel and the check-in alert to
/// [pendingLaunchRouteProvider]. Watched once from the app root.
final launchRouteServiceProvider = Provider<LaunchRouteService>((ref) {
  void request(String route) {
    // A request made while signed out is dropped: opening SOS after a later
    // sign-in would surprise the user. While the session is still being
    // restored at start-up the request is kept.
    final auth = ref.read(authProvider);
    if (!auth.isLoading && auth.value == null) return;
    ref.read(pendingLaunchRouteProvider.notifier).request(route);
  }

  ref.listen(authProvider, (previous, next) {
    if (!next.isLoading && next.value == null) {
      ref.read(pendingLaunchRouteProvider.notifier).consume();
    }
  });
  ref.read(notificationServiceProvider).onSosRequested = () => request(sosLaunchRoute);
  final service = LaunchRouteService(onRoute: request);
  service.start();
  return service;
});
