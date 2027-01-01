import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_speed_dial/flutter_speed_dial.dart';
import 'package:go_router/go_router.dart';
import 'package:quick_actions/quick_actions.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/account_providers.dart';
import '../providers/auth_provider.dart';
import '../providers/documents_providers.dart';
import '../providers/repository_providers.dart';
import '../providers/split_request_providers.dart';
import '../providers/update_providers.dart';
import '../router.dart';
import '../services/launch_route_service.dart';
import '../services/share_intake_service.dart';
import '../services/trip_widget_service.dart';
import '../services/widget_action_service.dart';
import '../utils/trip_pick.dart';
import '../widgets/expense_form_sheet.dart';
import '../providers/trip_providers.dart';
import '../theme/app_theme.dart';
import '../utils/sos_navigation.dart';
import '../widgets/server_waking_banner.dart';
import '../widgets/trip_form_sheet.dart';
import '../widgets/update_banner.dart';

class MainScreen extends ConsumerStatefulWidget {
  const MainScreen({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends ConsumerState<MainScreen> with WidgetsBindingObserver {
  final quickActions = const QuickActions();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    quickActions.setShortcutItems([
      const ShortcutItem(
        type: 'new_trip',
        localizedTitle: 'New Trip',
        icon: 'new_trip',
      ),
      const ShortcutItem(
        type: 'translator',
        localizedTitle: 'Translator',
        icon: 'translator',
      ),
      const ShortcutItem(
        type: 'currency_converter',
        localizedTitle: 'Currency Converter',
        icon: 'currency_converter',
      ),
    ]);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybePromptRecoverySetup();
      _refreshReminders();
      _startNotificationHandling();
      _openPendingLaunchRoute();
      _openPendingSharedImage();
      _openPendingWidgetAction();
      // Once a day at most, after the first frame; nothing waits on it.
      unawaited(ref.read(updateControllerProvider.notifier).checkOnLaunch());
      // One light look for payment requests (at most every 10 minutes). It
      // only runs while the app is open, so it can only notify then.
      unawaited(ref.read(splitRequestRefreshProvider.notifier).refresh());
    });
    quickActions.initialize((type) {
      switch (type) {
        case 'new_trip':
          _openNewTrip();
        case 'currency_converter':
          context.push('/currency-converter');
        case 'translator':
          context.go('/translate');
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkMissedCheckIn();
      unawaited(ref.read(splitRequestRefreshProvider.notifier).refresh());
    }
  }

  /// Starts the notification plugin so taps on the check-in alert are
  /// handled, then looks at the notification that launched the app and at a
  /// check-in that ran out while the app was closed.
  Future<void> _startNotificationHandling() async {
    final notifications = ref.read(notificationServiceProvider);
    await notifications.handleLaunchTap();
    await _checkMissedCheckIn();
  }

  /// A check-in whose time passed while the app could not show an alert (phone
  /// off, alarm delayed) opens the SOS screen once, with its usual countdown.
  Future<void> _checkMissedCheckIn() async {
    if (await ref.read(notificationServiceProvider).consumeMissedCheckIn()) {
      ref.read(pendingLaunchRouteProvider.notifier).request(sosLaunchRoute);
    }
  }

  /// Opens the SOS screen for a pending tile, widget or check-in request. The
  /// SOS screen runs its own countdown; this never places a call.
  void _openPendingLaunchRoute() {
    if (!mounted) return;
    final route = ref.read(pendingLaunchRouteProvider.notifier).consume();
    if (route != sosLaunchRoute) return;
    // Already on the SOS screen: pushing another would start a second countdown.
    final current = ref.read(routerProvider).routerDelegate.currentConfiguration.uri.path;
    if (current == '/sos') return;
    navigateToSos(context);
  }

  /// Opens "Add expense from screenshot" for an image shared to the app. On
  /// the SOS screen the share is discarded instead: an emergency screen is
  /// never covered.
  void _openPendingSharedImage() {
    if (!mounted) return;
    final path = ref.read(pendingSharedImageProvider.notifier).consume();
    if (path == null) return;
    final current = ref.read(routerProvider).routerDelegate.currentConfiguration.uri.path;
    if (!canOpenSharedImageOver(current)) {
      ref.read(sharedImageDeleterProvider)(path);
      return;
    }
    context.push('/expenses/from-screenshot', extra: path);
  }

  /// Acts on a trip-widget button: "Add expense" opens the add-expense form
  /// for the current or next trip, the lost-phone button opens the card. Never
  /// over the SOS screen, and never starts anything but a screen.
  Future<void> _openPendingWidgetAction() async {
    if (!mounted) return;
    final action = ref.read(pendingWidgetActionProvider.notifier).consume();
    if (action == null) return;
    final current = ref.read(routerProvider).routerDelegate.currentConfiguration.uri.path;
    if (!canOpenWidgetActionOver(current)) return;
    if (action == widgetActionLostPhone) {
      context.push('/safety/lost-phone');
      return;
    }
    final userId = ref.read(authProvider).value?.id;
    if (userId == null) return;
    final trips = await ref.read(tripsProvider(userId).future);
    if (!mounted) return;
    final trip = currentOrNextTrip(trips, DateTime.now());
    if (trip == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Create a trip first, then add expenses to it.')),
      );
      return;
    }
    await showExpenseFormSheet(
      context,
      userId: userId,
      tripId: trip.id,
      defaultCurrency: trip.budgetCurrency,
    );
  }

  /// Schedules the document expiry reminders again on every start, so they
  /// stay right after an update or a changed time zone.
  Future<void> _refreshReminders() async {
    final userId = ref.read(authProvider).value?.id;
    if (userId == null) return;
    await refreshDocumentReminders(
      documents: ref.read(documentsRepositoryProvider),
      notifications: ref.read(notificationServiceProvider),
      userId: userId,
    );
  }

  /// Asks once per account (per install) to set up recovery codes, since
  /// without them a forgotten password can't be reset. Existing users who
  /// signed up before recovery codes existed see it too.
  Future<void> _maybePromptRecoverySetup() async {
    final userId = ref.read(authProvider).value?.id;
    if (userId == null) return;
    final prefsKey = recoveryPromptShownKey(userId);
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(prefsKey) ?? false) return;
      final status = await ref.read(recoveryCodesStatusProvider.future);
      if (status == null || status.isSetUp || !mounted) return;
      await prefs.setBool(prefsKey, true);
      if (!mounted) return;
      final setUp = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Protect your account'),
          content: const Text(
            "If you forget your password, a recovery code is the only way back in. "
            "Set them up now? It takes a minute. You can also do it later in Profile.",
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Not now')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Set up')),
          ],
        ),
      );
      if (setUp == true && mounted) context.push('/account/recovery-codes');
    } catch (_) {
      // Offline or server asleep: try again next time the app opens.
    }
  }

  void _openNewTrip() {
    final userId = ref.read(authProvider).value?.id;
    if (userId == null) return;
    showTripFormSheet(context, userId: userId);
  }

  @override
  Widget build(BuildContext context) {
    final index = widget.navigationShell.currentIndex;
    ref.listen(pendingLaunchRouteProvider, (previous, next) {
      if (next != null) WidgetsBinding.instance.addPostFrameCallback((_) => _openPendingLaunchRoute());
    });
    ref.listen(pendingWidgetActionProvider, (previous, next) {
      if (next != null) WidgetsBinding.instance.addPostFrameCallback((_) => _openPendingWidgetAction());
    });
    // Keeps the home-screen widget's trip current (title and two day numbers).
    ref.watch(tripWidgetSyncProvider);
    ref.listen(pendingSharedImageProvider, (previous, next) {
      if (next != null) WidgetsBinding.instance.addPostFrameCallback((_) => _openPendingSharedImage());
    });
    return Scaffold(
      body: widget.navigationShell,
      floatingActionButton: (index == 2 || index == 3)
          ? null
          : _buildSpeedDial(),
      // The banner sits above the nav bar so it never collides with each
      // tab's own top SafeArea or header.
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const ServerWakingBanner(),
          const UpdateBanner(),
          Container(
            decoration: BoxDecoration(
              color: Theme.of(context).scaffoldBackgroundColor,
              border: Border(top: BorderSide(color: AppTheme.borderMuted(context))),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children:
                      [
                        _NavItem(
                          icon: LucideIcons.layoutList,
                          label: 'Home',
                          index: 0,
                          current: index,
                        ),
                        _NavItem(
                          icon: LucideIcons.briefcase,
                          label: 'Trips',
                          index: 1,
                          current: index,
                        ),
                        _NavItem(
                          icon: LucideIcons.globe,
                          label: 'Translate',
                          index: 2,
                          current: index,
                        ),
                        _NavItem(
                          icon: LucideIcons.mapPin,
                          label: 'Nearby',
                          index: 3,
                          current: index,
                        ),
                        _NavItem(
                          icon: LucideIcons.user,
                          label: 'Profile',
                          index: 4,
                          current: index,
                        ),
                      ].map((item) {
                        return Expanded(
                          child: InkWell(
                            onTap: () => widget.navigationShell.goBranch(
                              item.index,
                              initialLocation:
                                  item.index == widget.navigationShell.currentIndex,
                            ),
                            child: item,
                          ),
                        );
                      }).toList(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpeedDial() {
    final labelStyle = AppTextStyles.label(
      color: AppTheme.textPrimary(context),
      weight: FontWeight.w700,
    );
    return SpeedDial(
      icon: LucideIcons.plus,
      activeIcon: LucideIcons.x,
      backgroundColor: AppTheme.accentStrong(context),
      foregroundColor: AppTheme.onAccentStrong(context),
      children: [
        SpeedDialChild(
          child: const Icon(
            LucideIcons.briefcase,
            size: 18,
            color: AppTheme.teal,
          ),
          backgroundColor: Colors.white,
          shape: const CircleBorder(),
          label: 'New Trip',
          labelStyle: labelStyle,
          onTap: _openNewTrip,
        ),
        SpeedDialChild(
          child: const Icon(LucideIcons.wallet, size: 18, color: AppTheme.teal),
          backgroundColor: Colors.white,
          shape: const CircleBorder(),
          label: 'Currency Converter',
          labelStyle: labelStyle,
          onTap: () => context.push('/currency-converter'),
        ),
        SpeedDialChild(
          child: const Icon(LucideIcons.bot, size: 18, color: AppTheme.teal),
          backgroundColor: Colors.white,
          shape: const CircleBorder(),
          label: 'AI Chat',
          labelStyle: labelStyle,
          onTap: () => context.push('/ai-chat'),
        ),
        SpeedDialChild(
          child: const Icon(
            LucideIcons.triangleAlert,
            size: 18,
            color: Colors.white,
          ),
          shape: const CircleBorder(),
          backgroundColor: AppTheme.coral,
          label: 'SOS',
          labelStyle: labelStyle,
          onTap: () => navigateToSos(context),
        ),
      ],
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.index,
    required this.current,
  });

  final IconData icon;
  final String label;
  final int index;
  final int current;

  @override
  Widget build(BuildContext context) {
    final isActive = index == current;
    final color = isActive
        ? AppTheme.accentStrong(context)
        : AppTheme.textMuted(context, opacity: 0.35);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 23, color: color),
        const SizedBox(height: 5),
        Text(
          label,
          style: AppTextStyles.micro(
            color: color,
            weight: isActive ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
