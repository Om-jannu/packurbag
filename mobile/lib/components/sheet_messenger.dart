import 'package:material_ui/material_ui.dart';
import 'global_snackbar.dart';

/// Opens a form as a modal bottom sheet that can show its own errors.
///
/// A snackbar belongs to the page's Scaffold, which sits below a modal sheet,
/// so the sheet hides it until it closes. Sheets built with this helper show
/// errors in a banner at their top edge instead, through [SheetMessenger.show].
///
/// The sheet opens on the root navigator. The tabs live inside MainScreen's
/// Scaffold, whose floating button would otherwise be drawn over a sheet
/// opened from a tab (it covered "Create trip").
Future<T?> showFormSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    builder: (sheetContext) => SheetMessenger(child: builder(sheetContext)),
  );
}

/// Shows error messages above its [child], inside a bottom sheet.
class SheetMessenger extends StatefulWidget {
  const SheetMessenger({super.key, required this.child});

  final Widget child;

  /// Shows [message] in the nearest [SheetMessenger]. Outside a sheet it falls
  /// back to the page's snackbar.
  static void show(BuildContext context, String message) {
    final scope = context.getInheritedWidgetOfExactType<_SheetMessengerScope>();
    if (scope == null) {
      GlobalSnackbar.show(context, message);
      return;
    }
    scope.message.value = message;
  }

  @override
  State<SheetMessenger> createState() => _SheetMessengerState();
}

class _SheetMessengerState extends State<SheetMessenger> {
  final _message = ValueNotifier<String?>(null);

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _SheetMessengerScope(
      message: _message,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ValueListenableBuilder<String?>(
            valueListenable: _message,
            builder: (context, message, _) {
              if (message == null) return const SizedBox.shrink();
              return Semantics(
                liveRegion: true,
                child: Container(
                  color: scheme.errorContainer,
                  padding: const EdgeInsets.fromLTRB(20, 8, 4, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          message,
                          style: TextStyle(color: scheme.onErrorContainer),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Dismiss',
                        icon: Icon(Icons.close, color: scheme.onErrorContainer),
                        onPressed: () => _message.value = null,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          Flexible(child: widget.child),
        ],
      ),
    );
  }
}

class _SheetMessengerScope extends InheritedWidget {
  const _SheetMessengerScope({required this.message, required super.child});

  final ValueNotifier<String?> message;

  @override
  bool updateShouldNotify(_SheetMessengerScope old) => false;
}
