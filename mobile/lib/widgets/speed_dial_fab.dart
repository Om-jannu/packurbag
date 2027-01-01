import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// One labelled round button in a [SpeedDialFab] menu.
class SpeedDialAction {
  const SpeedDialAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconColor = AppTheme.teal,
    this.backgroundColor = Colors.white,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color iconColor;
  final Color backgroundColor;
}

/// A floating button that opens a menu of labelled round buttons above it,
/// over a dimmed backdrop. Tapping the backdrop or the button closes it, and
/// tapping an action closes it and then runs the action. System Back closes
/// the open menu first.
class SpeedDialFab extends StatefulWidget {
  const SpeedDialFab({super.key, required this.actions});

  final List<SpeedDialAction> actions;

  @override
  State<SpeedDialFab> createState() => _SpeedDialFabState();
}

class _SpeedDialFabState extends State<SpeedDialFab> with SingleTickerProviderStateMixin {
  final _link = LayerLink();
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  );
  OverlayEntry? _entry;
  Animation<double>? _secondary;

  bool get _isOpen => _entry != null;

  @override
  void dispose() {
    _secondary?.removeStatusListener(_onCoveredStatus);
    _entry?.remove();
    _entry = null;
    _controller.dispose();
    super.dispose();
  }

  void _open() {
    if (_isOpen) return;
    _entry = OverlayEntry(builder: _buildMenu);
    Overlay.of(context).insert(_entry!);
    _secondary = ModalRoute.of(context)?.secondaryAnimation;
    _secondary?.addStatusListener(_onCoveredStatus);
    _controller.forward();
    setState(() {});
  }

  Future<void> _close() async {
    if (!_isOpen) return;
    await _controller.reverse();
    if (!mounted) return;
    _dismissNow();
  }

  void _toggle() => _isOpen ? _close() : _open();

  /// Removes the menu at once, without the close animation.
  void _dismissNow() {
    _secondary?.removeStatusListener(_onCoveredStatus);
    _secondary = null;
    final entry = _entry;
    if (entry == null) return;
    _entry = null;
    _controller.stop();
    _controller.value = 0;
    entry.remove();
    if (mounted) setState(() {});
  }

  // Runs the action first, so SOS starts without delay. The menu is removed
  // in the same frame, so a second tap cannot reach it.
  void _pick(SpeedDialAction action) {
    if (!_isOpen) return;
    _dismissNow();
    action.onTap();
  }

  // Closes the menu when another route is pushed on top of this one.
  void _onCoveredStatus(AnimationStatus status) {
    if (status != AnimationStatus.dismissed) _dismissNow();
  }

  Widget _mainButton(BuildContext context, {required bool open}) {
    return FloatingActionButton(
      heroTag: null,
      tooltip: open ? 'Close menu' : 'Open menu',
      backgroundColor: AppTheme.accentStrong(context),
      foregroundColor: AppTheme.onAccentStrong(context),
      onPressed: _toggle,
      child: Icon(open ? LucideIcons.x : LucideIcons.plus),
    );
  }

  Widget _buildMenu(BuildContext overlayContext) {
    final labelStyle = AppTextStyles.label(
      color: AppTheme.textPrimary(overlayContext),
      weight: FontWeight.w700,
    );
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeOut.transform(_controller.value);
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                key: const Key('speedDialBackdrop'),
                behavior: HitTestBehavior.opaque,
                onTap: _close,
                child: ColoredBox(color: Colors.black.withValues(alpha: 0.6 * t)),
              ),
            ),
            CompositedTransformFollower(
              link: _link,
              showWhenUnlinked: false,
              targetAnchor: Alignment.topRight,
              followerAnchor: Alignment.bottomRight,
              child: Opacity(
                opacity: t,
                child: Padding(
                  padding: EdgeInsets.only(bottom: 12 * t),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      // The first action is at the top, the last one (SOS) is
                      // nearest the button.
                      for (final action in widget.actions)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10, right: 4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Material(
                                color: Theme.of(context).cardColor,
                                borderRadius: BorderRadius.circular(6),
                                elevation: 6,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(6),
                                  onTap: () => _pick(action),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    child: Text(action.label, style: labelStyle),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              FloatingActionButton.small(
                                heroTag: null,
                                tooltip: action.label,
                                shape: const CircleBorder(),
                                backgroundColor: action.backgroundColor,
                                onPressed: () => _pick(action),
                                child: Icon(action.icon, size: 18, color: action.iconColor),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            // The button is drawn again over the backdrop, so it stays bright
            // and can close the menu.
            CompositedTransformFollower(
              link: _link,
              showWhenUnlinked: false,
              child: _mainButton(context, open: true),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // The menu lives in an OverlayEntry, which is not a route, so the system
    // Back would otherwise skip it and leave the screen. While the menu is
    // open this PopScope blocks the pop of the enclosing route and closes the
    // menu instead; the next Back pops normally. PopScope (not WillPopScope)
    // is what Android predictive back needs.
    return PopScope(
      canPop: !_isOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: CompositedTransformTarget(
        link: _link,
        child: Visibility(
          visible: !_isOpen,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: _mainButton(context, open: false),
        ),
      ),
    );
  }
}
