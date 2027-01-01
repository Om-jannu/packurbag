import 'package:material_ui/material_ui.dart';

/// How long a snackbar with an action stays up.
const actionSnackBarDuration = Duration(seconds: 6);

/// Shows [message] with one action. Flutter keeps a snackbar that has an action
/// on screen until someone taps it (`persist` defaults to true), so the
/// packing list's "Undo" style bars stayed for 20 minutes and hid later ones.
/// This one times out after [actionSnackBarDuration], can be swiped away, and
/// replaces any snackbar that is showing or waiting instead of queueing behind it.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showActionSnackBar(
  ScaffoldMessengerState messenger, {
  required String message,
  required String actionLabel,
  required VoidCallback onAction,
  Duration duration = actionSnackBarDuration,
}) {
  messenger.clearSnackBars();
  return messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      duration: duration,
      persist: false,
      dismissDirection: DismissDirection.horizontal,
      action: SnackBarAction(label: actionLabel, onPressed: onAction),
    ),
  );
}
