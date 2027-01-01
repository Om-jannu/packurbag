import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Back button + title bar used by pushed screens (same look as the
/// traveler chat screen's header).
class SubScreenHeader extends StatelessWidget {
  const SubScreenHeader({super.key, required this.title, this.actions = const []});

  final String title;

  /// Buttons at the right end of the bar.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 8, 16, 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppTheme.borderMuted(context))),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            // maybePop (not go_router's context.pop) so a PopScope on the
            // screen can still stop the back press, e.g. the recovery codes
            // screen asking "Saved your codes?" before they're gone.
            onPressed: () => Navigator.maybePop(context),
            icon: Icon(LucideIcons.arrowLeft, color: AppTheme.textPrimary(context)),
          ),
          Expanded(
            child: Text(
              title,
              style: AppTextStyles.appBarTitle(color: AppTheme.textPrimary(context)),
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

/// The app's main filled button (same style as Sign In), with a spinner
/// while [busy].
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({super.key, required this.label, required this.onPressed, this.busy = false});

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: AppTheme.accentStrong(context),
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusLg)),
      ),
      onPressed: busy ? null : onPressed,
      child: busy
          ? SizedBox(
              height: 20,
              width: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.onAccentStrong(context)),
            )
          : Text(label, style: AppTextStyles.bodyBold(color: AppTheme.onAccentStrong(context))),
    );
  }
}
