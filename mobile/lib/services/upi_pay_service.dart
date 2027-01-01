import 'package:url_launcher/url_launcher.dart';

/// What happened when a `upi://pay` link was handed to the phone. [opened]
/// only means a UPI app was started. It says nothing about whether a payment
/// was made, and must never be treated as proof of one.
enum UpiLaunch { opened, noApp, failed }

typedef UpiLauncher = Future<bool> Function(Uri uri);

Future<bool> _launchExternal(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalNonBrowserApplication);

/// Opens the user's own UPI app (Android `ACTION_VIEW` on the link). The user
/// checks the payee and amount and enters their own PIN there. Packurbag never
/// sends a collect request and never learns the outcome.
class UpiPayService {
  const UpiPayService({UpiLauncher launcher = _launchExternal})
    : _launcher = launcher;

  final UpiLauncher _launcher;

  Future<UpiLaunch> launch(String link) async {
    final uri = Uri.tryParse(link);
    if (uri == null || uri.scheme != 'upi') return UpiLaunch.failed;
    try {
      return await _launcher(uri) ? UpiLaunch.opened : UpiLaunch.noApp;
    } on Object {
      return UpiLaunch.failed;
    }
  }
}
