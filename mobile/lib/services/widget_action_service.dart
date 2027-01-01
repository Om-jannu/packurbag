import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/auth_provider.dart';

/// What a trip-widget button asked for.
const widgetActionAddExpense = 'add_expense';
const widgetActionLostPhone = 'lost_phone';

/// A widget request waiting for the main screen to act on it. Only one of two
/// fixed names; it opens a screen and does nothing else.
class PendingWidgetAction extends Notifier<String?> {
  @override
  String? build() => null;

  void request(String action) => state = action;

  /// Returns the pending action and clears it, so it is acted on once.
  String? consume() {
    final action = state;
    state = null;
    return action;
  }
}

final pendingWidgetActionProvider =
    NotifierProvider<PendingWidgetAction, String?>(PendingWidgetAction.new);

bool isKnownWidgetAction(Object? action) =>
    action == widgetActionAddExpense || action == widgetActionLostPhone;

/// The SOS screen is never covered by a widget request.
bool canOpenWidgetActionOver(String currentPath) => currentPath != '/sos';

/// Receives widget button presses from MainActivity and hands them to [onAction].
/// On a cold start the action is read once from `getInitialAction`; while the
/// app runs it arrives as a `widgetAction` call.
class WidgetActionService {
  WidgetActionService({
    MethodChannel channel = const MethodChannel(widgetActionChannelName),
    required this.onAction,
  }) : _channel = channel;

  static const widgetActionChannelName = 'com.packurbag.app/widget';

  final MethodChannel _channel;
  final void Function(String action) onAction;

  Future<void> start() async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'widgetAction' && isKnownWidgetAction(call.arguments)) {
        onAction(call.arguments as String);
      }
      return null;
    });
    try {
      final initial = await _channel.invokeMethod<String>('getInitialAction');
      if (isKnownWidgetAction(initial)) onAction(initial!);
    } on MissingPluginException {
      // Not Android (or a test without a handler): nothing to read.
    } on PlatformException catch (error) {
      if (kDebugMode) debugPrint('Widget action unavailable: ${error.code}');
    }
  }
}

/// Wires the widget channel to [pendingWidgetActionProvider]. Watched once
/// from the app root. A request made while signed out is dropped: acting on it
/// after a later sign-in would surprise the user. While the session is still
/// being restored at start-up the request is kept.
final widgetActionServiceProvider = Provider<WidgetActionService>((ref) {
  void request(String action) {
    final auth = ref.read(authProvider);
    if (!auth.isLoading && auth.value == null) return;
    ref.read(pendingWidgetActionProvider.notifier).request(action);
  }

  ref.listen(authProvider, (previous, next) {
    if (!next.isLoading && next.value == null) {
      ref.read(pendingWidgetActionProvider.notifier).consume();
    }
  });
  final service = WidgetActionService(onAction: request);
  service.start();
  return service;
});
