import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'empty_state.dart';

/// Shown when a list fails to load, usually because the phone is offline or
/// the server is still waking up. The retry button lets the user try again
/// without leaving the screen or restarting the app.
class LoadErrorState extends StatelessWidget {
  const LoadErrorState({
    super.key,
    required this.error,
    required this.onRetry,
    this.title = "Couldn't load your trips",
  });

  final Object error;
  final VoidCallback onRetry;
  final String title;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: LucideIcons.cloudOff,
      title: title,
      message: '$error',
      action: FilledButton.icon(
        onPressed: onRetry,
        icon: const Icon(LucideIcons.refreshCw),
        label: const Text('Try again'),
      ),
    );
  }
}
